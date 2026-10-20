// wasm runtime probe for the RAW target.
//
// this file is intentionally NOT declared in Package.swift, so SwiftPM ignores it and
// normal builds are unaffected. it exists as reproducible evidence that RAW works when
// linked and executed as a real wasm module, not merely compiled.
//
// to run it, add both lines to Package.swift, then:
//   swift build  -c release --swift-sdk swift-6.4.0-RELEASE_wasm --product __wasm_probe
//   swift run    -c release --swift-sdk swift-6.4.0-RELEASE_wasm __wasm_probe
//
//   products: [ .executable(name:"__wasm_probe", targets:["__wasm_probe"]), ... ]
//   targets:  [ .executableTarget(name:"__wasm_probe", dependencies:["RAW"], path:"Tests/__wasm_probe"), ... ]
//
// expected output: "RAW WASM PROBE OK"
// use -c release: debug full-stdlib wasm exceeds wasmkit's constant-slot limit.
import RAW

@RAW_staticbuff(bytes:16)
internal struct ProbeID:RAW_staticbuff, RAW_decodable {}

@main
struct ProbeMain {
	static func main() throws {
		// system entropy must produce 32 non-zero-ish bytes on this platform
		let rnd = try generateSecureRandomBytes(count:32)
		precondition(rnd.count == 32, "entropy length mismatch")
		var nonzero = false
		for b in rnd {
			if b != 0 {
				nonzero = true
			}
		}
		precondition(nonzero, "entropy returned all zero bytes")

		// secure zeroing must leave every byte at zero
		var wipe = rnd
		wipe.withUnsafeMutableBytes { buff in
			try? secureZeroBytes(buff)
		}
		for b in wipe {
			precondition(b == 0, "secure zeroing left a non-zero byte")
		}

		// fixed-layout storage: decode 16 bytes, then read them back through the accessor
		let raw = [UInt8](repeating:0x41, count:16)
		let id = raw.withUnsafeBytes { buff in
			return ProbeID(RAW_decode:buff)!
		}
		let size = id.RAW_access_immutable(UnsafeRawBufferPointer.self) { buff in
			return buff.count
		}
		precondition(size == 16, "staticbuff accessor size mismatch")

		// page-aligned guarded allocation must allocate, zero, access, and release
		let guarded = try MemoryGuarded<ProbeID>.blank()
		let gsize = guarded.RAW_access_immutable(UnsafeRawBufferPointer.self) { buff in
			return buff.count
		}
		precondition(gsize == 16, "guarded accessor size mismatch")

		// memcpy wrapper must forward the source bytes
		var dest = [UInt8](repeating:0, count:4)
		let src:[UInt8] = [1, 2, 3, 4]
		dest.withUnsafeMutableBytes { d in
			src.withUnsafeBytes { s in
				_ = RAW_memcpy(d.baseAddress!, s.baseAddress!, 4)
			}
		}
		precondition(dest[0] == 1 && dest[3] == 4, "memcpy did not forward bytes")

		#if !hasFeature(Embedded)
		// codable conformance must survive the move to an extension in full-stdlib builds
		requireCodable(RAW_byte.self)
		#endif

		print("RAW WASM PROBE OK")
	}

	#if !hasFeature(Embedded)
	static func requireCodable<T:Codable>(_ t:T.Type) {}
	#endif
}