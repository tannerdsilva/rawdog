#ifndef __CRAWDOG_MLDSA87_SIGN_H
#define __CRAWDOG_MLDSA87_SIGN_H
#include "params.h"
#include "poly.h"
#include "polyvec.h"
#include <stddef.h>
#include <stdint.h>

// deterministic keypair generation. seed must contain 32 bytes (FIPS 204 xi).
int __crawdog_mldsa87_crypto_sign_keypair_derand(uint8_t *pk, uint8_t *sk, const uint8_t *seed);

// hedged signing with caller-supplied randomness (rnd = RNDBYTES bytes).
int __crawdog_mldsa87_crypto_sign_signature_ctx_rnd(uint8_t *sig, size_t *siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *sk, const uint8_t *rnd);

// deterministic signing (FIPS 204 pure: rnd = 0^32).
int __crawdog_mldsa87_crypto_sign_signature_ctx_deterministic(uint8_t *sig, size_t *siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *sk);

// verification. returns 0 on success, -1 on failure.
int __crawdog_mldsa87_crypto_sign_verify_ctx(const uint8_t *sig, size_t siglen,
        const uint8_t *m, size_t mlen,
        const uint8_t *ctx, size_t ctxlen,
        const uint8_t *pk);

#endif
