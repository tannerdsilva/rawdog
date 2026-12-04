// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import RAW
import RAW_dh25519
import RAW_mlkem1024
import RAW_kdf
import RAW_sha256

/// FROZEN construction identifier. used as the HKDF salt. never change this value — it defines the combiner's identity.
/// exactly 32 bytes (digest size): the label is zero-padded so the HMAC key load is exact with no out-of-bounds read.
/// the zero padding is output-neutral (RFC 2104 key padding) — HMAC(salt) == HMAC(salt ‖ zeros).
private let constructionLabel: [UInt8] = Array("rawdog-hybridkem-v1".utf8) + [UInt8](repeating:0, count:13)

/// FROZEN algorithm identifier. used as the HKDF info string. identifies the specific hybrid algorithm pair.
private let algorithmLabel = Array("x25519-mlkem1024".utf8)

/// byte length of the x25519 half of the hybrid key material. occupies the FIRST bytes of the hybrid staticbuff layout.
private let x25519HalfBytes = 32

/// the hybrid shared secret produced by the combiner. 32 bytes.
@RAW_staticbuff(bytes: 32)
public struct HybridSharedSecret: Sendable, Hashable, Comparable, Equatable {}

/// hybrid private key: x25519 private key (32 bytes) followed by ML-KEM-1024 private key (3,168 bytes). total 3,200 bytes.
/// the wire/storage layout is FROZEN: x25519 half first, ML-KEM half second, no padding.
@RAW_staticbuff(bytes: 3200)
public struct HybridPrivateKey: Sendable, Hashable, Comparable, Equatable {}

/// hybrid public key: x25519 public key (32 bytes) followed by ML-KEM-1024 public key (1,568 bytes). total 1,600 bytes.
/// the wire/storage layout is FROZEN: x25519 half first, ML-KEM half second, no padding.
@RAW_staticbuff(bytes: 1600)
public struct HybridPublicKey: Sendable, Hashable, Comparable, Equatable {}

/// the hybrid combiner. binds the x25519 shared key and the ML-KEM-1024 shared secret into one 32-byte secret through
/// HKDF-SHA256 (RFC 5869) with frozen domain-separation labels. construction is structurally modeled on the X-Wing
/// hybrid KEM (draft-connolly-cfrg-xwing-kem), with SHA-256 as the extract/expand hash.
/// both input halves are required to recover the output — breaking either alone is insufficient.
public func computeHybridSecret(x25519SharedKey:RAW_dh25519.SharedKey, mlKemSharedSecret:RAW_mlkem1024.SharedSecret) throws -> HybridSharedSecret {
	var ikm = [UInt8]()
	x25519SharedKey.RAW_access { ikm.append(contentsOf:$0) }
	mlKemSharedSecret.RAW_access { ikm.append(contentsOf:$0) }
	let okm = try RAW_sha256.Hasher<Hash>.hkdf(key:ikm, salt:constructionLabel, info:algorithmLabel, outputLength:32)
	return okm.withUnsafeBufferPointer { okmBuffer in
		return HybridSharedSecret(RAW_decode:UnsafeRawPointer(okmBuffer.baseAddress!))!
	}
}

/// generates a new hybrid keypair. the x25519 private half and the ML-KEM-1024 private half are both held in mlock'd, self-wiping memory.
public func generateHybridKeyPair() throws -> (publicKey: HybridPublicKey, privateKey: MemoryGuarded<HybridPrivateKey>) {
	let x25519Private = try MemoryGuarded<RAW_dh25519.PrivateKey>.new()
	let x25519Public = RAW_dh25519.PublicKey(privateKey:x25519Private)
	let (mlkemPublic, mlkemPrivate) = try generateMLKEM1024KeyPair()

	let hybridPrivate = try MemoryGuarded<HybridPrivateKey>.blank()
	hybridPrivate.RAW_access_mutating { hybridPtr in
		x25519Private.RAW_access { xBytes in
			_ = RAW_memcpy(hybridPtr.baseAddress!, xBytes.baseAddress!, x25519HalfBytes)
		}
		mlkemPrivate.RAW_access { mlBytes in
			_ = RAW_memcpy(hybridPtr.baseAddress!.advanced(by:x25519HalfBytes), mlBytes.baseAddress!, 3168)
		}
	}

	let hybridPublic = HybridPublicKey(x25519:x25519Public, mlKem:mlkemPublic)

	return (publicKey: hybridPublic, privateKey: hybridPrivate)
}

// MARK: - assembly from existing key halves

extension HybridPublicKey {
	/// assembles a hybrid public key from an existing x25519 public key half and an existing ML-KEM-1024 public key half.
	/// the halves are independent — no generation-time binding exists — so assembly is cryptographically equivalent to fresh generation.
	public init(x25519:RAW_dh25519.PublicKey, mlKem:RAW_mlkem1024.PublicKey) {
		self = HybridPublicKey(RAW_staticbuff:HybridPublicKey.RAW_staticbuff_zeroed())
		self.RAW_access_mutating { pubPtr in
			x25519.RAW_access { xBytes in
				_ = RAW_memcpy(pubPtr.baseAddress!, xBytes.baseAddress!, x25519HalfBytes)
			}
			mlKem.RAW_access { mlBytes in
				_ = RAW_memcpy(pubPtr.baseAddress!.advanced(by:x25519HalfBytes), mlBytes.baseAddress!, 1568)
			}
		}
	}
}

extension MemoryGuarded where GuardedStaticbuffType == HybridPrivateKey {
	/// assembles a guarded hybrid private key from existing guarded x25519 and ML-KEM-1024 private keys.
	/// both halves remain independent secrets; this only writes them into the frozen hybrid layout.
	public static func assembling(x25519Private:MemoryGuarded<RAW_dh25519.PrivateKey>, mlKemPrivate:MemoryGuarded<RAW_mlkem1024.PrivateKey>) throws -> MemoryGuarded<HybridPrivateKey> {
		let hybrid = try MemoryGuarded<HybridPrivateKey>.blank()
		hybrid.RAW_access_mutating { hybridPtr in
			x25519Private.RAW_access { xBytes in
				_ = RAW_memcpy(hybridPtr.baseAddress!, xBytes.baseAddress!, x25519HalfBytes)
			}
			mlKemPrivate.RAW_access { mlBytes in
				_ = RAW_memcpy(hybridPtr.baseAddress!.advanced(by:x25519HalfBytes), mlBytes.baseAddress!, 3168)
			}
		}
		return hybrid
	}
}

/// hybrid encapsulation. generates a fresh ephemeral x25519 keypair, performs the x25519 ephemeral-static DH against the
/// public key's x25519 half, encapsulates against the ML-KEM-1024 half, and combines both secrets.
/// returns the ephemeral public key (needed by the decapsulating side) and the ML-KEM ciphertext to transmit, alongside the shared secret.
public func hybridEncapsulate(publicKey:HybridPublicKey) throws -> (ephemeralPublicKey:RAW_dh25519.PublicKey, ciphertext:RAW_mlkem1024.Ciphertext, sharedSecret:HybridSharedSecret) {
	let ephemeralPrivate = try MemoryGuarded<RAW_dh25519.PrivateKey>.new()
	let ephemeralPublic = RAW_dh25519.PublicKey(privateKey:ephemeralPrivate)

	let x25519Shared = try MemoryGuarded<RAW_dh25519.SharedKey>.compute(privateKey:ephemeralPrivate, publicKey:x25519PublicKeyHalf(of:publicKey))
	let (ciphertext, mlkemSecret) = try mlkem1024Encapsulate(publicKey:mlKemPublicKeyHalf(of:publicKey))

	let sharedSecret = try computeHybridSecret(x25519SharedKey:sharedKeyValue(of:x25519Shared), mlKemSharedSecret:mlkemSecret)
	return (ephemeralPublicKey:ephemeralPublic, ciphertext:ciphertext, sharedSecret:sharedSecret)
}

/// hybrid decapsulation. recovers the x25519 half from the static private key and the peer's ephemeral public key,
/// decapsulates the ML-KEM ciphertext with the private key's ML-KEM half, and combines both secrets.
/// on an invalid ML-KEM ciphertext, the implicit-rejection secret flows through the combiner.
public func hybridDecapsulate(ephemeralPublicKey:RAW_dh25519.PublicKey, ciphertext:RAW_mlkem1024.Ciphertext, privateKey:MemoryGuarded<HybridPrivateKey>) throws -> HybridSharedSecret {
	let x25519Private = try x25519PrivateKeyHalf(of:privateKey)
	let x25519Shared = try MemoryGuarded<RAW_dh25519.SharedKey>.compute(privateKey:x25519Private, publicKey:ephemeralPublicKey)
	let mlkemPrivate = try mlKemPrivateKeyHalf(of:privateKey)
	let mlkemSecret = mlkem1024Decapsulate(cipherText:ciphertext, privateKey:mlkemPrivate)
	return try computeHybridSecret(x25519SharedKey:sharedKeyValue(of:x25519Shared), mlKemSharedSecret:mlkemSecret)
}

// MARK: - half extraction helpers

/// copies the x25519 public key half (first 32 bytes) out of a hybrid public key.
private func x25519PublicKeyHalf(of hybrid:HybridPublicKey) -> RAW_dh25519.PublicKey {
	var out = RAW_dh25519.PublicKey(RAW_staticbuff:RAW_dh25519.PublicKey.RAW_staticbuff_zeroed())
	hybrid.RAW_access { hybridPtr in
		out.RAW_access_mutating { outPtr in
			_ = RAW_memcpy(outPtr.baseAddress!, hybridPtr.baseAddress!, x25519HalfBytes)
		}
	}
	return out
}

/// copies the ML-KEM-1024 public key half (bytes 32..<1600) out of a hybrid public key.
private func mlKemPublicKeyHalf(of hybrid:HybridPublicKey) -> RAW_mlkem1024.PublicKey {
	var out = RAW_mlkem1024.PublicKey(RAW_staticbuff:RAW_mlkem1024.PublicKey.RAW_staticbuff_zeroed())
	hybrid.RAW_access { hybridPtr in
		out.RAW_access_mutating { outPtr in
			_ = RAW_memcpy(outPtr.baseAddress!, hybridPtr.baseAddress!.advanced(by:x25519HalfBytes), 1568)
		}
	}
	return out
}

/// copies the x25519 private key half (first 32 bytes) out of a guarded hybrid private key, into its own guarded storage.
private func x25519PrivateKeyHalf(of hybrid:MemoryGuarded<HybridPrivateKey>) throws -> MemoryGuarded<RAW_dh25519.PrivateKey> {
	var bytes = [UInt8](repeating:0, count:x25519HalfBytes)
	hybrid.RAW_access { hybridPtr in
		for i in 0..<x25519HalfBytes {
			bytes[i] = hybridPtr[i]
		}
	}
	return try bytes.withUnsafeBufferPointer { bytesBuffer in
		return MemoryGuarded<RAW_dh25519.PrivateKey>(RAW_decode:bytesBuffer.baseAddress!, count:x25519HalfBytes)!
	}
}

/// copies the ML-KEM-1024 private key half (bytes 32..<3200) out of a guarded hybrid private key, into its own guarded storage.
private func mlKemPrivateKeyHalf(of hybrid:MemoryGuarded<HybridPrivateKey>) throws -> MemoryGuarded<RAW_mlkem1024.PrivateKey> {
	var bytes = [UInt8](repeating:0, count:3168)
	hybrid.RAW_access { hybridPtr in
		for i in 0..<3168 {
			bytes[i] = hybridPtr[i + x25519HalfBytes]
		}
	}
	return try bytes.withUnsafeBufferPointer { bytesBuffer in
		return MemoryGuarded<RAW_mlkem1024.PrivateKey>(RAW_decode:bytesBuffer.baseAddress!, count:3168)!
	}
}

/// converts a guarded x25519 shared key into its staticbuff value form.
private func sharedKeyValue(of guarded:MemoryGuarded<RAW_dh25519.SharedKey>) -> RAW_dh25519.SharedKey {
	var out = RAW_dh25519.SharedKey(RAW_staticbuff:RAW_dh25519.SharedKey.RAW_staticbuff_zeroed())
	guarded.RAW_access { guardedPtr in
		out.RAW_access_mutating { outPtr in
			_ = RAW_memcpy(outPtr.baseAddress!, guardedPtr.baseAddress!, 32)
		}
	}
	return out
}
