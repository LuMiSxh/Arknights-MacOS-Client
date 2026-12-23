// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Testing

@testable import ArknightsLauncherServices

// Pins the support code of each `CaptureError` case. Message text is copy and is not pinned here.
private let captureSupportCodeCases: [(CaptureError, SupportCode)] = [
	(.permissionDenied, .screenCapturePermissionDenied),
	(.noGameWindow, .screenCaptureWindowMissing),
	(.saveFailed("test"), .localFileFailed),
]

struct CaptureSupportCodeTests {
	@Test(arguments: captureSupportCodeCases)
	func supportCodeIsPinned(_ error: CaptureError, _ code: SupportCode) {
		#expect(error.supportCode == code)
	}
}
