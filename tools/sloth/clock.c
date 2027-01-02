// Gives the Flutter test process the date of the scenes. Only the wall clock
// moves: timers and the test's own clock stay as they are.
//   cc -shared -fPIC -o clock.so clock.c -ldl
//   LD_PRELOAD=clock.so SLOTH_ZERO=<seconds since 1970> flutter test …
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>

static long long shift;

__attribute__((constructor)) static void begin(void) {
  const char *zero = getenv("SLOTH_ZERO");
  if (!zero || strcmp(program_invocation_short_name, "flutter_tester")) return;
  struct timespec now;
  syscall(SYS_clock_gettime, CLOCK_REALTIME, &now);
  shift = atoll(zero) - now.tv_sec;
}

int clock_gettime(clockid_t id, struct timespec *t) {
  int r = syscall(SYS_clock_gettime, id, t);
  if (!r && id == CLOCK_REALTIME) t->tv_sec += shift;
  return r;
}

int gettimeofday(struct timeval *restrict t, void *restrict zone) {
  struct timespec now;
  int r = clock_gettime(CLOCK_REALTIME, &now);
  t->tv_sec = now.tv_sec;
  t->tv_usec = now.tv_nsec / 1000;
  return r;
}

time_t time(time_t *out) {
  struct timespec now;
  clock_gettime(CLOCK_REALTIME, &now);
  if (out) *out = now.tv_sec;
  return now.tv_sec;
}
