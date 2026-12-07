#ifndef PORTLANE_SERIAL_H
#define PORTLANE_SERIAL_H
#include <stdint.h>
// Returns zero on success, otherwise an errno value. No data is logged.
int pl_serial_run(const char *device, int baud, int bits, int parity, int stops,
                  int flow, int echo, int ending, int encoding, int dtr, int rts, int test, const char *break_path);
#endif
