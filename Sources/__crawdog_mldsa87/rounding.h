#ifndef __crawdog_mldsa87_ROUNDING_H
#define __crawdog_mldsa87_ROUNDING_H
#include "params.h"
#include <stdint.h>

int32_t __crawdog_mldsa87_power2round(int32_t *a0, int32_t a);

int32_t __crawdog_mldsa87_decompose(int32_t *a0, int32_t a);

unsigned int __crawdog_mldsa87_make_hint(int32_t a0, int32_t a1);

int32_t __crawdog_mldsa87_use_hint(int32_t a, unsigned int hint);

#endif
