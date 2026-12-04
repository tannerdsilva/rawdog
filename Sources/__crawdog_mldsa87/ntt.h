#ifndef __crawdog_mldsa87_NTT_H
#define __crawdog_mldsa87_NTT_H
#include "params.h"
#include <stdint.h>

void __crawdog_mldsa87_ntt(int32_t a[N]);

void __crawdog_mldsa87_invntt_tomont(int32_t a[N]);

#endif
