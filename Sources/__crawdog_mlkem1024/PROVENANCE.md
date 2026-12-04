# __crawdog_mlkem1024

ML-KEM-1024 (FIPS 203), vendored from PQClean `crypto_kem/ml-kem-1024/clean`
(public domain / CC0, same terms as the other vendored rawdog C targets).

- All symbols renamespaced `__crawdog_mlkem1024_` (was `PQCLEAN_MLKEM1024_CLEAN_`).
- `fips202.c/h` (Keccak/SHAKE) vendored from PQClean `common/`.
- The `randombytes`-based `crypto_kem_keypair` / `crypto_kem_enc` wrappers were
  removed; randomness is supplied by the Swift layer (RAW.generateSecureRandomBytes)
  through the `*_derand` entry points.
- `PQCLEAN_PREVENT_BRANCH_HACK` inlined as `__crawdog_mlkem1024_PREVENT_BRANCH_HACK`
  (replaces the compat.h include).
- Public API surface: `include/api.h` only.
