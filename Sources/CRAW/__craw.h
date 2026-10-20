// LICENSE MIT
// copyright (c) tanner silva 2024. all rights reserved.

#ifndef __CRAW_H
#define __CRAW_H

#include <string.h>
#include <stdint.h>
#include <stdlib.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/types.h>
#include <unistd.h>
#include <errno.h>
#include <stdbool.h>
#include "time.h"
#ifndef __wasi__
#include <sys/mman.h>
#endif

/// @brief a function that returns the current system errno for the process.
/// @return the system errno
int __craw_get_system_errno(void);

/// @brief capture entropy from the system. maximum of 256 bytes.
/// @return 0 on success, errno on failure.
int __craw_get_entropy_bytes(uint8_t *_Nonnull buf, const size_t len);

// secure zeroing function
void __craw_secure_zero_bytes(uint8_t *_Nonnull ptr, size_t size);

// used to ensure that memory has been zeroed
uint64_t __craw_assert_secure_zero_bytes(const uint8_t *_Nonnull volatile ptr, size_t size);

#endif // __CRAW_H