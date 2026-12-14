// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation

/// Opens a resumable `.part` file, runs `body`, and closes the handle on every path.
///
/// A close failure after a successful body throws, because the written bytes may be lost. After a
/// body failure the original error wins and the close failure is logged.
func withPartialFile<R>(
	at url: URL,
	log: LauncherLog?,
	isolation: isolated (any Actor)? = #isolation,
	_ body: (FileHandle, Int64) async throws -> R
) async throws -> R {
	let (handle, size) = try openPartialFile(at: url)
	let result: R
	do {
		result = try await body(handle, size)
	} catch {
		closeAfterFailure(handle, at: url, log: log)
		throw error
	}
	try handle.close()
	return result
}

func withPartialFile<R>(
	at url: URL,
	log: LauncherLog?,
	_ body: (FileHandle, Int64) throws -> R
) throws -> R {
	let (handle, size) = try openPartialFile(at: url)
	let result: R
	do {
		result = try body(handle, size)
	} catch {
		closeAfterFailure(handle, at: url, log: log)
		throw error
	}
	try handle.close()
	return result
}

private func openPartialFile(at url: URL) throws -> (FileHandle, Int64) {
	do {
		let opened = try PartialDownloadFile.open(at: url)
		return (opened.handle, opened.size)
	} catch PartialDownloadFileError.unsafeFile(let unsafe) {
		throw InstallerError.unsafeInstallerTemporaryFile(unsafe)
	}
}

private func closeAfterFailure(_ handle: FileHandle, at url: URL, log: LauncherLog?) {
	do {
		try handle.close()
	} catch {
		log?.warning(.install, "partial-close-failed", ["path": url], error: error)
	}
}
