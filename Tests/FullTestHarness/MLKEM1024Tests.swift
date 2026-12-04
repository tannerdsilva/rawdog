// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import Testing
import RAW
@testable import RAW_mlkem1024
@testable import __crawdog_mlkem1024

// verifies the FIPS 203 ML-KEM-1024 byte counts against the vendored C header constants.
extension rawdog_tests {
	@Suite("MLKEM1024Tests")
	struct TestMLKEM1024 {

		@Test func testExpectedLengths() {
			#expect(__CRAWDOG_MLKEM1024_CRYPTO_PUBLICKEYBYTES == 1568)
			#expect(__CRAWDOG_MLKEM1024_CRYPTO_SECRETKEYBYTES == 3168)
			#expect(__CRAWDOG_MLKEM1024_CRYPTO_CIPHERTEXTBYTES == 1568)
			#expect(__CRAWDOG_MLKEM1024_CRYPTO_BYTES == 32)
			#expect(MemoryLayout<PublicKey>.size == 1568)
			#expect(MemoryLayout<PrivateKey>.size == 3168)
			#expect(MemoryLayout<Ciphertext>.size == 1568)
			#expect(MemoryLayout<SharedSecret>.size == 32)
		}

		@Test func testKeyPairGeneration() throws {
			let (publicKey, _) = try generateMLKEM1024KeyPair()
			#expect(publicKey != PublicKey(RAW_staticbuff: PublicKey.RAW_staticbuff_zeroed()))
		}

		@Test func testEncapsulateDecapsulateRoundTrip() throws {
			let (publicKey, privateKey) = try generateMLKEM1024KeyPair()
			let (ciphertext, encapsulatedSecret) = try mlkem1024Encapsulate(publicKey: publicKey)
			let decapsulatedSecret = mlkem1024Decapsulate(cipherText: ciphertext, privateKey: privateKey)
			#expect(decapsulatedSecret == encapsulatedSecret)
		}

		@Test func testRoundTripAcrossMultipleKeypairs() throws {
			for _ in 0..<8 {
				let (publicKey, privateKey) = try generateMLKEM1024KeyPair()
				let (ciphertext, expected) = try mlkem1024Encapsulate(publicKey: publicKey)
				#expect(mlkem1024Decapsulate(cipherText: ciphertext, privateKey: privateKey) == expected)
			}
		}

		/// decapsulating a ciphertext against the wrong private key must NOT recover the true shared secret (implicit rejection).
		@Test func testImplicitRejectionWithWrongKey() throws {
			let (publicKeyA, _) = try generateMLKEM1024KeyPair()
			let (_, privateKeyB) = try generateMLKEM1024KeyPair()
			let (ciphertext, trueSecret) = try mlkem1024Encapsulate(publicKey: publicKeyA)
			let wrongSecret = mlkem1024Decapsulate(cipherText: ciphertext, privateKey: privateKeyB)
			#expect(wrongSecret != trueSecret)
		}

		/// deterministic keypair generation must produce identical keypairs from identical coins (verifies the derand C path).
		@Test func testDeterministicKeypair() throws {
			let coins = try generateSecureRandomBytes(count:64)
			var pk1 = [UInt8](repeating:0, count:1568)
			var sk1 = [UInt8](repeating:0, count:3168)
			var pk2 = [UInt8](repeating:0, count:1568)
			var sk2 = [UInt8](repeating:0, count:3168)
			coins.withUnsafeBufferPointer { coinsPtr in
				coinsPtr.baseAddress!.withMemoryRebound(to: UInt8.self, capacity:64) { ptr in
					_ = __crawdog_mlkem1024_crypto_kem_keypair_derand(&pk1, &sk1, ptr)
				}
			}
			coins.withUnsafeBufferPointer { coinsPtr in
				_ = __crawdog_mlkem1024_crypto_kem_keypair_derand(&pk2, &sk2, coinsPtr.baseAddress!)
			}
			#expect(pk1 == pk2)
			#expect(sk1 == sk2)
		}

		/// deterministic encapsulation must produce identical (ciphertext, secret) pairs from identical coins.
		@Test func testDeterministicEncapsulation() throws {
			let (publicKey, _) = try generateMLKEM1024KeyPair()
			let coins = try generateSecureRandomBytes(count:32)
			var ct1 = [UInt8](repeating:0, count:1568)
			var ss1 = [UInt8](repeating:0, count:32)
			var ct2 = [UInt8](repeating:0, count:1568)
			var ss2 = [UInt8](repeating:0, count:32)
			publicKey.RAW_access { pkPtr in
				coins.withUnsafeBufferPointer { coinsPtr in
					_ = __crawdog_mlkem1024_crypto_kem_enc_derand(&ct1, &ss1, pkPtr.baseAddress!, coinsPtr.baseAddress!)
					_ = __crawdog_mlkem1024_crypto_kem_enc_derand(&ct2, &ss2, pkPtr.baseAddress!, coinsPtr.baseAddress!)
				}
			}
			#expect(ct1 == ct2)
			#expect(ss1 == ss2)
		}

		/// the shared secret type must be usable as a staticbuff for downstream HKDF consumption.
		@Test func testSharedSecretStaticbuffAccess() throws {
			let (_, expected) = try mlkem1024Encapsulate(publicKey: try generateMLKEM1024KeyPair().publicKey)
			var collected = [UInt8]()
			expected.RAW_access { buffer in
				collected = Array(buffer)
			}
			#expect(collected.count == 32)
		}
	}
}
