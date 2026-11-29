// LICENSE MIT
// copyright (c) tanner silva 2024. all rights reserved.
import Testing
import Foundation
import RAW
import RAW_hex
import RAW_sha256
import RAW_p256
import __crawdog_p256

extension rawdog_tests {

	/// a single ecdsa verification vector in the nist cavp p-256/sha-256 format.
	fileprivate struct P256Vector {
		let message:[UInt8]
		let publicX:[UInt8]
		let publicY:[UInt8]
		let r:[UInt8]
		let s:[UInt8]
		let valid:Bool

		/// the public key in its uncompressed point encoding.
		var publicKeyBytes:[UInt8] {
			return [0x04] + publicX + publicY
		}

		/// the public key in its compressed point encoding.
		var compressedPublicKeyBytes:[UInt8] {
			return [((publicY[publicY.count - 1] & 1) == 0) ? 0x02 : 0x03] + publicX
		}

		/// the raw (r, s) signature.
		var signatureBytes:[UInt8] {
			return r + s
		}

		/// the decoded public key, when the vector describes a point on the curve.
		var publicKey:PublicKey? {
			return publicKeyBytes.withUnsafeBufferPointer { PublicKey(uncompressed:$0) }
		}

		/// the typed signature.
		var signature:Signature {
			return signatureBytes.withUnsafeBytes { Signature(RAW_decode:$0)! }
		}
	}

	/// a signature produced by openssl over a known message, for cross-implementation checking.
	fileprivate struct P256CrossCheck {
		let name:String
		let message:[UInt8]
		let r:String
		let s:String
	}

	/// the public key that produced every ``P256CrossCheck`` signature, uncompressed.
	fileprivate static let openSSLPublicKey = "04bad6db310d3888e304174838f5e8eb5eb86205dd83644b699fca2cb74e791168f21235421820a796cc64aa8feb483ac44c07b0ca796e83896352ba16314ea829"

	/// the same key in its compressed point encoding.
	fileprivate static let openSSLCompressedPublicKey = "03bad6db310d3888e304174838f5e8eb5eb86205dd83644b699fca2cb74e791168"

	/// a public key that belongs to no signature in this suite.
	fileprivate static let unassociatedPublicKey = "047a962a888f58adfa78e2de018fed6c1a31db9e36be42aaab2937e666d2edbcaa4b95f9232aa9d1476abccd29989f65baf6b1ae1db1bfe771704ad2ac3c78f7de"

	/// signatures over the empty message and over a message spanning several sha-256 blocks.
	fileprivate static let openSSLSignatures:[P256CrossCheck] = [
		P256CrossCheck(
			name:"empty message",
			message:[],
			r:"2d7af334c9de191b8ad77a67393df17928856e93a28b8816f877ecca6c03e90e",
			s:"096457a2a9b5f50b14543ea41697b11a4e9e9ae25e8b5996892a1bdc73e360a1"
		),
		P256CrossCheck(
			name:"1000-byte message",
			message:(0..<1000).map { UInt8(($0 * 7) % 256) },
			r:"de770f39696af33110e916f2615e2998f4f767a4ad43f1eff7d115fefaf219a7",
			s:"19c4c9eafa733782e3a08d12839e03eb4d36041dcfbddcb38c799a735976809c"
		)
	]

	/// the sha-256 digest of the empty message.
	fileprivate static let emptyMessageDigest = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

	/// parse the nist cavp verification vector file shipped with the test target.
	fileprivate static func loadVectors() throws -> [P256Vector] {
		let url = Bundle.module.resourceURL!.appendingPathComponent("p256-nist-vectors.txt")
		let contents = try String(contentsOf:url, encoding:.utf8)
		var message:[UInt8]? = nil
		var publicX:[UInt8]? = nil
		var publicY:[UInt8]? = nil
		var r:[UInt8]? = nil
		var s:[UInt8]? = nil
		var vectors:[P256Vector] = []
		for line in contents.split(separator:"\n") {
			if line.hasPrefix("Msg = ") {
				message = try RAW_hex.decode(String(line.dropFirst(6)))
			} else if line.hasPrefix("Qx = ") {
				publicX = try RAW_hex.decode(String(line.dropFirst(5)))
			} else if line.hasPrefix("Qy = ") {
				publicY = try RAW_hex.decode(String(line.dropFirst(5)))
			} else if line.hasPrefix("R = ") {
				r = try RAW_hex.decode(String(line.dropFirst(4)))
			} else if line.hasPrefix("S = ") {
				s = try RAW_hex.decode(String(line.dropFirst(4)))
			} else if line.hasPrefix("Result = ") {
				let valid = line.dropFirst(9).hasPrefix("P")
				if let message, let publicX, let publicY, let r, let s {
					vectors.append(P256Vector(message:message, publicX:publicX, publicY:publicY, r:r, s:s, valid:valid))
				}
				message = nil
				publicX = nil
				publicY = nil
				r = nil
				s = nil
			}
		}
		return vectors
	}

	@Suite("__crawdog_p256",
		.serialized
	)
	struct P256CTests {

		@Test("__crawdog_p256 :: public key decoding rejects malformed encodings")
		func testDecodeRejectsMalformedEncodings() throws {
			let validKey = try RAW_hex.decode(rawdog_tests.openSSLPublicKey)
			let validCompressedKey = try RAW_hex.decode(rawdog_tests.openSSLCompressedPublicKey)
			var coordinates = [UInt8](repeating:0, count:64)

			// both encodings of a valid key decode.
			#expect(validKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 1)
			#expect(validCompressedKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 1)

			// an uncompressed key with a compressed tag, and the inverse, are rejected.
			var wrongTag = validKey
			wrongTag[0] = 0x02
			#expect(wrongTag.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 0)
			var wrongCompressedTag = validCompressedKey
			wrongCompressedTag[0] = 0x04
			#expect(wrongCompressedTag.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 0)

			// truncated and extended encodings are rejected.
			#expect(validKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, 64) } == 0)
			#expect(validKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, 66) } == 0)
			#expect(validCompressedKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, 32) } == 0)

			// a well-formed but off-curve point is rejected.
			let zeroKey = [UInt8](repeating:0, count:65)
			#expect(zeroKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 0)
			let saturatedKey = [UInt8](repeating:0xFF, count:65)
			#expect(saturatedKey.withUnsafeBufferPointer { __crawdog_p256_decode_public_key(&coordinates, $0.baseAddress!, $0.count) } == 0)
		}

		@Test("__crawdog_p256 :: verification rejects malformed public key lengths")
		func testVerifyRejectsMalformedKeyLengths() throws {
			let vector = try #require(try rawdog_tests.loadVectors().first { $0.valid })
			let signature = vector.signatureBytes
			let publicKey = vector.publicKeyBytes
			for length in [0, 32, 63, 64, 66, 96] {
				let result = signature.withUnsafeBufferPointer { sig in
					return publicKey.withUnsafeBufferPointer { pk in
						return __crawdog_p256_verify_digest(vector.publicY, 32, sig.baseAddress!, pk.baseAddress!, length)
					}
				}
				#expect(result == __CRAWDOG_P256_INVALID_SIGNATURE, "length \(length) must be rejected")
			}
		}
	}

	@Suite("RAW_p256",
		.serialized
	)
	struct P256Tests {

		@Test("RAW_p256 :: nist cavp verification vectors")
		func testNISTVerificationVectors() throws {
			let vectors = try rawdog_tests.loadVectors()
			#expect(vectors.count == 15)
			var verified = 0
			var rejected = 0
			for (index, vector) in vectors.enumerated() {
				guard let publicKey = vector.publicKey else {
					// a public key that fails to decode can only belong to a negative case.
					#expect(vector.valid == false, "vector \(index) failed to decode")
					rejected += 1
					continue
				}
				let signature = vector.signature
				let result = vector.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:publicKey, message:message)
				}
				#expect(result == vector.valid, "vector \(index)")
				if result {
					verified += 1
				} else {
					rejected += 1
				}
			}
			#expect(verified == 3)
			#expect(rejected == 12)
		}

		@Test("RAW_p256 :: compressed point encodings round-trip and verify")
		func testCompressedPointEncoding() throws {
			let vectors = try rawdog_tests.loadVectors()
			for (index, vector) in vectors.enumerated() {
				guard let uncompressedKey = vector.publicKey else {
					continue
				}
				let compressedBytes = vector.compressedPublicKeyBytes
				#expect(compressedBytes.count == 33)
				#expect(compressedBytes[0] == ((vector.publicY[31] & 1) == 0 ? 0x02 : 0x03))
				#expect(uncompressedKey.compressed == compressedBytes, "vector \(index) compressed encoding")

				let compressedKey = try #require(compressedBytes.withUnsafeBufferPointer { PublicKey(compressed:$0) }, "vector \(index) compressed decode")
				#expect(compressedKey == uncompressedKey, "vector \(index) point equality")
				#expect(compressedKey.uncompressed == vector.publicKeyBytes, "vector \(index) uncompressed encoding")

				let signature = vector.signature
				let result = vector.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:compressedKey, message:message)
				}
				#expect(result == vector.valid, "vector \(index)")
			}
		}

		@Test("RAW_p256 :: openssl cross-check")
		func testOpenSSLCrossCheck() throws {
			let publicKey = try #require(try RAW_hex.decode(rawdog_tests.openSSLPublicKey).withUnsafeBufferPointer { PublicKey(uncompressed:$0) })
			let compressedPublicKey = try #require(try RAW_hex.decode(rawdog_tests.openSSLCompressedPublicKey).withUnsafeBufferPointer { PublicKey(compressed:$0) })
			#expect(publicKey == compressedPublicKey)

			for crossCheck in rawdog_tests.openSSLSignatures {
				let signatureBytes = try RAW_hex.decode(crossCheck.r + crossCheck.s)
				let signature = try #require(signatureBytes.withUnsafeBytes { Signature(RAW_decode:$0) })
				let verified = crossCheck.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:publicKey, message:message)
				}
				#expect(verified == true, "\(crossCheck.name)")

				let verifiedCompressed = crossCheck.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:compressedPublicKey, message:message)
				}
				#expect(verifiedCompressed == true, "\(crossCheck.name) via compressed key")

				// the same signature must not verify under a different key.
				let unassociated = try #require(try RAW_hex.decode(rawdog_tests.unassociatedPublicKey).withUnsafeBufferPointer { PublicKey(uncompressed:$0) })
				let verifiedUnassociated = crossCheck.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:unassociated, message:message)
				}
				#expect(verifiedUnassociated == false, "\(crossCheck.name) under an unassociated key")

				// a single flipped signature bit must invalidate the signature.
				var tampered = signatureBytes
				tampered[0] ^= 0x01
				let tamperedSignature = try #require(tampered.withUnsafeBytes { Signature(RAW_decode:$0) })
				let verifiedTampered = crossCheck.message.withUnsafeBufferPointer { message in
					return verify(signature:tamperedSignature, publicKey:publicKey, message:message)
				}
				#expect(verifiedTampered == false, "\(crossCheck.name) tampered")
			}

			// the empty message signature must not verify against a different message.
			let signatureBytes = try RAW_hex.decode(rawdog_tests.openSSLSignatures[0].r + rawdog_tests.openSSLSignatures[0].s)
			let signature = try #require(signatureBytes.withUnsafeBytes { Signature(RAW_decode:$0) })
			let wrongMessage:[UInt8] = [0x00]
			let verifiedWrongMessage = wrongMessage.withUnsafeBufferPointer { message in
				return verify(signature:signature, publicKey:publicKey, message:message)
			}
			#expect(verifiedWrongMessage == false)
		}

		@Test("RAW_p256 :: prehashed verification agrees with message verification")
		func testPrehashedVerification() throws {
			let publicKey = try #require(try RAW_hex.decode(rawdog_tests.openSSLPublicKey).withUnsafeBufferPointer { PublicKey(uncompressed:$0) })
			let emptySignatureBytes = try RAW_hex.decode(rawdog_tests.openSSLSignatures[0].r + rawdog_tests.openSSLSignatures[0].s)
			let emptySignature = try #require(emptySignatureBytes.withUnsafeBytes { Signature(RAW_decode:$0) })

			// the empty message digest is well known, so the digest overload is checked directly.
			let digestBytes = try RAW_hex.decode(rawdog_tests.emptyMessageDigest)
			let digest = try #require(digestBytes.withUnsafeBytes { RAW_sha256.Hash(RAW_decode:$0) })
			#expect(verify(signature:emptySignature, publicKey:publicKey, digest:digest) == true)

			// hashing with RAW_sha256 and verifying the digest agrees with the one-shot path.
			for crossCheck in rawdog_tests.openSSLSignatures {
				let signatureBytes = try RAW_hex.decode(crossCheck.r + crossCheck.s)
				let signature = try #require(signatureBytes.withUnsafeBytes { Signature(RAW_decode:$0) })

				var hasher = RAW_sha256.Hasher()
				try crossCheck.message.withUnsafeBufferPointer { message in
					try hasher.update(message)
				}
				let messageDigest = try hasher.finish()

				#expect(verify(signature:signature, publicKey:publicKey, digest:messageDigest) == true, "\(crossCheck.name)")

				let oneShot = crossCheck.message.withUnsafeBufferPointer { message in
					return verify(signature:signature, publicKey:publicKey, message:message)
				}
				#expect(oneShot == true, "\(crossCheck.name)")
			}
		}

		@Test("RAW_p256 :: malformed keys and signatures are rejected at construction")
		func testMalformedConstruction() throws {
			let validKey = try RAW_hex.decode(rawdog_tests.openSSLPublicKey)
			let validCompressedKey = try RAW_hex.decode(rawdog_tests.openSSLCompressedPublicKey)

			// a valid key decodes through the matching initializer only.
			#expect(validKey.withUnsafeBufferPointer { PublicKey(uncompressed:$0) } != nil)
			#expect(validKey.withUnsafeBufferPointer { PublicKey(compressed:$0) } == nil)
			#expect(validCompressedKey.withUnsafeBufferPointer { PublicKey(compressed:$0) } != nil)
			#expect(validCompressedKey.withUnsafeBufferPointer { PublicKey(uncompressed:$0) } == nil)

			// a truncated or extended encoding is rejected.
			#expect(validKey.dropLast().withUnsafeBufferPointer { PublicKey(uncompressed:$0) } == nil)
			#expect((validKey + [0x00]).withUnsafeBufferPointer { PublicKey(uncompressed:$0) } == nil)
			#expect(validCompressedKey.dropLast().withUnsafeBufferPointer { PublicKey(compressed:$0) } == nil)

			// a point that is not on the curve is rejected.
			let zeroKey = [UInt8](repeating:0, count:65)
			#expect(zeroKey.withUnsafeBufferPointer { PublicKey(uncompressed:$0) } == nil)
			var offCurveKey = validKey
			offCurveKey[64] ^= 0x01
			#expect(offCurveKey.withUnsafeBufferPointer { PublicKey(uncompressed:$0) } == nil)

			// a compressed x coordinate that is not a field element is rejected.
			let saturatedCompressed = [UInt8]([0x02]) + [UInt8](repeating:0xFF, count:32)
			#expect(saturatedCompressed.withUnsafeBufferPointer { PublicKey(compressed:$0) } == nil)

			// signatures are exactly 64 bytes.
			#expect([UInt8](repeating:0, count:63).withUnsafeBytes { Signature(RAW_decode:$0) } == nil)
			#expect([UInt8](repeating:0, count:64).withUnsafeBytes { Signature(RAW_decode:$0) } != nil)
			#expect([UInt8](repeating:0, count:65).withUnsafeBytes { Signature(RAW_decode:$0) } == nil)

			// an all-zero (r, s) pair must not verify.
			let publicKey = try #require(validKey.withUnsafeBufferPointer { PublicKey(uncompressed:$0) })
			let zeroSignature = try #require([UInt8](repeating:0, count:64).withUnsafeBytes { Signature(RAW_decode:$0) })
			let emptyMessage:[UInt8] = []
			let verified = emptyMessage.withUnsafeBufferPointer { message in
				return verify(signature:zeroSignature, publicKey:publicKey, message:message)
			}
			#expect(verified == false)
		}
	}
}
