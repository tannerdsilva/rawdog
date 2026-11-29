// LICENSE MIT
// copyright (c) tanner silva 2024. all rights reserved.
// copyright (c) 2016, 2017 thomas pornin <pornin@bolet.org>
#ifndef __CRAWDOG_P256_H
#define __CRAWDOG_P256_H

#include <stddef.h>
#include <stdint.h>

#define __CRAWDOG_P256_PUBLIC_KEY_UNCOMPRESSED_SIZE     65
#define __CRAWDOG_P256_PUBLIC_KEY_COMPRESSED_SIZE       33
#define __CRAWDOG_P256_PUBLIC_KEY_COORDINATE_SIZE       32
#define __CRAWDOG_P256_SIGNATURE_SIZE                   64
#define __CRAWDOG_P256_DIGEST_SIZE                      32

typedef enum {
	__CRAWDOG_P256_SUCCESS = 1,
	__CRAWDOG_P256_INVALID_SIGNATURE = 2
} __crawdog_p256_ret_t;

#ifdef __cplusplus
extern "C" {
#endif

// decode a public key into its affine x and y coordinates. accepts the
// uncompressed encoding (65 bytes, leading 0x04) and the compressed encodings
// (33 bytes, leading 0x02 or 0x03). returns 1 when the key is a valid point on
// the curve, 0 otherwise. on success, out receives x||y (64 bytes).
int __crawdog_p256_decode_public_key(
	uint8_t *out,                       // [64-bytes] OUT: affine x || y
	const uint8_t *pk,                  // [pk_len bytes] IN: encoded public key
	size_t pk_len);                     // IN: length of the encoded public key

// verify an ecdsa signature over a precomputed digest. the digest is truncated
// to the curve order bit length, as ecdsa requires.
__crawdog_p256_ret_t __crawdog_p256_verify_digest(
	const uint8_t *digest,              // [digest_len bytes] IN: message hash
	size_t digest_len,                  // IN: length of the message hash
	const uint8_t *sig,                 // [64-bytes] IN: raw (r,s) signature
	const uint8_t *pk,                  // [pk_len bytes] IN: encoded public key
	size_t pk_len);                     // IN: length of the encoded public key

// verify an ecdsa signature over a message. the message is hashed with sha-256.
__crawdog_p256_ret_t __crawdog_p256_verify(
	const uint8_t *msg,                 // [msg_len bytes] IN: message content
	size_t msg_len,                     // IN: length of the message
	const uint8_t *sig,                 // [64-bytes] IN: raw (r,s) signature
	const uint8_t *pk,                  // [pk_len bytes] IN: encoded public key
	size_t pk_len);                     // IN: length of the encoded public key

#ifdef __cplusplus
}
#endif

#endif // __CRAWDOG_P256_H
