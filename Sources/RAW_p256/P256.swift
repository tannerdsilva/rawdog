import __crawdog_p256
import RAW
import RAW_sha256

/// a p-256 (secp256r1) public key.
///
/// the stored representation is the affine point, encoded as the concatenation
/// of its 256-bit big-endian `x` and `y` coordinates. that payload is exactly
/// what the uncompressed point encoding carries after its `0x04` prefix, so a
/// key that round-trips through an encoding is byte-identical to the one this
/// type holds.
///
/// ## Topics
///
/// ### encodings
///
/// - ``init(uncompressed:)``
/// - ``init(compressed:)``
/// - ``uncompressed``
/// - ``compressed``
@RAW_staticbuff(bytes:64)
public struct PublicKey:Sendable, Hashable, Comparable, Equatable {

	/// initialize a public key from an uncompressed point encoding.
	/// - parameters:
	///		- encoding: 65 bytes beginning with the `0x04` uncompressed tag.
	/// - returns: `nil` when the encoding is malformed or the point is not on the curve.
	public init?(uncompressed encoding:UnsafeBufferPointer<UInt8>) {
		guard encoding.count == 65, encoding[0] == 0x04, let base = encoding.baseAddress else {
			return nil
		}
		guard let key = Self.decode(base, count:65) else {
			return nil
		}
		self = key
	}

	/// initialize a public key from a compressed point encoding.
	/// - parameters:
	///		- encoding: 33 bytes beginning with the `0x02` or `0x03` compressed tag.
	/// - returns: `nil` when the encoding is malformed or the point is not on the curve.
	public init?(compressed encoding:UnsafeBufferPointer<UInt8>) {
		guard encoding.count == 33, encoding[0] == 0x02 || encoding[0] == 0x03, let base = encoding.baseAddress else {
			return nil
		}
		guard let key = Self.decode(base, count:33) else {
			return nil
		}
		self = key
	}

	/// the uncompressed point encoding of this key, 65 bytes beginning with `0x04`.
	public var uncompressed:[UInt8] {
		return RAW_access_immutable { coordinates in
			var encoded = [UInt8](repeating:0, count:65)
			encoded[0] = 0x04
			for i in 0..<coordinates.count {
				encoded[i + 1] = coordinates[i]
			}
			return encoded
		}
	}

	/// the compressed point encoding of this key, 33 bytes beginning with `0x02` or `0x03`.
	public var compressed:[UInt8] {
		return RAW_access_immutable { coordinates in
			var encoded = [UInt8](repeating:0, count:33)
			// the tag carries the parity of y, the final coordinate byte.
			encoded[0] = (coordinates[63] & 1) == 0 ? 0x02 : 0x03
			for i in 0..<32 {
				encoded[i + 1] = coordinates[i]
			}
			return encoded
		}
	}

	/// validate and decompress an encoded point into the stored coordinate pair.
	private static func decode(_ encoded:UnsafePointer<UInt8>, count:Int) -> PublicKey? {
		var coordinates = [UInt8](repeating:0, count:64)
		guard __crawdog_p256_decode_public_key(&coordinates, encoded, count) == 1 else {
			return nil
		}
		return coordinates.withUnsafeBufferPointer { buffer in
			return PublicKey(RAW_decode:UnsafeRawBufferPointer(buffer))
		}
	}
}

/// a p-256 ecdsa signature.
///
/// the stored representation is the raw `(r, s)` pair, each a 256-bit
/// big-endian integer, concatenated as `r || s`.
@RAW_staticbuff(bytes:64)
public struct Signature:Sendable, Hashable, Comparable, Equatable {}

/// verify an ecdsa signature over a message.
/// - parameters:
///		- signature: the signature to verify.
///		- publicKey: the key the signature is expected to belong to.
///		- message: the signed message content.
/// - returns: `true` when the signature is valid for the message and key.
public func verify(signature:Signature, publicKey:PublicKey, message:UnsafeBufferPointer<UInt8>) -> Bool {
	return withEncodedKey(publicKey, signature) { key, keyLength, rawSignature in
		return __crawdog_p256_verify(message.baseAddress, message.count, rawSignature, key, keyLength) == __CRAWDOG_P256_SUCCESS
	}
}

/// verify an ecdsa signature over a precomputed message digest.
/// - parameters:
///		- signature: the signature to verify.
///		- publicKey: the key the signature is expected to belong to.
///		- digest: the hash of the signed message, truncated to the curve order bit length.
/// - returns: `true` when the signature is valid for the digest and key.
public func verify(signature:Signature, publicKey:PublicKey, digest:UnsafeBufferPointer<UInt8>) -> Bool {
	return withEncodedKey(publicKey, signature) { key, keyLength, rawSignature in
		return __crawdog_p256_verify_digest(digest.baseAddress, digest.count, rawSignature, key, keyLength) == __CRAWDOG_P256_SUCCESS
	}
}

/// verify an ecdsa signature over a sha-256 message digest.
/// - parameters:
///		- signature: the signature to verify.
///		- publicKey: the key the signature is expected to belong to.
///		- digest: the sha-256 hash of the signed message.
/// - returns: `true` when the signature is valid for the digest and key.
public func verify(signature:Signature, publicKey:PublicKey, digest:RAW_sha256.Hash) -> Bool {
	return digest.RAW_access_immutable(UnsafeRawBufferPointer.self) { buffer in
		return buffer.withMemoryRebound(to:UInt8.self) { digestBytes in
			return verify(signature:signature, publicKey:publicKey, digest:digestBytes)
		}
	}
}

/// present the key in its uncompressed point encoding and the signature as raw
/// bytes, for the duration of the given body.
private func withEncodedKey<R>(_ publicKey:PublicKey, _ signature:Signature, _ body:(UnsafePointer<UInt8>, Int, UnsafePointer<UInt8>) -> R) -> R {
	return publicKey.RAW_access_immutable(UnsafeRawBufferPointer.self) { coordinates in
		return signature.RAW_access_immutable(UnsafeRawBufferPointer.self) { rawSignature in
			return withUnsafeTemporaryAllocation(of:UInt8.self, capacity:65) { encoded in
				encoded[0] = 0x04
				encoded.baseAddress!.advanced(by:1).update(from:coordinates.baseAddress!.assumingMemoryBound(to:UInt8.self), count:64)
				return body(UnsafePointer(encoded.baseAddress!), encoded.count, rawSignature.baseAddress!.assumingMemoryBound(to:UInt8.self))
			}
		}
	}
}
