#include <string.h>

#include "fips202.h"
#include "packing.h"
#include "params.h"
#include "poly.h"
#include "polyvec.h"
#include "sign.h"
#include "symmetric.h"
#include <stdint.h>

/*************************************************
* Name:        __crawdog_mldsa87_crypto_sign_keypair
*
* Description: Generates public and private key.
*
* Arguments:   - uint8_t *pk: pointer to output public key (allocated
*                             array of __crawdog_mldsa87_CRYPTO_PUBLICKEYBYTES bytes)
*              - uint8_t *sk: pointer to output private key (allocated
*                             array of __crawdog_mldsa87_CRYPTO_SECRETKEYBYTES bytes)
*
* Returns 0 (success)
**************************************************/
int __crawdog_mldsa87_crypto_sign_keypair_derand(uint8_t *pk,
        uint8_t *sk,
        const uint8_t *seed) {
    uint8_t seedbuf[2 * SEEDBYTES + CRHBYTES];
    uint8_t tr[TRBYTES];
    const uint8_t *rho, *rhoprime, *key;
    polyvecl mat[K];
    polyvecl s1, s1hat;
    polyveck s2, t1, t0;

    /* seed supplied by the caller (32 bytes, FIPS 204 KeyGen xi) */
    memcpy(seedbuf, seed, SEEDBYTES);
    seedbuf[SEEDBYTES + 0] = K;
    seedbuf[SEEDBYTES + 1] = L;
    shake256(seedbuf, 2 * SEEDBYTES + CRHBYTES, seedbuf, SEEDBYTES + 2);
    rho = seedbuf;
    rhoprime = rho + SEEDBYTES;
    key = rhoprime + CRHBYTES;

    /* Expand matrix */
    __crawdog_mldsa87_polyvec_matrix_expand(mat, rho);

    /* Sample short vectors s1 and s2 */
    __crawdog_mldsa87_polyvecl_uniform_eta(&s1, rhoprime, 0);
    __crawdog_mldsa87_polyveck_uniform_eta(&s2, rhoprime, L);

    /* Matrix-vector multiplication */
    s1hat = s1;
    __crawdog_mldsa87_polyvecl_ntt(&s1hat);
    __crawdog_mldsa87_polyvec_matrix_pointwise_montgomery(&t1, mat, &s1hat);
    __crawdog_mldsa87_polyveck_reduce(&t1);
    __crawdog_mldsa87_polyveck_invntt_tomont(&t1);

    /* Add error vector s2 */
    __crawdog_mldsa87_polyveck_add(&t1, &t1, &s2);

    /* Extract t1 and write public key */
    __crawdog_mldsa87_polyveck_caddq(&t1);
    __crawdog_mldsa87_polyveck_power2round(&t1, &t0, &t1);
    __crawdog_mldsa87_pack_pk(pk, rho, &t1);

    /* Compute H(rho, t1) and write secret key */
    shake256(tr, TRBYTES, pk, __crawdog_mldsa87_CRYPTO_PUBLICKEYBYTES);
    __crawdog_mldsa87_pack_sk(sk, rho, tr, key, &t0, &s1, &s2);

    return 0;
}

/*************************************************
* Name:        crypto_sign_signature
*
* Description: Computes signature.
*
* Arguments:   - uint8_t *sig:   pointer to output signature (of length __crawdog_mldsa87_CRYPTO_BYTES)
*              - size_t *siglen: pointer to output length of signature
*              - uint8_t *m:     pointer to message to be signed
*              - size_t mlen:    length of message
*              - uint8_t *ctx:   pointer to context string
*              - size_t ctxlen:  length of context string
*              - uint8_t *sk:    pointer to bit-packed secret key
*
* Returns 0 (success) or -1 (context string too long)
**************************************************/
static int signature_ctx_impl(uint8_t *sig,
        size_t *siglen,
        const uint8_t *m,
        size_t mlen,
        const uint8_t *ctx,
        size_t ctxlen,
        const uint8_t *sk,
        const uint8_t *rnd_bytes /* NULL = deterministic (FIPS 204 pure, rnd = 0^32); non-NULL = hedged, RNDBYTES caller randomness */) {
    unsigned int n;
    uint8_t seedbuf[2 * SEEDBYTES + TRBYTES + RNDBYTES + 2 * CRHBYTES];
    uint8_t rhoprime_input[SEEDBYTES + RNDBYTES + CRHBYTES];
    uint8_t *rho, *tr, *key, *mu, *rhoprime, *rnd;
    uint16_t nonce = 0;
    polyvecl mat[K], s1, y, z;
    polyveck t0, s2, w1, w0, h;
    poly cp;
    shake256incctx state;

    if (ctxlen > 255) {
        return -1;
    }

    rho = seedbuf;
    tr = rho + SEEDBYTES;
    key = tr + TRBYTES;
    rnd = key + SEEDBYTES;
    mu = rnd + RNDBYTES;
    rhoprime = mu + CRHBYTES;
    __crawdog_mldsa87_unpack_sk(rho, tr, key, &t0, &s1, &s2, sk);

    /* Compute mu = CRH(tr, 0, ctxlen, ctx, msg) */
    mu[0] = 0;
    mu[1] = (uint8_t)ctxlen;
    shake256_inc_init(&state);
    shake256_inc_absorb(&state, tr, TRBYTES);
    shake256_inc_absorb(&state, mu, 2);
    shake256_inc_absorb(&state, ctx, ctxlen);
    shake256_inc_absorb(&state, m, mlen);
    shake256_inc_finalize(&state);
    shake256_inc_squeeze(mu, CRHBYTES, &state);
    shake256_inc_ctx_release(&state);

    /* rhoprime = H(key, rnd, mu), always over SEEDBYTES + RNDBYTES + CRHBYTES bytes.
     * hedged: rnd = caller-supplied 32 bytes. deterministic (FIPS 204 pure): rnd = 0^32
     * (per FIPS 204 Algorithm 2 and the NIST ACVP validation vectors). the expansion
     * reads from rhoprime_input, NOT seedbuf, so the uninitialized rnd slot is never read. */
    uint8_t zero_rnd[RNDBYTES] = {0};
    const uint8_t *effective_rnd = (rnd_bytes != NULL) ? rnd_bytes : zero_rnd;
    memcpy(rhoprime_input, key, SEEDBYTES);
    memcpy(rhoprime_input + SEEDBYTES, effective_rnd, RNDBYTES);
    memcpy(rhoprime_input + SEEDBYTES + RNDBYTES, mu, CRHBYTES);
    shake256(rhoprime, CRHBYTES, rhoprime_input, SEEDBYTES + RNDBYTES + CRHBYTES);

    /* Expand matrix and transform vectors */
    __crawdog_mldsa87_polyvec_matrix_expand(mat, rho);
    __crawdog_mldsa87_polyvecl_ntt(&s1);
    __crawdog_mldsa87_polyveck_ntt(&s2);
    __crawdog_mldsa87_polyveck_ntt(&t0);

rej:
    /* Sample intermediate vector y */
    __crawdog_mldsa87_polyvecl_uniform_gamma1(&y, rhoprime, nonce++);

    /* Matrix-vector multiplication */
    z = y;
    __crawdog_mldsa87_polyvecl_ntt(&z);
    __crawdog_mldsa87_polyvec_matrix_pointwise_montgomery(&w1, mat, &z);
    __crawdog_mldsa87_polyveck_reduce(&w1);
    __crawdog_mldsa87_polyveck_invntt_tomont(&w1);

    /* Decompose w and call the random oracle */
    __crawdog_mldsa87_polyveck_caddq(&w1);
    __crawdog_mldsa87_polyveck_decompose(&w1, &w0, &w1);
    __crawdog_mldsa87_polyveck_pack_w1(sig, &w1);

    shake256_inc_init(&state);
    shake256_inc_absorb(&state, mu, CRHBYTES);
    shake256_inc_absorb(&state, sig, K * POLYW1_PACKEDBYTES);
    shake256_inc_finalize(&state);
    shake256_inc_squeeze(sig, CTILDEBYTES, &state);
    shake256_inc_ctx_release(&state);
    __crawdog_mldsa87_poly_challenge(&cp, sig);
    __crawdog_mldsa87_poly_ntt(&cp);

    /* Compute z, reject if it reveals secret */
    __crawdog_mldsa87_polyvecl_pointwise_poly_montgomery(&z, &cp, &s1);
    __crawdog_mldsa87_polyvecl_invntt_tomont(&z);
    __crawdog_mldsa87_polyvecl_add(&z, &z, &y);
    __crawdog_mldsa87_polyvecl_reduce(&z);
    if (__crawdog_mldsa87_polyvecl_chknorm(&z, GAMMA1 - BETA)) {
        goto rej;
    }

    /* Check that subtracting cs2 does not change high bits of w and low bits
     * do not reveal secret information */
    __crawdog_mldsa87_polyveck_pointwise_poly_montgomery(&h, &cp, &s2);
    __crawdog_mldsa87_polyveck_invntt_tomont(&h);
    __crawdog_mldsa87_polyveck_sub(&w0, &w0, &h);
    __crawdog_mldsa87_polyveck_reduce(&w0);
    if (__crawdog_mldsa87_polyveck_chknorm(&w0, GAMMA2 - BETA)) {
        goto rej;
    }

    /* Compute hints for w1 */
    __crawdog_mldsa87_polyveck_pointwise_poly_montgomery(&h, &cp, &t0);
    __crawdog_mldsa87_polyveck_invntt_tomont(&h);
    __crawdog_mldsa87_polyveck_reduce(&h);
    if (__crawdog_mldsa87_polyveck_chknorm(&h, GAMMA2)) {
        goto rej;
    }

    __crawdog_mldsa87_polyveck_add(&w0, &w0, &h);
    n = __crawdog_mldsa87_polyveck_make_hint(&h, &w0, &w1);
    if (n > OMEGA) {
        goto rej;
    }

    /* Write signature */
    __crawdog_mldsa87_pack_sig(sig, sig, &z, &h);
    *siglen = __crawdog_mldsa87_CRYPTO_BYTES;
    return 0;
}

/*************************************************
* Name:        crypto_sign_verify
*
* Description: Verifies signature.
*
* Arguments:   - uint8_t *m: pointer to input signature
*              - size_t siglen: length of signature
*              - const uint8_t *m: pointer to message
*              - size_t mlen: length of message
*              - const uint8_t *ctx: pointer to context string
*              - size_t ctxlen: length of context string
*              - const uint8_t *pk: pointer to bit-packed public key
*
* Returns 0 if signature could be verified correctly and -1 otherwise
**************************************************/
int __crawdog_mldsa87_crypto_sign_verify_ctx(const uint8_t *sig,
        size_t siglen,
        const uint8_t *m,
        size_t mlen,
        const uint8_t *ctx,
        size_t ctxlen,
        const uint8_t *pk) {
    unsigned int i;
    uint8_t buf[K * POLYW1_PACKEDBYTES];
    uint8_t rho[SEEDBYTES];
    uint8_t mu[CRHBYTES];
    uint8_t c[CTILDEBYTES];
    uint8_t c2[CTILDEBYTES];
    poly cp;
    polyvecl mat[K], z;
    polyveck t1, w1, h;
    shake256incctx state;

    if (ctxlen > 255 || siglen != __crawdog_mldsa87_CRYPTO_BYTES) {
        return -1;
    }

    __crawdog_mldsa87_unpack_pk(rho, &t1, pk);
    if (__crawdog_mldsa87_unpack_sig(c, &z, &h, sig)) {
        return -1;
    }
    if (__crawdog_mldsa87_polyvecl_chknorm(&z, GAMMA1 - BETA)) {
        return -1;
    }

    /* Compute CRH(H(rho, t1), msg) */
    shake256(mu, TRBYTES, pk, __crawdog_mldsa87_CRYPTO_PUBLICKEYBYTES);
    shake256_inc_init(&state);
    shake256_inc_absorb(&state, mu, TRBYTES);
    mu[0] = 0;
    mu[1] = (uint8_t)ctxlen;
    shake256_inc_absorb(&state, mu, 2);
    shake256_inc_absorb(&state, ctx, ctxlen);
    shake256_inc_absorb(&state, m, mlen);
    shake256_inc_finalize(&state);
    shake256_inc_squeeze(mu, CRHBYTES, &state);
    shake256_inc_ctx_release(&state);

    /* Matrix-vector multiplication; compute Az - c2^dt1 */
    __crawdog_mldsa87_poly_challenge(&cp, c);
    __crawdog_mldsa87_polyvec_matrix_expand(mat, rho);

    __crawdog_mldsa87_polyvecl_ntt(&z);
    __crawdog_mldsa87_polyvec_matrix_pointwise_montgomery(&w1, mat, &z);

    __crawdog_mldsa87_poly_ntt(&cp);
    __crawdog_mldsa87_polyveck_shiftl(&t1);
    __crawdog_mldsa87_polyveck_ntt(&t1);
    __crawdog_mldsa87_polyveck_pointwise_poly_montgomery(&t1, &cp, &t1);

    __crawdog_mldsa87_polyveck_sub(&w1, &w1, &t1);
    __crawdog_mldsa87_polyveck_reduce(&w1);
    __crawdog_mldsa87_polyveck_invntt_tomont(&w1);

    /* Reconstruct w1 */
    __crawdog_mldsa87_polyveck_caddq(&w1);
    __crawdog_mldsa87_polyveck_use_hint(&w1, &w1, &h);
    __crawdog_mldsa87_polyveck_pack_w1(buf, &w1);

    /* Call random oracle and verify challenge */
    shake256_inc_init(&state);
    shake256_inc_absorb(&state, mu, CRHBYTES);
    shake256_inc_absorb(&state, buf, K * POLYW1_PACKEDBYTES);
    shake256_inc_finalize(&state);
    shake256_inc_squeeze(c2, CTILDEBYTES, &state);
    shake256_inc_ctx_release(&state);
    for (i = 0; i < CTILDEBYTES; ++i) {
        if (c[i] != c2[i]) {
            return -1;
        }
    }

    return 0;
}

int __crawdog_mldsa87_crypto_sign_signature_ctx_deterministic(uint8_t *sig,
        size_t *siglen,
        const uint8_t *m,
        size_t mlen,
        const uint8_t *ctx,
        size_t ctxlen,
        const uint8_t *sk) {
    return signature_ctx_impl(sig, siglen, m, mlen, ctx, ctxlen, sk, NULL);
}

int __crawdog_mldsa87_crypto_sign_signature_ctx_rnd(uint8_t *sig,
        size_t *siglen,
        const uint8_t *m,
        size_t mlen,
        const uint8_t *ctx,
        size_t ctxlen,
        const uint8_t *sk,
        const uint8_t *rnd) {
    return signature_ctx_impl(sig, siglen, m, mlen, ctx, ctxlen, sk, rnd);
}
