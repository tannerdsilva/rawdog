#ifndef __crawdog_mlkem1024_REDUCE_H
#define __crawdog_mlkem1024_REDUCE_H
#include "params.h"
#include <stdint.h>

#define MONT (-1044) // 2^16 mod q
#define QINV (-3327) // q^-1 mod 2^16

int16_t __crawdog_mlkem1024_montgomery_reduce(int32_t a);

int16_t __crawdog_mlkem1024_barrett_reduce(int16_t a);

#endif
