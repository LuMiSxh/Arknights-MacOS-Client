// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore

extension BundledResource {
	/// The resource decoded as an image.
	///
	/// - Throws: `BundledResourceError.corrupt` when the content is not an image.
	package func image(in bundle: Bundle? = nil) throws -> NSImage {
		guard let image = NSImage(data: try data(in: bundle)) else {
			throw BundledResourceError.corrupt(path: path, reason: "The content is not an image.")
		}
		return image
	}
}
