// LICENSE MIT
// copyright (c) tanner silva 2026. all rights reserved.
import Testing
import Foundation
import RAW
@testable import RAW_mldsa87
@testable import __crawdog_mldsa87

/// NIST ACVP FIPS 204 validation vectors for ML-DSA-87 (pure/external interface).
/// sourced from usnistgov/ACVP-Server gen-val ML-DSA-keyGen/sigGen/sigVer-FIPS204.
struct MLDSA87KAT: Codable {
	struct KeyGenVector: Codable { let tcId:Int, seed:String, pk:String, sk:String }
	struct SigGenVector: Codable { let tcId:Int, sk:String, message:String, context:String, signature:String, rnd:String? }
	struct SigVerVector: Codable { let tcId:Int, pk:String, message:String, context:String, signature:String, testPassed:Bool }
	let keyGen:[KeyGenVector]?
	let sigGenDeterministic:[SigGenVector]?
	let sigGenHedged:[SigGenVector]?
	let sigVer:[SigVerVector]?
}

extension rawdog_tests {
	@Suite("MLDSA87Tests")
	struct TestMLDSA87 {

		static let kat:MLDSA87KAT = {
			let url = Bundle.module.url(forResource:"mldsa87-kat", withExtension:"json")!
			return try! JSONDecoder().decode(MLDSA87KAT.self, from:Data(contentsOf:url))
		}()

		static func bytes(_ hex:String) -> [UInt8] {
			var out = [UInt8](); var i = hex.startIndex
			while i < hex.endIndex { let next = hex.index(i, offsetBy:2); out.append(UInt8(hex[i..<next], radix:16)!); i = next }
			return out
		}
		static func hex(_ bytes:[UInt8]) -> String { bytes.map { String(format:"%02x", $0) }.joined() }

		static func privateKey(_ skBytes:[UInt8]) throws -> MemoryGuarded<PrivateKey> {
			return skBytes.withUnsafeBufferPointer { skPtr in
				return MemoryGuarded<PrivateKey>(RAW_decode:skPtr.baseAddress!, count:4896)!
			}
		}
		static func publicKey(_ pkBytes:[UInt8]) -> PublicKey {
			return pkBytes.withUnsafeBufferPointer { PublicKey(RAW_decode:UnsafeRawPointer($0.baseAddress!))! }
		}
		static func signature(_ sigBytes:[UInt8]) -> Signature {
			return sigBytes.withUnsafeBufferPointer { Signature(RAW_decode:UnsafeRawPointer($0.baseAddress!))! }
		}
		static func bytes(of signature:Signature) -> [UInt8] {
			var out = [UInt8](); signature.RAW_access { out.append(contentsOf:$0) }; return out
		}

		@Test func testExpectedLengths() {
			#expect(__CRAWDOG_MLDSA87_CRYPTO_PUBLICKEYBYTES == 2592)
			#expect(__CRAWDOG_MLDSA87_CRYPTO_SECRETKEYBYTES == 4896)
			#expect(__CRAWDOG_MLDSA87_CRYPTO_BYTES == 4627)
			#expect(MemoryLayout<PublicKey>.size == 2592)
			#expect(MemoryLayout<PrivateKey>.size == 4896)
			#expect(MemoryLayout<Signature>.size == 4627)
		}

		/// keyGen KAT: the Swift wrapper over the vendored C must reproduce NIST pk and sk exactly. FROZEN.
		@Test func testKeyGenKAT() throws {
			for vector in Self.kat.keyGen! {
				let seed = Self.bytes(vector.seed)
				let (publicKey, privateKey) = try Self.generateMLDSA87KeyPairWithSeed(seed)
				#expect(Self.hex(Self.publicKeyBytes(publicKey)) == vector.pk.lowercased(), "pk mismatch tcId \(vector.tcId)")
				var skBytes = [UInt8]()
				privateKey.RAW_access { skBytes.append(contentsOf:$0) }
				#expect(Self.hex(skBytes) == vector.sk.lowercased(), "sk mismatch tcId \(vector.tcId)")
			}
		}

		/// deterministic signing KAT: must reproduce NIST signatures exactly. FROZEN.
		@Test func testSignDeterministicKAT() throws {
			for vector in Self.kat.sigGenDeterministic! {
				let sk = try Self.privateKey(Self.bytes(vector.sk))
				let sig = try mlDsa87SignDeterministic(message:Self.bytes(vector.message), context:Self.bytes(vector.context), privateKey:sk)
				#expect(Self.hex(Self.bytes(of:sig)) == vector.signature.lowercased(), "det signature mismatch tcId \(vector.tcId)")
			}
		}

		/// hedged signing KAT: with the NIST-supplied randomness, must reproduce NIST signatures exactly. FROZEN.
		@Test func testSignHedgedKAT() throws {
			for vector in Self.kat.sigGenHedged! {
				let sk = try Self.privateKey(Self.bytes(vector.sk))
				let sig = try Self.mlDsa87SignHedged(message:Self.bytes(vector.message), context:Self.bytes(vector.context), hedgedRandomness:Self.bytes(vector.rnd!), privateKey:sk)
				#expect(Self.hex(Self.bytes(of:sig)) == vector.signature.lowercased(), "hedged signature mismatch tcId \(vector.tcId)")
			}
		}

		/// sigVer KAT: NIST-valid signatures verify; NIST-invalid signatures must be rejected. FROZEN.
		@Test func testVerifyKAT() {
			for vector in Self.kat.sigVer! {
				let result = mlDsa87Verify(signature:Self.signature(Self.bytes(vector.signature)), message:Self.bytes(vector.message), context:Self.bytes(vector.context), publicKey:Self.publicKey(Self.bytes(vector.pk)))
				#expect(result == vector.testPassed, "sigVer mismatch tcId \(vector.tcId)")
			}
		}

		@Test func testRoundTripDeterministic() throws {
			let (publicKey, privateKey) = try generateMLDSA87KeyPair()
			let message = Array("ml-dsa-87 deterministic round trip".utf8)
			let sig = try mlDsa87SignDeterministic(message:message, privateKey:privateKey)
			#expect(mlDsa87Verify(signature:sig, message:message, publicKey:publicKey))
			// determinism: same message, same signature
			let sig2 = try mlDsa87SignDeterministic(message:message, privateKey:privateKey)
			#expect(sig == sig2)
		}

		@Test func testRoundTripHedged() throws {
			let (publicKey, privateKey) = try generateMLDSA87KeyPair()
			let message = Array("ml-dsa-87 hedged round trip".utf8)
			let sig = try mlDsa87Sign(message:message, privateKey:privateKey)
			#expect(mlDsa87Verify(signature:sig, message:message, publicKey:publicKey))
			// fresh randomness: two hedged signatures differ (overwhelming probability)
			let sig2 = try mlDsa87Sign(message:message, privateKey:privateKey)
			#expect(sig != sig2)
			// but both verify
			#expect(mlDsa87Verify(signature:sig2, message:message, publicKey:publicKey))
		}

		@Test func testTamperedSignatureRejected() throws {
			let (publicKey, privateKey) = try generateMLDSA87KeyPair()
			let message = Array("tamper test".utf8)
			let sig = try mlDsa87SignDeterministic(message:message, privateKey:privateKey)
			var sigBytes = Self.bytes(of:sig)
			sigBytes[0] ^= 0x01
			#expect(!mlDsa87Verify(signature:Self.signature(sigBytes), message:message, publicKey:publicKey))
			// wrong message rejected
			#expect(!mlDsa87Verify(signature:sig, message:Array("tamper tesu".utf8), publicKey:publicKey))
			// wrong key rejected
			let (otherKey, _) = try generateMLDSA87KeyPair()
			#expect(!mlDsa87Verify(signature:sig, message:message, publicKey:otherKey))
		}

		@Test func testContextSupport() throws {
			let (publicKey, privateKey) = try generateMLDSA87KeyPair()
			let message = Array("context test".utf8)
			let ctx = Array("test-context".utf8)
			let sig = try mlDsa87SignDeterministic(message:message, context:ctx, privateKey:privateKey)
			#expect(mlDsa87Verify(signature:sig, message:message, context:ctx, publicKey:publicKey))
			// wrong context rejected
			#expect(!mlDsa87Verify(signature:sig, message:message, context:Array("other-context".utf8), publicKey:publicKey))
			// context over 255 bytes must throw
			#expect(throws:MLDSA87ContextTooLongError.self) {
				_ = try mlDsa87SignDeterministic(message:message, context:[UInt8](repeating:0x41, count:256), privateKey:privateKey)
			}
		}

		@Test func testEmptyMessage() throws {
			let (publicKey, privateKey) = try generateMLDSA87KeyPair()
			let sig = try mlDsa87SignDeterministic(message:[], privateKey:privateKey)
			#expect(mlDsa87Verify(signature:sig, message:[], publicKey:publicKey))
			#expect(!mlDsa87Verify(signature:sig, message:[0x00], publicKey:publicKey))
		}

		// MARK: helpers that use the derand C path for deterministic KAT reproduction

		static func publicKeyBytes(_ publicKey:PublicKey) -> [UInt8] {
			var out = [UInt8](); publicKey.RAW_access { out.append(contentsOf:$0) }; return out
		}

		/// keypair generation from an explicit seed (KAT reproduction path).
		static func generateMLDSA87KeyPairWithSeed(_ seed:[UInt8]) throws -> (publicKey: PublicKey, privateKey: MemoryGuarded<PrivateKey>) {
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
		/// hedged signing with caller-supplied randomness (KAT reproduction path).
		static func mlDsa87SignHedged(message:[UInt8], context:[UInt8], hedgedRandomness:[UInt8], privateKey:MemoryGuarded<PrivateKey>) throws -> Signature {
			return try context.withUnsafeBufferPointer { ctxPtr in
				return try message.withUnsafeBufferPointer { msgPtr -> Signature in
					var sigBuff = Signature(RAW_staticbuff: Signature.RAW_staticbuff_zeroed())
					var siglen = size_t(0)
					let rc: Int32 = try privateKey.RAW_access { skPtr in
						return sigBuff.RAW_access_mutating { sigPtr in
							return hedgedRandomness.withUnsafeBufferPointer { rndPtr in
								return __crawdog_mldsa87_crypto_sign_signature_ctx_rnd(sigPtr.baseAddress!, &siglen, msgPtr.baseAddress, msgPtr.count, ctxPtr.baseAddress, context.count, skPtr.baseAddress!, rndPtr.baseAddress!)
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
	}
}
