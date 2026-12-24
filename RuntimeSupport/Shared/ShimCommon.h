/* SPDX-License-Identifier: MPL-2.0 */

/* Code shared by the Windows shims. Each shim is a single translation unit, so these are
 * static and need no separate build input. */

#pragma once

#include <windows.h>

/* Appends `argument` to `destination` using the same quoting rules CommandLineToArgvW
 * expects on the other end: backslashes are only doubled when they immediately precede a
 * quote (or end the argument before the closing quote), so paths with plain backslashes
 * round-trip unchanged while an embedded `"` or a trailing `\` doesn't break the split.
 * Caller must have already sized `destination` for the worst case (2x length + quotes). */
static wchar_t *append_quoted(wchar_t *destination, const wchar_t *argument) {
	const wchar_t *cursor = argument;
	SIZE_T backslashes = 0;

	*destination++ = L'"';
	while (*cursor != L'\0') {
		if (*cursor == L'\\') {
			backslashes++;
			cursor++;
			continue;
		}
		if (*cursor == L'"') {
			while (backslashes > 0) {
				backslashes--;
				*destination++ = L'\\';
				*destination++ = L'\\';
			}
			*destination++ = L'\\';
			*destination++ = L'"';
			cursor++;
			continue;
		}
		while (backslashes > 0) {
			backslashes--;
			*destination++ = L'\\';
		}
		*destination++ = *cursor++;
	}
	while (backslashes > 0) {
		backslashes--;
		*destination++ = L'\\';
		*destination++ = L'\\';
	}
	*destination++ = L'"';
	return destination;
}

/* The client sets this only when it launches the native ARM64 runtime. The x86_64 lane keeps
 * Chromium's own GPU and JIT paths. Keep the key in sync with
 * AppConstants.Runtime.runtimeLaneEnvironmentKey. */
static BOOL uses_native_arm_runtime(void) {
	wchar_t value[8];
	DWORD length =
	    GetEnvironmentVariableW(L"ARKNIGHTS_CLIENT_RUNTIME_LANE", value, ARRAYSIZE(value));

	return length == 3 && value[0] == L'a' && value[1] == L'r' && value[2] == L'm';
}
