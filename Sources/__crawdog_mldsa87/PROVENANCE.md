# __crawdog_mldsa87

ML-DSA-87 (FIPS 204), vendored from PQClean `crypto_sign/ml-dsa-87/clean`
(public domain / CC0, same terms as the other vendored rawdog C targets).

- All symbols renamespaced `__crawdog_mldsa87_` (was `PQCLEAN_MLDSA87_CLEAN_`).
- `fips202.c/h` (Keccak/SHAKE) vendored from PQClean `common/`.
- `randombytes` fully removed:
  - `crypto_sign_keypair` replaced by `crypto_sign_keypair_derand(pk, sk, seed)`
    (seed = 32 bytes, FIPS 204 xi) — Swift supplies entropy from
    RAW.generateSecureRandomBytes.
  - `crypto_sign_signature_ctx` refactored into `signature_ctx_impl(..., rnd)`:
    - `crypto_sign_signature_ctx_rnd(..., rnd)` = FIPS 204 hedged with
      caller-supplied 32-byte randomness.
    - `crypto_sign_signature_ctx_deterministic(...)` = FIPS 204 pure/deterministic.
    In the deterministic path the rnd slot of the internal seed buffer is never
    read (expansion reads `rhoprime_input`).
  - The signed-message variants (`crypto_sign`, `crypto_sign_ctx`,
    `crypto_sign_open*`) were removed — rawdog uses detached signatures.
- Public API surface: `include/api.h` only.

KAT verification: NIST ACVP FIPS 204 validation vectors
(keyGen / sigGen deterministic + hedged / sigVer) — see FullTestHarness.
