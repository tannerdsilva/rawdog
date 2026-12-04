// ML-KEM-1024 (FIPS 203) — vendored from PQClean (crypto_kem/ml-kem-1024/clean),
// public domain / CC0. Symbols renamespaced __crawdog_mlkem1024_ to avoid collisions.
#ifndef __CRAWDOG_MLKEM1024_API_H
#define __CRAWDOG_MLKEM1024_API_H

#include <stdint.h>

#define __CRAWDOG_MLKEM1024_CRYPTO_SECRETKEYBYTES  3168
#define __CRAWDOG_MLKEM1024_CRYPTO_PUBLICKEYBYTES  1568
#define __CRAWDOG_MLKEM1024_CRYPTO_CIPHERTEXTBYTES 1568
#define __CRAWDOG_MLKEM1024_CRYPTO_BYTES           32

// deterministic keypair generation. coins must contain 64 random bytes.
int __crawdog_mlkem1024_crypto_kem_keypair_derand(uint8_t *pk, uint8_t *sk, const uint8_t *coins);

// deterministic encapsulation. coins must contain 32 random bytes.
int __crawdog_mlkem1024_crypto_kem_enc_derand(uint8_t *ct, uint8_t *ss, const uint8_t *pk, const uint8_t *coins);

// decapsulation. on failure, ss contains a pseudo-random value (implicit rejection).
int __crawdog_mlkem1024_crypto_kem_dec(uint8_t *ss, const uint8_t *ct, const uint8_t *sk);

#endif // __CRAWDOG_MLKEM1024_API_H
