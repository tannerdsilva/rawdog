// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import Testing
import RAW
@testable import RAW_hybridkem
@testable import RAW_dh25519
@testable import RAW_mlkem1024

extension rawdog_tests {
	@Suite("HybridKEMTests")
	struct TestHybridKEM {

		/// fixed x25519 shared key used for the combiner KAT: 0x00 ..< 0x20
		private static let katX25519SharedKey: [UInt8] = Array(0x00..<0x20)
		/// fixed ML-KEM-1024 shared secret used for the combiner KAT: 0x20 ..< 0x40
		private static let katMLKEMSharedSecret: [UInt8] = Array(0x20..<0x40)
		/// FROZEN expected combiner output: HKDF-SHA256(ikm = x25519 || mlkem, salt = "rawdog-hybridkem-v1", info = "x25519-mlkem1024", 32)
		/// independently computed against RFC 5869 with hashlib. if this test fails, the combiner construction has changed — that must never happen silently.
		private static let katExpectedOutput: [UInt8] = [
			0x6b, 0xb2, 0x02, 0xb6, 0xb4, 0xf5, 0x3e, 0x33, 0x02, 0x5a, 0x9f, 0x89, 0x52, 0x5f, 0x31, 0xcd,
			0x98, 0x70, 0xef, 0xf9, 0x26, 0x91, 0xec, 0xc8, 0xd1, 0x23, 0xb7, 0x10, 0x4c, 0x88, 0x9a, 0x61
		]

		private static func katSecret(_ bytes:[UInt8]) -> HybridSharedSecret {
			return bytes.withUnsafeBufferPointer { buffer in
				return HybridSharedSecret(RAW_decode:UnsafeRawPointer(buffer.baseAddress!))!
			}
		}
		private static func katXKey(_ bytes:[UInt8]) -> RAW_dh25519.SharedKey {
			return bytes.withUnsafeBufferPointer { buffer in
				return RAW_dh25519.SharedKey(RAW_decode:UnsafeRawPointer(buffer.baseAddress!))!
			}
		}
		private static func katMLSecret(_ bytes:[UInt8]) -> RAW_mlkem1024.SharedSecret {
			return bytes.withUnsafeBufferPointer { buffer in
				return RAW_mlkem1024.SharedSecret(RAW_decode:UnsafeRawPointer(buffer.baseAddress!))!
			}
		}
		private static func bytes(of secret:HybridSharedSecret) -> [UInt8] {
			var collected = [UInt8]()
			secret.RAW_access { collected.append(contentsOf:$0) }
			return collected
		}

		@Test func testExpectedLengths() {
			#expect(MemoryLayout<HybridSharedSecret>.size == 32)
			#expect(MemoryLayout<HybridPrivateKey>.size == 3200)
			#expect(MemoryLayout<HybridPublicKey>.size == 1600)
		}

		/// the combiner must produce exactly the independently-computed RFC 5869 vector. FROZEN.
		@Test func testCombinerKnownAnswer() throws {
			let output = try computeHybridSecret(
				x25519SharedKey:Self.katXKey(Self.katX25519SharedKey),
				mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret)
			)
			#expect(Self.bytes(of:output) == Self.katExpectedOutput)
		}

		/// the combiner must be deterministic: same inputs, same output.
		@Test func testCombinerDeterministic() throws {
			let a = try computeHybridSecret(x25519SharedKey:Self.katXKey(Self.katX25519SharedKey), mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret))
			let b = try computeHybridSecret(x25519SharedKey:Self.katXKey(Self.katX25519SharedKey), mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret))
			#expect(a == b)
		}

		/// swapping the two halves must change the output — the concatenation order is part of the frozen construction.
		@Test func testCombinerOrderMatters() throws {
			let correct = try computeHybridSecret(x25519SharedKey:Self.katXKey(Self.katX25519SharedKey), mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret))
			let swapped = try computeHybridSecret(x25519SharedKey:Self.katXKey(Self.katMLKEMSharedSecret), mlKemSharedSecret:Self.katMLSecret(Self.katX25519SharedKey))
			#expect(correct != swapped)
		}

		/// different inputs must produce different outputs (domain-separation sanity).
		@Test func testCombinerInputSensitivity() throws {
			var otherX = Self.katX25519SharedKey
			otherX[0] ^= 0xff
			let a = try computeHybridSecret(x25519SharedKey:Self.katXKey(Self.katX25519SharedKey), mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret))
			let b = try computeHybridSecret(x25519SharedKey:Self.katXKey(otherX), mlKemSharedSecret:Self.katMLSecret(Self.katMLKEMSharedSecret))
			#expect(a != b)
		}

		@Test func testHybridKeyPairGeneration() throws {
			let (publicKey, _) = try generateHybridKeyPair()
			#expect(publicKey != HybridPublicKey(RAW_staticbuff:HybridPublicKey.RAW_staticbuff_zeroed()))
		}

		/// full hybrid KEM round trip: encapsulate → decapsulate must recover the same secret.
		@Test func testHybridRoundTrip() throws {
			let (publicKey, privateKey) = try generateHybridKeyPair()
			let (ephemeralPublicKey, ciphertext, encapsulatedSecret) = try hybridEncapsulate(publicKey:publicKey)
			let decapsulatedSecret = try hybridDecapsulate(ephemeralPublicKey:ephemeralPublicKey, ciphertext:ciphertext, privateKey:privateKey)
			#expect(decapsulatedSecret == encapsulatedSecret)
		}

		@Test func testHybridRoundTripMultipleKeypairs() throws {
			for _ in 0..<4 {
				let (publicKey, privateKey) = try generateHybridKeyPair()
				let (ephemeralPublicKey, ciphertext, expected) = try hybridEncapsulate(publicKey:publicKey)
				#expect(try hybridDecapsulate(ephemeralPublicKey:ephemeralPublicKey, ciphertext:ciphertext, privateKey:privateKey) == expected)
			}
		}

		/// an invalid ML-KEM ciphertext must NOT recover the true secret — implicit rejection flows through the combiner.
		@Test func testImplicitRejectionThroughCombiner() throws {
			let (publicKeyA, privateKeyA) = try generateHybridKeyPair()
			let (_, privateKeyB) = try generateHybridKeyPair()
			let (ephemeralPublicKey, ciphertext, trueSecret) = try hybridEncapsulate(publicKey:publicKeyA)
			let wrongSecret = try hybridDecapsulate(ephemeralPublicKey:ephemeralPublicKey, ciphertext:ciphertext, privateKey:privateKeyB)
			#expect(wrongSecret != trueSecret)
			// keypair A's own decapsulation still works (sanity)
			let correctSecret = try hybridDecapsulate(ephemeralPublicKey:ephemeralPublicKey, ciphertext:ciphertext, privateKey:privateKeyA)
			#expect(correctSecret == trueSecret)
		}

		/// assembling a hybrid keypair from the halves of a generated keypair must reproduce the identical keys — pins the frozen layout.
		@Test func testAssemblyReproducesGeneratedKeys() throws {
			let (publicKey, privateKey) = try generateHybridKeyPair()

			// extract halves from the hybrid public key
			var xPubBytes = [UInt8](repeating:0, count:32)
			var mlPubBytes = [UInt8](repeating:0, count:1568)
			publicKey.RAW_access { hybridPtr in
				for i in 0..<32 { xPubBytes[i] = hybridPtr[i] }
				for i in 0..<1568 { mlPubBytes[i] = hybridPtr[i + 32] }
			}
			let xPub = xPubBytes.withUnsafeBufferPointer { RAW_dh25519.PublicKey(RAW_decode:UnsafeRawPointer($0.baseAddress!))! }
			let mlPub = mlPubBytes.withUnsafeBufferPointer { RAW_mlkem1024.PublicKey(RAW_decode:UnsafeRawPointer($0.baseAddress!))! }

			// extract guarded private halves
			var xPrivBytes = [UInt8](repeating:0, count:32)
			var mlPrivBytes = [UInt8](repeating:0, count:3168)
			privateKey.RAW_access { hybridPtr in
				for i in 0..<32 { xPrivBytes[i] = hybridPtr[i] }
				for i in 0..<3168 { mlPrivBytes[i] = hybridPtr[i + 32] }
			}
			let xPriv = try xPrivBytes.withUnsafeBufferPointer { MemoryGuarded<RAW_dh25519.PrivateKey>(RAW_decode:$0.baseAddress!, count:32)! }
			let mlPriv = try mlPrivBytes.withUnsafeBufferPointer { MemoryGuarded<RAW_mlkem1024.PrivateKey>(RAW_decode:$0.baseAddress!, count:3168)! }

			// reassemble and compare
			let reassembledPublic = HybridPublicKey(x25519:xPub, mlKem:mlPub)
			let reassembledPrivate = try MemoryGuarded<HybridPrivateKey>.assembling(x25519Private:xPriv, mlKemPrivate:mlPriv)
			#expect(reassembledPublic == publicKey)
			var originalBytes = [UInt8](); var reassembledBytes = [UInt8]()
			privateKey.RAW_access { originalBytes.append(contentsOf:$0) }
			reassembledPrivate.RAW_access { reassembledBytes.append(contentsOf:$0) }
			#expect(originalBytes == reassembledBytes)
		}

		/// a hybrid keypair assembled from independently-generated halves must work as a complete hybrid KEM.
		@Test func testAssembledKeypairRoundTrip() throws {
			// generate the two halves independently, as a WireGuard-style consumer would:
			// existing static X25519 identity + a fresh ML-KEM keypair
			let x25519Private = try MemoryGuarded<RAW_dh25519.PrivateKey>.new()
			let x25519Public = RAW_dh25519.PublicKey(privateKey:x25519Private)
			let (mlkemPublic, mlkemPrivate) = try generateMLKEM1024KeyPair()

			let publicKey = HybridPublicKey(x25519:x25519Public, mlKem:mlkemPublic)
			let privateKey = try MemoryGuarded<HybridPrivateKey>.assembling(x25519Private:x25519Private, mlKemPrivate:mlkemPrivate)

			let (ephemeralPublicKey, ciphertext, encapsulatedSecret) = try hybridEncapsulate(publicKey:publicKey)
			let decapsulatedSecret = try hybridDecapsulate(ephemeralPublicKey:ephemeralPublicKey, ciphertext:ciphertext, privateKey:privateKey)
			#expect(decapsulatedSecret == encapsulatedSecret)
		}

		/// a fresh encapsulation against the same public key must produce a different secret (fresh ephemeral each time).
		@Test func testFreshEphemeralsGiveFreshSecrets() throws {
			let (publicKey, privateKey) = try generateHybridKeyPair()
			let result1 = try hybridEncapsulate(publicKey:publicKey)
			let result2 = try hybridEncapsulate(publicKey:publicKey)
			#expect(result1.sharedSecret != result2.sharedSecret)
			#expect(result1.ephemeralPublicKey != result2.ephemeralPublicKey)
			// both encapsulations decapsulate correctly against the static private key
			#expect(try hybridDecapsulate(ephemeralPublicKey:result1.ephemeralPublicKey, ciphertext:result1.ciphertext, privateKey:privateKey) == result1.sharedSecret)
			#expect(try hybridDecapsulate(ephemeralPublicKey:result2.ephemeralPublicKey, ciphertext:result2.ciphertext, privateKey:privateKey) == result2.sharedSecret)
		}
	}
}
