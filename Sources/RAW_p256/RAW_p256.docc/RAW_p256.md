# ``RAW_p256``

ecdsa signature verification over NIST P-256 (secp256r1).

the `RAW_p256` module verifies signatures produced by any P-256 signer — openssl,
a hardware token, a TLS peer — against a public key in either standard wire
encoding. it carries no private-key material and performs no signing.

at a glance:

- ``PublicKey`` — the affine point, validated on construction against the curve
  equation, constructible from the compressed or uncompressed encoding
- ``Signature`` — the raw `(r, s)` pair, 64 bytes
- ``verify(signature:publicKey:message:)`` — hash with SHA-256 and verify in one call
- `verify(signature:publicKey:digest:)` — verify a digest you already hold,
  including one produced by `RAW_sha256`

```swift
let key = peerKeyBytes.withUnsafeBufferPointer { PublicKey(uncompressed:$0) }!
let signature = signatureBytes.withUnsafeBytes { Signature(RAW_decode:$0) }!
let valid = message.withUnsafeBufferPointer {
    verify(signature:signature, publicKey:key, message:$0)
}
```

## Topics

### keys and signatures

- ``PublicKey``
- ``Signature``

### verification

- ``verify(signature:publicKey:message:)``
- ``verify(signature:publicKey:digest:)-(_,_,UnsafeBufferPointer<UInt8>)``
- ``verify(signature:publicKey:digest:)-(_,_,.Hash)``

### articles

- <doc:Verification>
