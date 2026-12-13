// C helpers for Rexidian.
//
// - POSIX shared memory: shm_open takes variable arguments, so Swift can't
//   call it. Rex reads raw RGBA images from shared memory (kitty t=s) and
//   unlinks each object after reading it (spike S5).
// - A fast PNG encoder on zlib (level 1, filter none). Rex accepts only PNG
//   for file transmissions (t=f), and this is about 10x faster than
//   NSBitmapImageRep's default encoder for screenshots (spike S5).
#ifndef REXIDIAN_SHIM_H
#define REXIDIAN_SHIM_H

#include <stddef.h>
#include <stdint.h>

/// Create shared memory object `name` (for example "/rxd-123-4"; at most 31
/// bytes on macOS), copy `len` bytes of `data` into it, and close it.
/// Returns 0 on success, or an errno value.
int rx_shm_write(const char *name, const void *data, size_t len);

/// Remove shared memory object `name` if it still exists. Returns 0 or errno.
int rx_shm_unlink(const char *name);

/// Encode tightly packed 8-bit RGBA (stride w * 4) as a PNG using zlib level
/// `level`. On success returns the PNG length and sets *out to a malloc'd
/// buffer that the caller must free(). Returns 0 on failure.
size_t rx_png_encode(const uint8_t *rgba, int w, int h, int level, uint8_t **out);

#endif
