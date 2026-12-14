// SPDX-License-Identifier: MPL-2.0

#include "hdiff_bridge.h"

#include <stdlib.h>
#include <string.h>

#define _IS_USED_MULTITHREAD 0
#define _CompressPlugin_zlib 1

#include "vendor/file_for_patch.h"
#include "vendor/libHDiffPatch/HPatch/patch.h"
#include "vendor/decompress_plugin_demo.h"

/// Picks the decompressor for `compress_type`. Returns false for an unsupported type; an empty
/// type is valid and leaves `*plugin` NULL (uncompressed diff).
static hpatch_BOOL select_decompress_plugin(const char *compress_type, hpatch_TDecompress **plugin) {
	*plugin = NULL;
	if (!compress_type || compress_type[0] == '\0') {
		return hpatch_TRUE;
	}
	if (zlibDecompressPlugin.is_can_open(compress_type)) {
		*plugin = &zlibDecompressPlugin;
		return hpatch_TRUE;
	}
	if (zlibDecompressPlugin_deflate.is_can_open(compress_type)) {
		*plugin = &zlibDecompressPlugin_deflate;
		return hpatch_TRUE;
	}
	return hpatch_FALSE;
}

hdiff_status_t hdiff_apply_file(
	const char *old_path,
	const char *diff_path,
	const char *out_path,
	uint64_t max_new_size
) {
	if (!old_path || !diff_path || !out_path) {
		return HDIFF_ERR_INVALID_DIFF;
	}

	hpatch_TFileStreamInput old_data;
	hpatch_TFileStreamInput diff_data;
	hpatch_TFileStreamOutput new_data;
	hpatch_TFileStreamInput_init(&old_data);
	hpatch_TFileStreamInput_init(&diff_data);
	hpatch_TFileStreamOutput_init(&new_data);

	hdiff_status_t status = HDIFF_OK;
	unsigned char *cache = NULL;
	const size_t cache_size = 4 * 1024 * 1024;

	if (!hpatch_TFileStreamInput_open(&old_data, old_path)) {
		status = HDIFF_ERR_OPEN_OLD;
		goto cleanup;
	}
	if (!hpatch_TFileStreamInput_open(&diff_data, diff_path)) {
		status = HDIFF_ERR_OPEN_DIFF;
		goto cleanup;
	}

	hpatch_compressedDiffInfo diff_info;
	hpatch_singleCompressedDiffInfo single_info;
	hpatch_BOOL is_standard = getCompressedDiffInfo(&diff_info, &diff_data.base);
	hpatch_BOOL is_single = hpatch_FALSE;
	if (!is_standard) {
		is_single = getSingleCompressedDiffInfo(&single_info, &diff_data.base, 0);
	}
	if (!is_standard && !is_single) {
		status = HDIFF_ERR_INVALID_DIFF;
		goto cleanup;
	}

	hpatch_StreamPos_t expected_old_size = is_standard ? diff_info.oldDataSize : single_info.oldDataSize;
	hpatch_StreamPos_t new_size = is_standard ? diff_info.newDataSize : single_info.newDataSize;
	const char *compress_type = is_standard ? diff_info.compressType : single_info.compressType;

	if (old_data.base.streamSize != expected_old_size) {
		status = HDIFF_ERR_SIZE_MISMATCH;
		goto cleanup;
	}

	// The output is preallocated to `new_size`, so a hostile diff must not choose it freely.
	if (new_size > max_new_size) {
		status = HDIFF_ERR_TOO_LARGE;
		goto cleanup;
	}

	hpatch_TDecompress *plugin = NULL;
	if (!select_decompress_plugin(compress_type, &plugin)) {
		status = HDIFF_ERR_UNSUPPORTED_COMPRESS;
		goto cleanup;
	}

	if (!hpatch_TFileStreamOutput_open(&new_data, out_path, new_size)) {
		status = HDIFF_ERR_OPEN_OUT;
		goto cleanup;
	}

	cache = (unsigned char *)malloc(cache_size);
	if (!cache) {
		status = HDIFF_ERR_ALLOC;
		goto cleanup;
	}

	hpatch_BOOL ok = hpatch_FALSE;
	if (is_standard) {
		ok = patch_decompress_with_cache(
			&new_data.base,
			&old_data.base,
			&diff_data.base,
			plugin,
			cache,
			cache + cache_size
		);
	} else {
		ok = patch_single_compressed_diff(
			&new_data.base,
			&old_data.base,
			&diff_data.base,
			single_info.diffDataPos,
			single_info.uncompressedSize,
			single_info.compressedSize,
			plugin,
			single_info.coverCount,
			single_info.stepMemSize,
			cache,
			cache + cache_size,
			NULL,
			1
		);
	}
	if (!ok) {
		status = HDIFF_ERR_PATCH_FAILED;
	}

cleanup:
	if (cache) free(cache);
	hpatch_TFileStreamOutput_close(&new_data);
	hpatch_TFileStreamInput_close(&diff_data);
	hpatch_TFileStreamInput_close(&old_data);
	return status;
}
