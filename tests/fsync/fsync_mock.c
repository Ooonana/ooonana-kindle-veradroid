/* counts the calls that reach the real fsync family (loaded after libvdshim.so; RTLD_NEXT lands here) */
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
static int n[3];
static int ok(int fd) { if (fd < 0 || fcntl(fd, F_GETFD) < 0) { errno = EBADF; return -1; } return 0; }
int fsync(int fd) { n[0]++; return ok(fd); }
int fdatasync(int fd) { n[1]++; return ok(fd); }
int syncfs(int fd) { n[2]++; return ok(fd); }
void mock_reset(void) { n[0] = n[1] = n[2] = 0; }
void mock_get(int *o) { o[0] = n[0]; o[1] = n[1]; o[2] = n[2]; }
