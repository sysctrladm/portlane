#!/usr/bin/env python3
"""Run a disposable, localhost-only OpenSSH integration test on macOS CI.
No existing user keys or known_hosts are read or modified. No password setup.
"""
import os
import pathlib
import pwd
import select
import socket
import struct
import subprocess
import sys
import tempfile
import time

def negotiate_sftp(command, timeout=12):
    """Keep the bidirectional transport open until SSH_FXP_VERSION arrives."""
    deadline = time.monotonic() + timeout
    with tempfile.TemporaryFile() as errors:
        with subprocess.Popen(command, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=errors, bufsize=0) as child:
            def read_exact(count):
                data = bytearray()
                while len(data) < count:
                    remaining = deadline - time.monotonic()
                    if remaining <= 0 or not select.select([child.stdout], [], [], remaining)[0]:
                        raise TimeoutError('Timed out waiting for SFTP VERSION packet')
                    chunk = os.read(child.stdout.fileno(), count - len(data))
                    if not chunk:
                        raise RuntimeError(f'Unexpected EOF in SFTP VERSION packet ({len(data)}/{count} bytes)')
                    data.extend(chunk)
                return bytes(data)

            try:
                child.stdin.write(struct.pack('>IBI', 5, 1, 3))
                child.stdin.flush()
                length, = struct.unpack('>I', read_exact(4))
                if not 5 <= length <= 256 * 1024:
                    raise RuntimeError(f'Invalid SFTP VERSION packet length: {length}')
                payload = read_exact(length)
                kind, version = struct.unpack('>BI', payload[:5])
                if (kind, version) != (2, 3):
                    raise RuntimeError(f'Expected SSH_FXP_VERSION 3, received type={kind}, version={version}')
                child.stdin.close()
                status = child.wait(timeout=max(0.01, deadline - time.monotonic()))
                if status != 0:
                    raise RuntimeError(f'SFTP subsystem exited with status {status}')
            except Exception as exc:
                if child.poll() is None:
                    child.kill()
                child.wait(timeout=5)
                errors.seek(0, os.SEEK_END)
                errors.seek(max(0, errors.tell() - 4000))
                detail = errors.read().decode('utf-8', errors='replace').strip()
                raise RuntimeError(f'SFTP negotiation failed: {exc}; exit={child.returncode}; stderr={detail or "(empty)"}') from exc


def test_negotiation_transport():
    # A peer deliberately waits for an open input stream before replying. This
    # catches the regression where subprocess.run(input=...) sends EOF early.
    peer = """
import os, select, struct, sys, time
assert sys.stdin.buffer.read(9) == struct.pack('>IBI', 5, 1, 3)
assert not select.select([sys.stdin], [], [], 0.1)[0], 'Client closed input too early'
packet = struct.pack('>IBI', 5, 2, 3)
os.write(1, packet[:2])
time.sleep(0.02)
os.write(1, packet[2:])
assert sys.stdin.buffer.read() == b''
"""
    negotiate_sftp([sys.executable, '-c', peer], timeout=3)
    failures = [
        ("import os; os.read(0,9); os.write(1, b'\\x00\\x00')", 'Unexpected EOF'),
        ("import os,struct; os.read(0,9); os.write(1,struct.pack('>IBI',5,2,4))", 'version=4'),
        ("import os,struct; os.read(0,9); os.write(1,struct.pack('>I',999999))", 'Invalid SFTP VERSION packet length'),
        ("import os,time; os.read(0,9); time.sleep(10)", 'Timed out'),
    ]
    for code, expected in failures:
        try:
            negotiate_sftp([sys.executable, '-c', code], timeout=3)
        except RuntimeError as exc:
            assert expected in str(exc), str(exc)
        else:
            raise AssertionError(f'Expected negotiation failure: {expected}')
    print('SFTP negotiation transport self-tests passed (open stdin, fragmented reply, EOF, wrong version, oversized packet, timeout).')


test_negotiation_transport()
if sys.argv[1:] == ['--self-test']:
    raise SystemExit(0)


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
            negotiate_sftp(options()+['-s','-l',user,'127.0.0.1','sftp'])

            # Keep a real SFTP subsystem alive while a private mux channel
            # runs a command. No extra authentication or remote fallback.
            control = root/'monitor.sock'
            master_args = options()+['-o','ControlMaster=yes','-o',f'ControlPath={control}',
                '-o','ControlPersist=no','-o','ForkAfterAuthentication=no','-s','-l',user,'127.0.0.1','sftp']
            client_args = [SSH,'-F','/dev/null','-S',str(control),'-T','-n','-o','ControlMaster=no',
                '-o','ControlPersist=no','-o','BatchMode=yes','-o','StrictHostKeyChecking=yes',
                '-o','ProxyCommand=/usr/bin/false','-o','ConnectTimeout=2','-o','ClearAllForwardings=yes',
                '-o','ForwardAgent=no','-o','ForwardX11=no','-o','PermitLocalCommand=no',
                '-o','IdentityAgent=none','--','portlane-monitor.invalid']
            with tempfile.TemporaryFile() as master_errors:
                master = subprocess.Popen(master_args,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=master_errors,bufsize=0)
                try:
                    master.stdin.write(struct.pack('>IBI',5,1,3)); master.stdin.flush()
                    deadline=time.monotonic()+10
                    def read_exact(count):
                        data=bytearray()
                        while len(data)<count:
                            remaining=deadline-time.monotonic()
                            if remaining<=0 or not select.select([master.stdout],[],[],remaining)[0]:
                                raise TimeoutError('SFTP master did not respond')
                            chunk=os.read(master.stdout.fileno(),count-len(data))
                            if not chunk: raise RuntimeError('SFTP master exited')
                            data.extend(chunk)
                        return bytes(data)
                    length,=struct.unpack('>I',read_exact(4))
                    assert 5<=length<=256*1024
                    payload=read_exact(length)
                    assert struct.unpack('>BI',payload[:5])==(2,3)
                    result=subprocess.run(client_args+['printf PLMONITOR'],capture_output=True,timeout=8)
                    assert result.returncode==0 and result.stdout==b'PLMONITOR', result.stderr
                    # The original SFTP stream must still handle a request.
                    packet=struct.pack('>BII',16,41,1)+b'.'
                    master.stdin.write(struct.pack('>I',len(packet))+packet);master.stdin.flush()
                    length,=struct.unpack('>I',read_exact(4))
                    assert 5<=length<=256*1024
                    response=read_exact(length)
                    assert struct.unpack('>BI',response[:5])==(104,41), response[:5]
                    master.stdin.close();assert master.wait(timeout=8)==0
                finally:
                    if master.poll() is None: master.kill();master.wait(timeout=5)
            result=subprocess.run(client_args+['printf PLMONITOR'],capture_output=True,timeout=8)
            assert result.returncode!=0 and not result.stdout, 'Monitor fell back to a new login'
            print('Private monitoring channel verified alongside SFTP; missing socket fails closed.')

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
