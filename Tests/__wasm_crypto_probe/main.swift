// differential crypto probe: this exact source is compiled natively and for wasm, and the
// two outputs are diffed. any divergence is a wasm-specific defect. the ANCHOR lines are
// published test vectors, so a matching diff cannot be two wrong implementations agreeing.
import RAW
import RAW_sha256
import RAW_sha512
import RAW_sha1
import RAW_md5
import RAW_hmac
import RAW_blake2
import RAW_hex
import RAW_base64
import RAW_chachapoly
import RAW_argon2
import RAW_bcrypt_blowfish

@RAW_staticbuff(bytes:32)
internal struct Out32:RAW_staticbuff, RAW_decodable {}

func hexString(_ bytes:[UInt8]) -> String {
	let digits:[Character] = ["0","1","2","3","4","5","6","7","8","9","a","b","c","d","e","f"]
	var out = ""
	out.reserveCapacity(bytes.count * 2)
	for b in bytes {
		out.append(digits[Int(b >> 4)])
		out.append(digits[Int(b & 0x0f)])
	}
	return out
}

func rawBytes<T>(_ value:T) -> [UInt8] {
	return withUnsafeBytes(of:value) { Array($0) }
}

// fixed inputs
let empty:[UInt8] = []
let abc:[UInt8] = [0x61, 0x62, 0x63]
var pattern = [UInt8](repeating:0, count:1000)
for i in 0..<1000 {
	pattern[i] = UInt8(truncatingIfNeeded:i &* 31 &+ 7)
}
let inputs:[(String,[UInt8])] = [("empty", empty), ("abc", abc), ("pattern1000", pattern)]

// digest families
for (label, data) in inputs {
	var sha256 = try RAW_sha256.Hasher()
	try data.withUnsafeBufferPointer { try sha256.update(UnsafeRawBufferPointer($0)) }
	print("sha256 \(label) \(hexString(rawBytes(try sha256.finish())))")

	var sha512 = try RAW_sha512.Hasher()
	try data.withUnsafeBufferPointer { try sha512.update(UnsafeRawBufferPointer($0)) }
	print("sha512 \(label) \(hexString(rawBytes(try sha512.finish())))")

	var sha1 = try RAW_sha1.Hasher()
	try data.withUnsafeBufferPointer { try sha1.update(UnsafeRawBufferPointer($0)) }
	print("sha1 \(label) \(hexString(rawBytes(try sha1.finish())))")

	var md5 = try RAW_md5.Hasher()
	try data.withUnsafeBufferPointer { try md5.update(UnsafeRawBufferPointer($0)) }
	print("md5 \(label) \(hexString(rawBytes(try md5.finish())))")

	var blake = try RAW_blake2.Hasher<RAW_blake2.B, [UInt8]>(outputLength:32)
	try data.withUnsafeBufferPointer { try blake.update(UnsafeRawBufferPointer($0)) }
	print("blake2b32 \(label) \(hexString(try blake.finish()))")
}

// anchors: published vectors
print("ANCHOR sha256-abc ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
print("ANCHOR sha1-abc a9993e364706816aba3e25717850c26c9cd0d89d")
print("ANCHOR md5-abc 900150983cd24fb0d6963f7d28e17f72")
print("ANCHOR sha512-abc ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f")

// hmac-sha256, RFC 4231 test case 2 (key "Jefe", data "what do ya want for nothing?")
let hmacKey:[UInt8] = [0x4a, 0x65, 0x66, 0x65]
let hmacMsg = Array("what do ya want for nothing?".utf8)
let hmacTag = try RAW_sha256.Hasher.hmac(key:hmacKey, message:hmacMsg)
print("hmac-sha256-rfc4231-2 \(hexString(rawBytes(hmacTag)))")
print("ANCHOR hmac-sha256-rfc4231-2 5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843")

// argon2id: deterministic parameters, 32-byte output
let argonPw:[UInt8] = Array("password".utf8)
let argonSalt:[UInt8] = Array("somesalt".utf8)
let argonOut = try RAW_argon2.ID.hash(password:argonPw, salt:argonSalt, timeCost:2, memoryCost:64, parallelism:1, as:Out32.self)
print("argon2id \(hexString(rawBytes(argonOut)))")

// cha20-poly1305: deterministic key/nonce/aad, encrypt then decrypt round-trip
let keyBytes = [UInt8](repeating:0x42, count:32)
let nonceBytes = [UInt8](repeating:0x07, count:12)
let aad:[UInt8] = [0xaa, 0xbb, 0xcc]
let message = Array("rawdog wasm poly1305 check".utf8)
let key = keyBytes.withUnsafeBytes { RAW_chachapoly.Key32(RAW_decode:$0)! }
let nonce = nonceBytes.withUnsafeBytes { RAW_chachapoly.Nonce(RAW_decode:$0)! }
var encryptCtx = RAW_chachapoly.Context(key:key)
var cipher = [UInt8](repeating:0, count:message.count)
let tag = try message.withUnsafeBufferPointer { m in
	return try aad.withUnsafeBufferPointer { a in
		return try cipher.withUnsafeMutableBufferPointer { c in
			return try encryptCtx.encrypt(nonce:nonce, associatedData:a, inputData:m, output:c.baseAddress!)
		}
	}
}
print("chachapoly-cipher \(hexString(cipher))")
print("chachapoly-tag \(hexString(rawBytes(tag)))")

var decryptCtx = RAW_chachapoly.Context(key:key)
var plain = [UInt8](repeating:0, count:cipher.count)
let decrypted = tag
try cipher.withUnsafeBufferPointer { c in
	try aad.withUnsafeBufferPointer { a in
		try plain.withUnsafeMutableBufferPointer { p in
			try decryptCtx.decrypt(tag:decrypted, nonce:nonce, associatedData:a, inputData:c, output:p.baseAddress!)
		}
	}
}
precondition(plain == message, "chachapoly round-trip mismatch")
print("chachapoly-roundtrip ok")

// bcrypt: fixed setting, deterministic output
var saltBuf = [UInt8](repeating:0, count:256)
let setting = Array("$2b$05$CCCCCCCCCCCCCCCCCCCCC.".utf8)
for (i, b) in setting.enumerated() {
	saltBuf[i] = b
}
let salt = saltBuf.withUnsafeBytes { RAW_bcrypt_blowfish.Salt(RAW_decode:$0)! }
let blowfishHash = try RAW_bcrypt_blowfish.hash(phrase:"U*U", salt:salt)
print("bcrypt \(hexString(blowfishHash))")

// hex / base64: decode published constants, then round-trip through encode
let hexDecoded = try RAW_hex.decode("deadbeef")
print("hex-decode \(hexString(hexDecoded))")
let hexEncoded = RAW_hex.encode(hexDecoded)
let hexRoundTrip = try RAW_hex.decode(hexEncoded)
print("hex-roundtrip \(hexString(hexRoundTrip))")

let b64Decoded = try RAW_base64.decode("aGVsbG8=")
print("base64-decode \(hexString(b64Decoded))")
let b64Encoded = RAW_base64.encode(b64Decoded)
let b64RoundTrip = RAW_base64.decode(b64Encoded)
print("base64-roundtrip \(hexString(b64RoundTrip))")

print("CRYPTO PROBE OK")