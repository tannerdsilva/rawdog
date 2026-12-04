// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import __crawdog_mldsa87
import RAW

/// ML-DSA-87 public key. FIPS 204 highest security level.
@RAW_staticbuff(bytes: 2592)
public struct PublicKey: Sendable, Hashable, Comparable, Equatable {}

/// ML-DSA-87 private key. FIPS 204 highest security level. held in mlock'd, self-wiping memory.
@RAW_staticbuff(bytes: 4896)
public struct PrivateKey: Sendable, Hashable, Comparable, Equatable {}

/// ML-DSA-87 signature. FIPS 204 highest security level.
@RAW_staticbuff(bytes: 4627)
public struct Signature: Sendable, Hashable, Comparable, Equatable {}

/// error thrown when the signing context string exceeds 255 bytes (FIPS 204 limit).
public struct MLDSA87ContextTooLongError: Swift.Error {}
/// error thrown when keypair generation randomness cannot be sourced.
public struct MLDSA87RandomnessError: Swift.Error {}

/// number of random bytes required for ML-DSA-87 keypair generation (the FIPS 204 xi seed).
private let keypairSeedBytes = 32
/// number of random bytes required for hedged ML-DSA-87 signing.
private let hedgedRandomnessBytes = 32

/// generates a new ML-DSA-87 keypair. the private key is returned in mlock'd, self-wiping memory.
public func generateMLDSA87KeyPair() throws -> (publicKey: PublicKey, privateKey: MemoryGuarded<PrivateKey>) {
	let seed = try generateSecureRandomBytes(count:keypairSeedBytes)
	let privKeyBuff = try MemoryGuarded<PrivateKey>.blank()
	var pubKeyBuff = PublicKey(RAW_staticbuff: PublicKey.RAW_staticbuff_zeroed())
	seed.withUnsafeBufferPointer { seedPtr in
		privKeyBuff.RAW_access_mutating { skPtr in
			pubKeyBuff.RAW_access_mutating { pkPtr in
				_ = __crawdog_mldsa87_crypto_sign_keypair_derand(pkPtr.baseAddress!, skPtr.baseAddress!, seedPtr.baseAddress!)
			}
		}
	}
	return (publicKey: pubKeyBuff, privateKey: privKeyBuff)
}

/// signs a message with the private key using hedged signing (FIPS 204 randomized: internal randomness
/// is sourced from the system CSPRNG and mixed into the challenge derivation).
/// - parameters:
///		- message: the message to sign
///		- context: optional context string (0-255 bytes). defaults to empty.
///		- privateKey: the signing private key
public func mlDsa87Sign(message:[UInt8], context:[UInt8] = [], privateKey:MemoryGuarded<PrivateKey>) throws -> Signature {
	guard context.count <= 255 else {
		throw MLDSA87ContextTooLongError()
	}
	let randomness = try generateSecureRandomBytes(count:hedgedRandomnessBytes)
	return try signImpl(message:message, context:context, privateKey:privateKey, hedgedRandomness:randomness)
}

/// signs a message with the private key deterministically (FIPS 204 pure: no randomness is mixed into the
/// challenge derivation). the same message, context, and key always produce the same signature.
/// - parameters:
///		- message: the message to sign
///		- context: optional context string (0-255 bytes). defaults to empty.
///		- privateKey: the signing private key
public func mlDsa87SignDeterministic(message:[UInt8], context:[UInt8] = [], privateKey:MemoryGuarded<PrivateKey>) throws -> Signature {
	guard context.count <= 255 else {
		throw MLDSA87ContextTooLongError()
	}
	return try signImpl(message:message, context:context, privateKey:privateKey, hedgedRandomness:nil)
}

/// verifies a signature against a message and public key.
/// - parameters:
///		- signature: the signature to verify
///		- message: the message that was signed
///		- context: optional context string (0-255 bytes). must match the signing context. defaults to empty.
///		- publicKey: the verification public key
/// - returns: true if the signature is valid for the message and context, false otherwise.
public func mlDsa87Verify(signature:Signature, message:[UInt8], context:[UInt8] = [], publicKey:PublicKey) -> Bool {
	guard context.count <= 255 else {
		return false
	}
	return signature.RAW_access { sigPtr in
		publicKey.RAW_access { pkPtr in
			context.withUnsafeBufferPointer { ctxPtr in
				message.withUnsafeBufferPointer { msgPtr in
					let rc = __crawdog_mldsa87_crypto_sign_verify_ctx(sigPtr.baseAddress!, sigPtr.count, msgPtr.baseAddress, msgPtr.count, ctxPtr.baseAddress, context.count, pkPtr.baseAddress!)
					return rc == 0
				}
			}
		}
	}
}

// MARK: - internal

/// shared signing path. hedgedRandomness of nil = deterministic (FIPS 204 pure, rnd = 0^32).
private func signImpl(message:[UInt8], context:[UInt8], privateKey:MemoryGuarded<PrivateKey>, hedgedRandomness:[UInt8]?) throws -> Signature {
	return try context.withUnsafeBufferPointer { ctxPtr in
		return try message.withUnsafeBufferPointer { msgPtr -> Signature in
			var sigBuff = Signature(RAW_staticbuff: Signature.RAW_staticbuff_zeroed())
			var siglen = size_t(0)
			let rc: Int32 = try privateKey.RAW_access { skPtr in
				return try sigBuff.RAW_access_mutating { sigPtr in
					if let randomness = hedgedRandomness {
						return randomness.withUnsafeBufferPointer { rndPtr in
							return __crawdog_mldsa87_crypto_sign_signature_ctx_rnd(sigPtr.baseAddress!, &siglen, msgPtr.baseAddress, msgPtr.count, ctxPtr.baseAddress, context.count, skPtr.baseAddress!, rndPtr.baseAddress!)
						}
					} else {
						return __crawdog_mldsa87_crypto_sign_signature_ctx_deterministic(sigPtr.baseAddress!, &siglen, msgPtr.baseAddress, msgPtr.count, ctxPtr.baseAddress, context.count, skPtr.baseAddress!)
					}
				}
			}
			guard rc == 0, siglen == MemoryLayout<Signature>.size else {
				throw MLDSA87RandomnessError()
			}
			return sigBuff
		}
	}
}
