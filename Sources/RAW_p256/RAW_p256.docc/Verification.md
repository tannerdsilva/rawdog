# verification

how `RAW_p256` turns bytes into a verdict, and which of the two entry points fits a
given caller.

## Overview

an ECDSA signature is valid for a message when the pair `(r, s)` satisfies the curve
equation for the message hash, the public key, and the curve order. `RAW_p256`
performs that check over NIST P-256 (secp256r1) using the 31-bit modular integer
layer and the `p256` curve arithmetic vendored from the
[p256 reference](https://github.com/oreparaz/p256), a minimization of BearSSL.

verification is a pure function of public data: a message, a signature, and a public
key. the module holds no state, allocates nothing on the verification path, and
performs no signing or key generation.

## choosing an entry point

``verify(signature:publicKey:message:)`` hashes the message with SHA-256 and
verifies the result. use it when the caller holds the message bytes.

``verify(signature:publicKey:digest:)-(_,_,UnsafeBufferPointer<UInt8>)`` verifies a
digest the caller already computed. use it when the message was hashed elsewhere — a streaming parser, a
transport that hands over a finished transcript, or `RAW_sha256` itself:

```swift
var hasher = RAW_sha256.Hasher()
try message.withUnsafeBufferPointer { try hasher.update($0) }
let digest = try hasher.finish()

let valid = verify(signature:signature, publicKey:key, digest:digest)
```

the digest overload also accepts a raw `UnsafeBufferPointer<UInt8>` for hashes that
did not come from `RAW_sha256`. the buffer is truncated to the curve order bit
length, as ECDSA requires, so a longer hash is accepted rather than rejected.

## public key encodings

both encodings from SEC 1 §2.3 are first-class:

- **uncompressed** — 65 bytes, `0x04` followed by the 32-byte `x` and `y`
  coordinates (``PublicKey/init(uncompressed:)``)
- **compressed** — 33 bytes, `0x02` or `0x03` followed by `x`, where the tag carries
  the parity of `y` (``PublicKey/init(compressed:)``)

`PublicKey` stores the affine coordinate pair, so either encoding produces the same
value for the same point and ``PublicKey/uncompressed`` / ``PublicKey/compressed``
render either form on demand.

construction validates that the decoded point satisfies the curve equation. a value
of `PublicKey` therefore always names a real point, and an off-curve key cannot reach
a verification call. that validation is a property of the type rather than a runtime
precondition the caller has to remember.

## what a failure means

``verify(signature:publicKey:message:)`` and both digest overloads return `false`
for every rejection, without distinguishing the cause. a `false`
result means the signature is not valid for that key and that message — whether the
signature was tampered with, produced by a different key, produced for different
content, or malformed in a way that survives `Signature` construction.

callers that must report a specific reason should treat the signature as opaque and
report the failure as a whole.
