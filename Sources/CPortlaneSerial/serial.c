#include "CPortlaneSerial.h"
#include <termios.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <poll.h>
#include <errno.h>
#include <signal.h>
#include <string.h>
#include <stdio.h>
#include <limits.h>
#ifdef __APPLE__
#include <IOKit/serial/ioss.h>
#endif
static volatile sig_atomic_t stopping;
static void stop_handler(int sig) { (void)sig; stopping=1; }
static speed_t speed(int baud) {
 switch(baud) {
 case 300:return B300;case 600:return B600;case 1200:return B1200;case 2400:return B2400;
 case 4800:return B4800;case 9600:return B9600;case 19200:return B19200;case 38400:return B38400;
 case 57600:return B57600;case 115200:return B115200;
#ifdef B230400
 case 230400:return B230400;
#endif
#ifdef B460800
 case 460800:return B460800;
#endif
#ifdef B921600
 case 921600:return B921600;
#endif
 default:return 0;
 }
}
static int send_all(int fd, const unsigned char *buf, size_t count) {
 while(count && !stopping) {
  struct pollfd p={fd,POLLOUT,0}; int r=poll(&p,1,100);
  if(r<0 && errno==EINTR)continue;
  if(r<0)return errno;
  if(!r)continue;
  if(p.revents&(POLLERR|POLLHUP|POLLNVAL))return EIO;
  ssize_t n=write(fd,buf,count); if(n<0 && (errno==EINTR||errno==EAGAIN))continue;
  if(n<=0)return n<0?errno:EIO;
  buf+=n;count-=(size_t)n;
 } return 0;
}
int pl_serial_run(const char *device,int baud,int bits,int parity,int stops,int flow,int echo,int ending,int encoding,int dtr,int rts,int test,const char *break_path) {
 if(baud<300||baud>921600||bits<5||bits>8||parity<0||parity>2||stops<1||stops>2||flow<0||flow>2||ending<0||ending>2||encoding<0||encoding>1||dtr<0||dtr>2||rts<0||rts>2||(flow==1&&rts!=0))return EINVAL;
 int fd=open(device,O_RDWR|O_NOCTTY|O_NONBLOCK|O_NOFOLLOW);if(fd<0)return errno;
 int result=0, exclusive=0, configured=0, input_raw=0, modem_saved=0, old_modem=0;struct termios old,tty,inold;struct stat info;
 if(fstat(fd,&info)<0||!S_ISCHR(info.st_mode)||!isatty(fd)){result=ENOTTY;goto done;}
 if(ioctl(fd,TIOCEXCL)<0){result=errno;goto done;} exclusive=1;
 if(tcgetattr(fd,&old)<0){result=errno;goto done;} tty=old;cfmakeraw(&tty);
 tty.c_cflag &= ~(CSIZE|PARENB|PARODD|CSTOPB);
 tty.c_cflag |= CLOCAL|CREAD;tty.c_cflag &= ~HUPCL;
 switch(bits){case 5:tty.c_cflag|=CS5;break;case 6:tty.c_cflag|=CS6;break;case 7:tty.c_cflag|=CS7;break;default:tty.c_cflag|=CS8;}
 if(parity){tty.c_cflag|=PARENB;tty.c_iflag|=INPCK;if(parity==1)tty.c_cflag|=PARODD;}
 if(stops==2)tty.c_cflag|=CSTOPB;
#ifdef CRTSCTS
 tty.c_cflag &= ~CRTSCTS; if(flow==1)tty.c_cflag|=CRTSCTS;
#elif defined(CCTS_OFLOW) && defined(CRTS_IFLOW)
 tty.c_cflag &= ~(CCTS_OFLOW|CRTS_IFLOW);if(flow==1)tty.c_cflag|=CCTS_OFLOW|CRTS_IFLOW;
#else
 if(flow==1){result=ENOTSUP;goto done;}
#endif
 tty.c_iflag &= ~(IXON|IXOFF|IXANY);if(flow==2)tty.c_iflag|=IXON|IXOFF;
 tty.c_cc[VMIN]=1;tty.c_cc[VTIME]=0;
 speed_t rate=speed(baud);
#ifndef __APPLE__
 if(!rate){result=ENOTSUP;goto done;}
#endif
 if(cfsetispeed(&tty,rate?rate:B9600)<0||cfsetospeed(&tty,rate?rate:B9600)<0||tcsetattr(fd,TCSANOW,&tty)<0){result=errno;goto done;}
 configured=1;
#ifdef __APPLE__
 if(!rate){speed_t custom=(speed_t)baud;if(ioctl(fd,IOSSIOSPEED,&custom)<0){result=errno;goto done;}}
#endif
 if(dtr||rts){
  if(ioctl(fd,TIOCMGET,&old_modem)<0){result=errno;goto done;}modem_saved=1;
  int set=0,clear=0;
  if(dtr==1)set|=TIOCM_DTR;else if(dtr==2)clear|=TIOCM_DTR;
  if(rts==1)set|=TIOCM_RTS;else if(rts==2)clear|=TIOCM_RTS;
  if((set&&ioctl(fd,TIOCMBIS,&set)<0)||(clear&&ioctl(fd,TIOCMBIC,&clear)<0)){result=errno;goto done;}
 }
 if(test)goto done;
 if(tcgetattr(STDIN_FILENO,&inold)<0){result=errno;goto done;}struct termios inraw=inold;cfmakeraw(&inraw);
 if(tcsetattr(STDIN_FILENO,TCSANOW,&inraw)<0){result=errno;goto done;}input_raw=1;
 stopping=0;struct sigaction sa;memset(&sa,0,sizeof(sa));sa.sa_handler=stop_handler;sigemptyset(&sa.sa_mask);sigaction(SIGTERM,&sa,0);sigaction(SIGHUP,&sa,0);sigaction(SIGINT,&sa,0);
 if(break_path && *break_path){
  char ready[PATH_MAX];size_t len=strlen(break_path);
  if(len>6 && len<sizeof(ready)-1){memcpy(ready,break_path,len-5);strcpy(ready+len-5,"ready");int marker=open(ready,O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW,0600);if(marker>=0)close(marker);}
 }
 while(!stopping){
  if(break_path && *break_path && unlink(break_path)==0){if(tcsendbreak(fd,0)<0){const char msg[]="\r\nSend Break is not supported by this device.\r\n"; (void)send_all(STDOUT_FILENO,(const unsigned char*)msg,sizeof(msg)-1);}}
  struct pollfd p[2]={{STDIN_FILENO,POLLIN,0},{fd,POLLIN,0}};int r=poll(p,2,100);
  if(r<0){if(errno==EINTR)continue;result=errno;break;}
  if(p[1].revents&(POLLERR|POLLHUP|POLLNVAL)){result=EIO;break;}
  unsigned char buf[4096],out[8192];
  if(p[1].revents&POLLIN){ssize_t n=read(fd,buf,sizeof(buf));if(n>0){if(encoding==1)for(ssize_t j=0;j<n;j++)if(buf[j]>127)buf[j]='?';result=send_all(STDOUT_FILENO,buf,(size_t)n);if(result)break;}else if(n==0){result=EIO;break;}else if(errno!=EAGAIN&&errno!=EINTR){result=errno;break;}}
  if(p[0].revents&(POLLERR|POLLHUP|POLLNVAL))break;
  if(p[0].revents&POLLIN){ssize_t n=read(STDIN_FILENO,buf,sizeof(buf));if(n<=0){if(n<0&&(errno==EAGAIN||errno==EINTR))continue;break;}size_t k=0;for(ssize_t j=0;j<n;j++){if(buf[j]=='\r'){if(ending!=1)out[k++]='\r';if(ending!=0)out[k++]='\n';}else out[k++]=(encoding==1&&buf[j]>127)?'?':buf[j];}result=send_all(fd,out,k);if(result)break;if(echo){result=send_all(STDOUT_FILENO,out,k);if(result)break;}}
 }
 done:
 if(input_raw)tcsetattr(STDIN_FILENO,TCSANOW,&inold);
 if(configured)tcsetattr(fd,TCSANOW,&old);
 if(modem_saved)ioctl(fd,TIOCMSET,&old_modem);
 if(exclusive)ioctl(fd,TIOCNXCL);
 close(fd);return result;
}
