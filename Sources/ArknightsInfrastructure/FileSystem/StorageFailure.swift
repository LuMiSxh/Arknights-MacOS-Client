// SPDX-License-Identifier: MPL-2.0

import Foundation

/// A file-system failure caused by the volume rather than by the launcher's data.
package enum StorageFailure: Equatable, Sendable {
	/// The volume, or the user's quota on it, has no room left for the write.
	case outOfSpace
	/// The volume is read-only, or the process may not access the file.
	case readOnlyOrDenied

	/// Returns the storage cause in `error` or in the errors underneath it, outermost first.
	/// Returns nil when no error in the chain names a storage cause.
	package static func classify(_ error: any Error) -> StorageFailure? {
		var current: NSError? = error as NSError
		while let candidate = current {
			if let failure = failure(for: candidate) { return failure }
			current = candidate.userInfo[NSUnderlyingErrorKey] as? NSError
		}
		return nil
	}

	private static func failure(for error: NSError) -> StorageFailure? {
		switch (error.domain, error.code) {
		case (NSPOSIXErrorDomain, Int(ENOSPC)), (NSPOSIXErrorDomain, Int(EDQUOT)),
			(NSCocoaErrorDomain, CocoaError.fileWriteOutOfSpace.rawValue):
			.outOfSpace
		case (NSPOSIXErrorDomain, Int(EROFS)), (NSPOSIXErrorDomain, Int(EACCES)),
			(NSPOSIXErrorDomain, Int(EPERM)),
			(NSCocoaErrorDomain, CocoaError.fileWriteVolumeReadOnly.rawValue),
			(NSCocoaErrorDomain, CocoaError.fileWriteNoPermission.rawValue),
			(NSCocoaErrorDomain, CocoaError.fileReadNoPermission.rawValue):
			.readOnlyOrDenied
		default:
			nil
		}
	}
}
