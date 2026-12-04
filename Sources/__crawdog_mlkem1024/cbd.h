#ifndef __crawdog_mlkem1024_CBD_H
#define __crawdog_mlkem1024_CBD_H
#include "params.h"
#include "poly.h"
#include <stdint.h>

void __crawdog_mlkem1024_poly_cbd_eta1(poly *r, const uint8_t buf[KYBER_ETA1 * KYBER_N / 4]);

void __crawdog_mlkem1024_poly_cbd_eta2(poly *r, const uint8_t buf[KYBER_ETA2 * KYBER_N / 4]);

#endif
