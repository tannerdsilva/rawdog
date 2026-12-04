// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import __crawdog_mlkem1024
import RAW

/// ML-KEM-1024 public key. FIPS 203 level 5.
@RAW_staticbuff(bytes: 1568)
public struct PublicKey: Sendable, Hashable, Comparable, Equatable {}

/// ML-KEM-1024 private key. FIPS 203 level 5. held in mlock'd, self-wiping memory.
@RAW_staticbuff(bytes: 3168)
public struct PrivateKey: Sendable, Hashable, Comparable, Equatable {}

/// ML-KEM-1024 ciphertext. FIPS 203 level 5.
@RAW_staticbuff(bytes: 1568)
public struct Ciphertext: Sendable, Hashable, Comparable, Equatable {}

/// ML-KEM-1024 shared secret. 32 bytes.
@RAW_staticbuff(bytes: 32)
public struct SharedSecret: Sendable, Hashable, Comparable, Equatable {}

/// error thrown when keypair generation randomness cannot be sourced.
public struct MLKEM1024RandomnessError: Swift.Error {}

/// number of random bytes required for ML-KEM-1024 keypair generation (d || z).
private let keypairCoinBytes = 2 * 32
/// number of random bytes required for ML-KEM-1024 encapsulation (m).
private let encapsulationCoinBytes = 32

/// generates a new ML-KEM-1024 keypair. the private key is returned in mlock'd, self-wiping memory.
public func generateMLKEM1024KeyPair() throws -> (publicKey: PublicKey, privateKey: MemoryGuarded<PrivateKey>) {
	let coins = try generateSecureRandomBytes(count:keypairCoinBytes)
	let privKeyBuff = try MemoryGuarded<PrivateKey>.blank()
	var pubKeyBuff = PublicKey(RAW_staticbuff: PublicKey.RAW_staticbuff_zeroed())
	coins.withUnsafeBufferPointer { coinsPtr in
		privKeyBuff.RAW_access_mutating { skPtr in
			pubKeyBuff.RAW_access_mutating { pkPtr in
				_ = __crawdog_mlkem1024_crypto_kem_keypair_derand(pkPtr.baseAddress!, skPtr.baseAddress!, coinsPtr.baseAddress!)
			}
		}
	}
	return (publicKey: pubKeyBuff, privateKey: privKeyBuff)
}

/// encapsulates a shared secret against a public key. returns the ciphertext to transmit and the encapsulated shared secret.
public func mlkem1024Encapsulate(publicKey: PublicKey) throws -> (ciphertext: Ciphertext, sharedSecret: SharedSecret) {
	let coins = try generateSecureRandomBytes(count:encapsulationCoinBytes)
	var cipherText = Ciphertext(RAW_staticbuff: Ciphertext.RAW_staticbuff_zeroed())
	var sharedSecret = SharedSecret(RAW_staticbuff: SharedSecret.RAW_staticbuff_zeroed())

	coins.withUnsafeBufferPointer { coinsPtr in
		publicKey.RAW_access { pkPtr in
			cipherText.RAW_access_mutating { ccPtr in
				sharedSecret.RAW_access_mutating { ssPtr in
					_ = __crawdog_mlkem1024_crypto_kem_enc_derand(ccPtr.baseAddress!, ssPtr.baseAddress!, pkPtr.baseAddress!, coinsPtr.baseAddress!)
				}
			}
		}
	}

	return (ciphertext: cipherText, sharedSecret: sharedSecret)
}

/// decapsulates a ciphertext against a private key, recovering the shared secret.
/// on invalid ciphertexts, a pseudo-random secret is returned (FIPS 203 implicit rejection).
public func mlkem1024Decapsulate(cipherText: Ciphertext, privateKey: MemoryGuarded<PrivateKey>) -> SharedSecret {
	var sharedSecret = SharedSecret(RAW_staticbuff: SharedSecret.RAW_staticbuff_zeroed())

	privateKey.RAW_access { skPtr in
		cipherText.RAW_access { ccPtr in
			sharedSecret.RAW_access_mutating { ssPtr in
				_ = __crawdog_mlkem1024_crypto_kem_dec(ssPtr.baseAddress!, ccPtr.baseAddress!, skPtr.baseAddress!)
			}
		}
	}

	return sharedSecret
}
