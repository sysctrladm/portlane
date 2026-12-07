#!/usr/bin/env python3
"""Exercise the real C transport on a virtual serial device, without hardware."""
import os, pathlib, pty, select, subprocess, tempfile, time
ROOT=pathlib.Path(__file__).resolve().parents[1]

def receive(fd, expected):
    data=b''; deadline=time.monotonic()+4
    while expected not in data and time.monotonic()<deadline:
        ready,_,_=select.select([fd],[],[],0.2)
        if ready: data+=os.read(fd,4096)
    assert expected in data, (expected,data)

with tempfile.TemporaryDirectory(prefix='portlane-serial-test-') as temp:
    work=pathlib.Path(temp)
    harness=work/'harness.c';binary=work/'harness'
    harness.write_text('''#include "CPortlaneSerial.h"
#include <stdlib.h>
int main(int argc,char **argv){return pl_serial_run(argv[1],9600,8,0,1,0,1,2,0,0,0,atoi(argv[3]),argv[2]);}
''')
    subprocess.run(['cc','-Wall','-Wextra','-Wno-unused-parameter','-I',str(ROOT/'Sources/CPortlaneSerial/include'),str(ROOT/'Sources/CPortlaneSerial/serial.c'),str(harness),'-o',str(binary)],check=True)
    remote_master,remote_slave=pty.openpty(); local_master,local_slave=pty.openpty()
    try:
        device=os.ttyname(remote_slave);marker=work/'break'
        subprocess.run([str(binary),device,str(marker),'1'],check=True,timeout=5)
        proc=subprocess.Popen([str(binary),device,str(marker),'0'],stdin=local_slave,stdout=local_slave,stderr=subprocess.PIPE)
        try:
            deadline=time.monotonic()+5
            while not (work/'ready').exists() and time.monotonic()<deadline:
                assert proc.poll() is None, proc.returncode
                time.sleep(.025)
            assert (work/'ready').exists(),'Serial transport did not become ready'
            os.write(remote_master,b'console-ready\r\n');receive(local_master,b'console-ready\r\n')
            os.write(local_master,b'show version\r');receive(remote_master,b'show version\r\n');receive(local_master,b'show version\r\n')
            # closing the peer must stop the helper, not leave the port open
            os.close(remote_master);remote_master=-1
            assert proc.wait(timeout=5)!=0
        finally:
            if proc.poll() is None: proc.terminate();proc.wait(timeout=5)
            if proc.stderr:proc.stderr.close()
    finally:
        for fd in (remote_master,remote_slave,local_master,local_slave):
            if fd>=0:os.close(fd)
print('Serial virtual-port configuration, RX, TX, CRLF, local echo and unplug handling passed.')
