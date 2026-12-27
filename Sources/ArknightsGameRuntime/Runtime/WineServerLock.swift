// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Darwin
import Foundation

/// Detects a live wineserver without starting Wine. A wineserver holds a write lock on
/// `/tmp/.wine-<uid>/server-<device>-<inode>/lock` for its whole life, named after its prefix.
package enum WineServerLock {
	/// False for a missing prefix. Never reports a lock that this process holds itself.
	package static func isHeld(forPrefix prefix: URL) throws -> Bool {
		var info = stat()
		guard stat(prefix.path, &info) == 0 else { return try absent() }
		let device = String(UInt64(bitPattern: Int64(info.st_dev)), radix: 16)
		let inode = String(UInt64(info.st_ino), radix: 16)
		let path = "/tmp/.wine-\(getuid())/server-\(device)-\(inode)/lock"
		let descriptor = open(path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
		guard descriptor >= 0 else { return try absent() }
		defer { close(descriptor) }
		var request = Darwin.flock()
		request.l_type = Int16(F_WRLCK)
		request.l_whence = Int16(SEEK_SET)
		request.l_len = 1
		guard fcntl(descriptor, F_GETLK, &request) == 0 else { throw lastError() }
		return request.l_type != Int16(F_UNLCK)
	}

	private static func absent() throws -> Bool {
		guard errno == ENOENT else { throw lastError() }
		return false
	}

	private static func lastError() -> POSIXError {
		POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
	}
}
