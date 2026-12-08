#!/usr/bin/env python3
"""Run a disposable, localhost-only OpenSSH integration test on macOS CI.
No existing user keys or known_hosts are read or modified. No password setup.
"""
import os
import pathlib
import pwd
import socket
import subprocess
import tempfile
import time

SSH, KEYGEN, SSHD = '/usr/bin/ssh', '/usr/bin/ssh-keygen', '/usr/sbin/sshd'
if not all(os.access(p, os.X_OK) for p in (SSH, KEYGEN, SSHD)):
    print('SKIP: native OpenSSH server/client not installed.')
    raise SystemExit(0)

user = pwd.getpwuid(os.getuid()).pw_name
with tempfile.TemporaryDirectory(prefix='portlane-ssh-', dir='/tmp') as name:
    root = pathlib.Path(name)
    for key in ('server', 'client', 'other'):
        subprocess.run([KEYGEN, '-q', '-t', 'ed25519', '-N', '', '-f', str(root/key)], check=True, timeout=15)
    with socket.socket() as probe:
        probe.bind(('127.0.0.1', 0))
        port = probe.getsockname()[1]
    hostfile = root/'known_hosts'
    hostfile.touch(mode=0o600)
    config = root/'sshd_config'
    config.write_text(f'''Port {port}
ListenAddress 127.0.0.1
HostKey {root/'server'}
PidFile {root/'sshd.pid'}
AuthorizedKeysFile {root/'client.pub'}
AllowUsers {user}
PubkeyAuthentication yes
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
UsePAM no
StrictModes no
AllowTcpForwarding no
X11Forwarding no
PermitTunnel no
LogLevel ERROR
''')
    prefix = [] if os.geteuid() == 0 else ['/usr/bin/sudo', '-n']
    with (root/'server.log').open('w+') as log:
        daemon = subprocess.Popen(prefix+[SSHD, '-D', '-e', '-f', str(config)], stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        try:
            deadline = time.monotonic()+10
            while time.monotonic()<deadline:
                if daemon.poll() is not None:
                    raise RuntimeError('Isolated sshd exited during startup')
                try:
                    with socket.create_connection(('127.0.0.1', port), timeout=.2):
                        break
                except OSError:
                    time.sleep(.1)
            else:
                raise RuntimeError('Isolated sshd startup timed out')
            def connect(key='client'):
                return subprocess.run([SSH, '-F', '/dev/null', '-T', '-p', str(port), '-i', str(root/key),
                    '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5',
                    '-o', 'StrictHostKeyChecking=yes', '-o', 'GlobalKnownHostsFile=/dev/null',
                    '-o', f'UserKnownHostsFile={hostfile}', '-o', 'UpdateHostKeys=no',
                    '-l', user, '127.0.0.1', 'true'], capture_output=True, text=True, timeout=12)
            def pin(key):
                fields=(root/(key+'.pub')).read_text().split()
                hostfile.write_text(f'[127.0.0.1]:{port} {fields[0]} {fields[1]}\n')
            result=connect()
            assert result.returncode != 0 and 'Host key verification failed' in result.stderr, result.stderr
            pin('server')
            result=connect()
            assert result.returncode == 0, result.stderr
            result=connect('other')
            assert result.returncode != 0 and 'Permission denied' in result.stderr, result.stderr
            pin('other')
            result=connect()
            assert result.returncode != 0 and 'REMOTE HOST IDENTIFICATION HAS CHANGED' in result.stderr, result.stderr
            print('Native loopback SSH: unknown key rejected, pinned key accepted, wrong client key rejected, changed key rejected.')
        except Exception:
            log.seek(0)
            print(log.read()[-4000:])
            raise
        finally:
            pidfile=root/'sshd.pid'
            if pidfile.exists():
                pid=pidfile.read_text().strip()
                if pid.isdecimal() and int(pid)>1:
                    subprocess.run(prefix+['/bin/kill', '-TERM', pid], check=False, timeout=5)
            if daemon.poll() is None:
                daemon.terminate()
                try: daemon.wait(timeout=5)
                except subprocess.TimeoutExpired: daemon.kill(); daemon.wait(timeout=5)
