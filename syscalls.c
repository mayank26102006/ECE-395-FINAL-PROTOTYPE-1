/*
 * Minimal system-call stubs for newlib-nano.
 * blink_pa1 does no file or console I/O; these only silence the linker's
 * "_write is not implemented" warnings. Replace _write with a UART version
 * if you later want printf().
 */
#include <errno.h>
#include <sys/stat.h>

int _close(int fd)                      { (void)fd; return -1; }
int _lseek(int fd, int ptr, int dir)    { (void)fd; (void)ptr; (void)dir; return 0; }
int _read(int fd, char *buf, int len)   { (void)fd; (void)buf; (void)len; return 0; }
int _write(int fd, char *buf, int len)  { (void)fd; (void)buf; return len; }
int _fstat(int fd, struct stat *st)     { (void)fd; st->st_mode = S_IFCHR; return 0; }
int _isatty(int fd)                     { (void)fd; return 1; }
