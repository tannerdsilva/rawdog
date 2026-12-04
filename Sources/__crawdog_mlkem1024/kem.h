#ifndef __CRAWDOG_MLKEM1024_KEM_H
#define __CRAWDOG_MLKEM1024_KEM_H

#include "params.h"
#include <stdint.h>
#include <stddef.h>

#define __crawdog_mlkem1024_crypto_kem_keypair_derand __crawdog_mlkem1024_crypto_kem_keypair_derand
int __crawdog_mlkem1024_crypto_kem_keypair_derand(uint8_t *pk, uint8_t *sk, const uint8_t *coins);

#define __crawdog_mlkem1024_crypto_kem_enc_derand __crawdog_mlkem1024_crypto_kem_enc_derand
int __crawdog_mlkem1024_crypto_kem_enc_derand(uint8_t *ct, uint8_t *ss, const uint8_t *pk, const uint8_t *coins);

#define __crawdog_mlkem1024_crypto_kem_dec __crawdog_mlkem1024_crypto_kem_dec
int __crawdog_mlkem1024_crypto_kem_dec(uint8_t *ss, const uint8_t *ct, const uint8_t *sk);

#endif
