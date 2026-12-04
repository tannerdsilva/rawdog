// ML-DSA-87 (FIPS 204) — vendored from PQClean (crypto_sign/ml-dsa-87/clean),
// public domain / CC0. Symbols renamespaced __crawdog_mldsa87_ to avoid collisions.
#ifndef __CRAWDOG_MLDSA87_API_H
#define __CRAWDOG_MLDSA87_API_H

#include <stdint.h>
#include <stddef.h>

#define __CRAWDOG_MLDSA87_CRYPTO_PUBLICKEYBYTES  2592
#define __CRAWDOG_MLDSA87_CRYPTO_SECRETKEYBYTES  4896
#define __CRAWDOG_MLDSA87_CRYPTO_BYTES           4627

// deterministic keypair generation. seed must contain 32 random bytes (FIPS 204 xi).
int __crawdog_mldsa87_crypto_sign_keypair_derand(uint8_t *pk, uint8_t *sk, const uint8_t *seed);

// hedged signing. rnd must contain 32 random bytes. ctx may be NULL (ctxlen 0). ctxlen must be <= 255.
int __crawdog_mldsa87_crypto_sign_signature_ctx_rnd(uint8_t *sig, size_t *siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *sk, const uint8_t *rnd);

// deterministic signing (FIPS 204 pure: rnd = 0^32). ctx may be NULL (ctxlen 0). ctxlen must be <= 255.
int __crawdog_mldsa87_crypto_sign_signature_ctx_deterministic(uint8_t *sig, size_t *siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *sk);

// verification. returns 0 on success, -1 on failure.
int __crawdog_mldsa87_crypto_sign_verify_ctx(const uint8_t *sig, size_t siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *pk);

#endif // __CRAWDOG_MLDSA87_API_H
