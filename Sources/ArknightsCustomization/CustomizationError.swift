// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import Foundation

package enum CustomizationError: LocalizedError, LauncherDiagnosticError, Sendable {
	case invalidRemoteAsset(URL)
	case invalidPresetImage(URL)
	case invalidCustomImage(URL)
	case invalidCustomVideo(URL)
	case emptyPresetImage(URL)
	case bundledResourceDamaged(BundledResourceError)
	case cannotEncodeAppIcon
	case cannotSetAppIcon
	case presetServiceFailed(status: Int)
	case presetNetworkFailed(detail: String)

	package var errorDescription: String? {
		switch self {
		case .invalidRemoteAsset:
			String(
				localized:
					"The requested content uses an unsupported download address. Check for a launcher update and try again."
			)
		case .invalidPresetImage:
			String(
				localized:
					"This gallery image cannot be used as launcher artwork. Choose another image.")
		case .invalidCustomImage:
			String(
				localized:
					"This image cannot be used as launcher artwork. \(Self.artworkRequirements)")
		case .invalidCustomVideo:
			String(
				localized:
					"This video cannot be used as launcher artwork. \(Self.videoRequirements)")
		case .emptyPresetImage:
			String(localized: "The gallery returned an empty image. Try again in a few minutes.")
		case .bundledResourceDamaged:
			String(
				localized:
					"The launcher is missing a file that it needs. Replace it with a complete copy from the release DMG."
			)
		case .cannotEncodeAppIcon:
			String(localized: "The selected image could not be converted into an app icon.")
		case .cannotSetAppIcon:
			String(localized: "macOS refused to update the app icon.")
		case .presetServiceFailed:
			String(
				localized:
					"The gallery service returned an error. The service may be down. Try again in a few minutes."
			)
		case .presetNetworkFailed:
			String(
				localized: "The gallery could not be reached. Check your connection and try again.")
		}
	}

	package var diagnosticDescription: String {
		switch self {
		case .invalidRemoteAsset(let url):
			"Refused an unsupported remote asset URL: \(url.absoluteString)"
		case .invalidPresetImage(let url):
			"The preset asset is not a supported image or has unsafe dimensions: \(url.absoluteString)"
		case .invalidCustomImage(let url): "The selected file is not a supported image: \(url.path)"
		case .invalidCustomVideo(let url): "The selected file is not a supported video: \(url.path)"
		case .emptyPresetImage(let url):
			"The preset service answered with an empty body: \(url.absoluteString)"
		case .bundledResourceDamaged(let error): error.errorDescription ?? "\(error)"
		case .presetServiceFailed(let status):
			"The preset service returned HTTP status \(status)."
		case .presetNetworkFailed(let detail):
			"The preset service could not be reached: \(detail)"
		case .cannotEncodeAppIcon:
			"The selected image could not be converted into an app icon."
		case .cannotSetAppIcon:
			"macOS refused to update the app icon."
		}
	}

	/// The limits in `invalidCustomVideo`, read from the value that the size check enforces.
	private static var videoRequirements: String {
		let megabytes = AppConstants.Artwork.videoMaximumBytes / (1_024 * 1_024)
		return String(
			localized:
				"Use an H.264 or HEVC video in an MP4 or MOV file, \(String(megabytes)) MB or smaller."
		)
	}

	/// The limits in `invalidCustomImage`, read from the values that the validator enforces.
	private static var artworkRequirements: String {
		let side = AppConstants.Artwork.maximumDimension.formatted(
			.number.locale(Locale(identifier: "en_US")))
		let megabytes = AppConstants.Artwork.launcherMaximumBytes / (1_024 * 1_024)
		let megapixels = AppConstants.Artwork.maximumPixels / 1_000_000
		return String(
			localized:
				"Use a single still image, such as a PNG or JPEG, \(String(megabytes)) MB or smaller, up to \(side) pixels on each side and \(String(megapixels)) million pixels in total."
		)
	}
}

extension CustomizationError: SupportCodeProviding {
	package var supportCode: SupportCode? {
		switch self {
		case .cannotEncodeAppIcon, .cannotSetAppIcon:
			.appIconFailed
		case .presetServiceFailed:
			.serviceError
		case .presetNetworkFailed:
			.networkUnavailable
		case .invalidRemoteAsset, .emptyPresetImage:
			.remoteContentInvalid
		case .bundledResourceDamaged:
			.bundledResourceDamaged
		case .invalidPresetImage, .invalidCustomImage, .invalidCustomVideo:
			.artworkImageInvalid
		}
	}
}
