#ifndef __crawdog_mlkem1024_NTT_H
#define __crawdog_mlkem1024_NTT_H
#include "params.h"
#include <stdint.h>

extern const int16_t __crawdog_mlkem1024_zetas[128];

void __crawdog_mlkem1024_ntt(int16_t r[256]);

void __crawdog_mlkem1024_invntt(int16_t r[256]);

void __crawdog_mlkem1024_basemul(int16_t r[2], const int16_t a[2], const int16_t b[2], int16_t zeta);

#endif
