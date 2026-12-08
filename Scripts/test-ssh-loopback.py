#!/usr/bin/env python3
"""Run a disposable, localhost-only OpenSSH integration test on macOS CI.
No existing user keys or known_hosts are read or modified. No password setup.
"""
import os
import pathlib
import pwd
import socket
import struct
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
Subsystem sftp internal-sftp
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
            def options(key='client'):
                return [SSH, '-F', '/dev/null', '-T', '-p', str(port), '-i', str(root/key),
                    '-o', 'IdentitiesOnly=yes', '-o', 'BatchMode=yes', '-o', 'ConnectTimeout=5',
                    '-o', 'StrictHostKeyChecking=yes', '-o', 'GlobalKnownHostsFile=/dev/null',
                    '-o', f'UserKnownHostsFile={hostfile}', '-o', 'UpdateHostKeys=no']
            def connect(key='client', extra=()):
                return subprocess.run(options(key)+list(extra)+['-l', user, '127.0.0.1', 'true'], capture_output=True, text=True, timeout=12)
            def pin(key):
                fields=(root/(key+'.pub')).read_text().split()
                hostfile.write_text(f'[127.0.0.1]:{port} {fields[0]} {fields[1]}\n')
            result=connect()
            assert result.returncode != 0 and 'Host key verification failed' in result.stderr, result.stderr
            pin('server')
            result=connect()
            assert result.returncode == 0, result.stderr
            # Exercise actual OpenSSH post-authentication callback timing.
            marker=root/'authenticated'
            callback=['-o','PermitLocalCommand=yes','-o',f'LocalCommand=/usr/bin/touch {marker}']
            result=connect('other', callback)
            assert result.returncode != 0 and 'Permission denied' in result.stderr, result.stderr
            assert not marker.exists(), 'Post-authentication callback ran for rejected credentials'
            result=connect(extra=callback)
            assert result.returncode == 0 and marker.exists(), result.stderr
            # Hashed trust records must work in the actual native handshake.
            subprocess.run([KEYGEN,'-H','-f',str(hostfile)],check=True,capture_output=True,timeout=10)
            assert hostfile.read_text().startswith('|1|')
            assert connect().returncode == 0
            # The same isolated trust policy must support the SFTP v3 subsystem.
            result=subprocess.run(options()+['-s','-l',user,'127.0.0.1','sftp'],input=struct.pack('>IBI',5,1,3),capture_output=True,timeout=12)
            assert result.returncode == 0 and len(result.stdout)>=9, result.stderr
            length,kind,version=struct.unpack('>IBI',result.stdout[:9])
            assert length>=5 and kind==2 and version==3 and len(result.stdout)>=4+length, result.stdout[:32]

            pin('other')
            result=connect()
            assert result.returncode != 0 and 'REMOTE HOST IDENTIFICATION HAS CHANGED' in result.stderr, result.stderr
            print('Native loopback SSH: unknown key rejected, pinned key accepted, wrong client key rejected, changed key rejected; hashed trust, post-authentication callback and SFTP v3 negotiation verified.')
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
