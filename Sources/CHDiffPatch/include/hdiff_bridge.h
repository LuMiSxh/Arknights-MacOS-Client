// SPDX-License-Identifier: MPL-2.0

#ifndef HDIFF_BRIDGE_H
#define HDIFF_BRIDGE_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef enum {
	HDIFF_OK = 0,
	HDIFF_ERR_OPEN_OLD = 1,
	HDIFF_ERR_OPEN_DIFF = 2,
	HDIFF_ERR_OPEN_OUT = 3,
	HDIFF_ERR_INVALID_DIFF = 4,
	HDIFF_ERR_UNSUPPORTED_COMPRESS = 5,
	HDIFF_ERR_SIZE_MISMATCH = 6,
	HDIFF_ERR_ALLOC = 7,
	HDIFF_ERR_PATCH_FAILED = 8,
	HDIFF_ERR_TOO_LARGE = 9,
} hdiff_status_t;

/// Applies an HDiffPatch binary diff file (standard compressed or single-stream)
/// from `old_path` and `diff_path` to `out_path`. Fails with `HDIFF_ERR_TOO_LARGE` before
/// creating `out_path` when the diff declares a result larger than `max_new_size`.
hdiff_status_t hdiff_apply_file(
	const char *old_path,
	const char *diff_path,
	const char *out_path,
	uint64_t max_new_size
);

#ifdef __cplusplus
}
#endif

#endif
