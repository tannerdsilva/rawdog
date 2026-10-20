// LICENSE MIT
// copyright (c) tanner silva 2024. all rights reserved.
#if !os(WASI) // the blowfish shim is a signal/timer-driven benchmark harness
import Testing
@testable import __crawdog_crypt_blowfish_tests
import RAW_hex

extension rawdog_tests {
	@Suite("__crawdog_crypt_blowfish",
		.serialized
	)
	struct TestBlowfishHashing {
		@Test("__crawdog_crypt_blowfish :: core")
		func testMainFunction() {
			#expect(__crawdog_crypt_test_swiftshim() == 0)
		}
	}
}
#endif