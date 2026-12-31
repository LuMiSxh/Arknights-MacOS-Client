// SPDX-License-Identifier: MPL-2.0

import Foundation

package enum AppConstants {
	package enum Onboarding {
		// Bump to make every returning player rerun setup. Progress resets; preferences stay.
		// 2: launcher 0.7.0 replaced display settings with setup questions, so everyone answers them.
		// 3: launcher 1.0 downloads the runtime separately, merges it with the game location and
		// Rosetta 2 into one Install step, and adds the Look step. Returning players keep their answers.
		// 4: launcher 1.0.3 adds the Update channel question to Updates and Integrations.
		package static let schemaVersion = 4
	}

	package enum Game {
		/// Approximate disk space a full install needs, per server. The publishers report only the
		/// update package, and the game loads more files after the first start.
		package static func approximateInstallBytes(for region: GameRegion) -> Int64 {
			switch region {
			case .global, .japan, .korea: 27 * 1_000_000_000
			case .taiwan: 25 * 1_000_000_000
			case .china: 29 * 1_000_000_000
			case .chinaBilibili: 30 * 1_000_000_000
			}
		}

		package static let installedStateFileName = ".arknights-client-state.json"
		package static let installedStateSchemaVersion = 1
		package static let installedStateMaximumBytes = 8 * 1_024 * 1_024
		/// Bump when an update must find and remove files that an older launcher left behind.
		/// An install state without this value was written before the cleanup existed.
		package static let obsoleteFileCleanupVersion = 1
		package static let gameResourceIndexMaximumBytes = 32 * 1_024 * 1_024
		package static let installerStagingDirectoryName = ".arknights-client-install-staging"
		package static let installerResumeMetadataMaximumBytes = 16 * 1_024
		package static let runtimeMigrationStateMaximumBytes = 64 * 1_024
		package static let runtimeManifestMaximumBytes = 64 * 1_024
		package static let userDirectoryConfigurationMaximumBytes = 64 * 1_024
		package static let vuplexOfficialHelperMaximumBytes = 5 * 1_024 * 1_024
		package static let vuplexShimMaximumBytes = 1 * 1_024 * 1_024
		package static let platformProcessAssetMaximumBytes = 4 * 1_024 * 1_024
		package static let bilibiliPlatformAssetMaximumBytes = 16 * 1_024 * 1_024
		package static let gameModeQuitWaitSeconds: Double = 3
		/// Title bar height assumed when the real one cannot be measured.
		static let standardWindowTitleBarHeight: CGFloat = 28
		/// Share of the usable screen the "leave room" game window may cover.
		static let compactWindowScreenShare = 0.65
		/// Smallest custom window size, in points.
		package static let customWindowMinimum = GameDisplaySize(width: 640, height: 360)
		/// Largest custom window side, in points.
		package static let customWindowMaximumDimension = 8192
		static let generatedResolutionHeightStep = 360
		/// Smallest on-screen window treated as the game window; smaller helper windows are ignored.
		package static let minimumGameWindowWidth: Double = 320
		package static let minimumGameWindowHeight: Double = 200
	}

	package enum Runtime {
		/// The Dock and menu-bar name of the game process.
		package static let applicationName = "Arknights"
		/// Part of the prefix revision. Increment it only to replay the prefix setup for every
		/// user while the runtime archive stays the same.
		package static let prefixRevision = 2
		// Read by the bridge and shim that run inside Wine; keep their literals in step.
		package static let launcherProcessIdentifierEnvironmentKey = "ARKNIGHTS_CLIENT_LAUNCHER_PID"
		package static let gameIconPathEnvironmentKey = "ARKNIGHTS_CLIENT_GAME_ICON_PATH"
		package static let browserScaleFactorEnvironmentKey =
			"ARKNIGHTS_CLIENT_BROWSER_SCALE_FACTOR"
		/// Set to `arm` only when the native ARM64 runtime launches the game.
		package static let runtimeLaneEnvironmentKey = "ARKNIGHTS_CLIENT_RUNTIME_LANE"
		// One key per compatibility patch gate. Every launch sends each key as "1" or "0",
		// so the runtime's own defaults never decide behavior for our launches.
		package static let aceImportsEnvironmentKey = "LMISXH_AKMOCL_ACE_IMPORTS"
		package static let appContainerEnvironmentKey = "LMISXH_AKMOCL_APPCONTAINER"
		package static let winsockEnvironmentKey = "LMISXH_AKMOCL_WINSOCK"
		package static let cefCompatEnvironmentKey = "LMISXH_AKMOCL_CEF"
		package static let cnCompatEnvironmentKey = "LMISXH_AKMOCL_CN"
		package static let fullscreenEnvironmentKey = "LMISXH_AKMOCL_FULLSCREEN"
		package static let hardwareCursorEnvironmentKey = "LMISXH_AKMOCL_CURSOR"
		package static let menuEnvironmentKey = "LMISXH_AKMOCL_MENU"
		package static let audioEnvironmentKey = "LMISXH_AKMOCL_AUDIO"
		package static let aceTimingEnvironmentKey = "LMISXH_AKMOCL_ACE_TIMING"
		package static let aceDispatcherEnvironmentKey = "LMISXH_AKMOCL_ACE_DISPATCHER"
		package static let aceRosettaEnvironmentKey = "LMISXH_AKMOCL_ACE_ROSETTA"
		package static let eflagsEnvironmentKey = "LMISXH_AKMOCL_EFLAGS"
		package static let hybridThreadEnvironmentKey = "LMISXH_AKMOCL_HYBRID_THREAD"
		package static let loaderLinkEnvironmentKey = "LMISXH_AKMOCL_LOADER_LINK"
		package static let squircleIconEnvironmentKey = "LMISXH_AKMOCL_SQUIRCLE_ICON"
		/// DXMT's upstream switch for its MetalFX spatial-upscaling swapchain.
		package static let metalFXSpatialUpscalingEnvironmentKey = "DXMT_METALFX_SPATIAL_SWAPCHAIN"
		/// The only persisted runtime choice. It names the lane, not a version.
		package static let runtimeSelectionFilename = "runtime-selection.json"
		package static let runtimeSelectionMaximumBytes = 4 * 1_024
		/// Upper bounds for a runtime archive: the decompressed tar, a GNU long name, and a PAX header.
		package static let archiveMaximumDecompressedBytes: Int64 = 4 * 1_024 * 1_024 * 1_024
		package static let archiveMaximumLongValueBytes = 64 * 1_024
		package static let archiveMaximumPaxRecordBytes = 1_024 * 1_024
		/// Upper bound for a delta's `delta.json`.
		package static let deltaManifestMaximumBytes = 16 * 1_024 * 1_024
		/// Upper bound for one patched or added file; the installer holds its result in memory.
		package static let deltaFileMaximumBytes = 1_024 * 1_024 * 1_024
		/// The first macOS release that runs the native ARM64 lane. Earlier releases lack the x18
		/// register ABI that Wine needs, so wineboot dies there. macOS 26.5 added it.
		package static let armLaneMinimumMacOS = OperatingSystemVersion(
			majorVersion: 26, minorVersion: 5, patchVersion: 0)
		/// The last macOS major version with general Rosetta 2 support, so the x86_64 lane can run.
		package static let x86LaneLastSupportedMacOSMajorVersion = 27
	}

	package enum Icon {
		package static let canvasDimension: CGFloat = 512
		package static let squircleDimension: CGFloat = 412
		/// Pixels per point for rendered icons, fixed so output never depends on the focused screen.
		package static let renderScale: CGFloat = 2
		/// Sizes in points of a macOS icon file. Each one also exists at twice the pixels.
		package static let familyDimensions: [CGFloat] = [16, 32, 128, 256, 512]
		/// Points on the long edge of the icon that the running process shows, the largest Dock size.
		package static let runningIconDimension: CGFloat = 128
		package static let squircleCornerRadius: CGFloat = 92.3
		/// Hue of the glow in `AppIconTintSource.png`; Dynamic Theme rotates from it.
		package static let baseCyanHue: Double = 0.544
		/// Large enough to stay visible in the 20 pt menu bar icon.
		package static let developmentMarkDiameterRatio: CGFloat = 0.36
		package static let developmentMarkRingRatio: CGFloat = 0.12
		package static let operatorFrameInset: CGFloat = 36
		package static let operatorFrameOpacity: CGFloat = 1.0
		package static let operatorFrameOutlineWidth: CGFloat = 1.5
		package static let launcherAccentSaturation: CGFloat = 0.9
		package static let launcherBackgroundStart: (red: CGFloat, green: CGFloat, blue: CGFloat) =
			(0.035, 0.055, 0.065)
		package static let launcherBackgroundEnd: (red: CGFloat, green: CGFloat, blue: CGFloat) =
			(0.07, 0.075, 0.085)
		package static let launcherAvatarInsetX: CGFloat = 18
		package static let launcherAvatarInsetY: CGFloat = 12
		package static let launcherBevelOpacity: CGFloat = 0.42
		package static let gameBevelOpacity: CGFloat = 0.16
		package static let shadowOpacity: CGFloat = 0.35
		package static let shadowOffset: CGFloat = 6
		package static let shadowBlurRadius: CGFloat = 12
		package static let specularOpacity: CGFloat = 0.2
		package static let specularHeightFraction: CGFloat = 0.55
		/// Below this, a newly resolved hue is treated as unchanged from the persisted icon's.
		package static let dynamicIconHueChangeTolerance: Double = 0.02
	}

	package enum Presence {
		/// Public Discord application ID from the Developer Portal. It is sent in the local
		/// handshake and is not a secret.
		package static let discordApplicationID = "1539589207381770261"
		package static let messageMaximumBytes = 64 * 1_024
		package static let initialRetryBackoff: Duration = .seconds(1)
		package static let maximumRetryBackoff: Duration = .seconds(10)
		package static let handshakeTimeout: Duration = .seconds(3)
	}

	package enum Reminders {
		/// Days of daily resets scheduled ahead. macOS delivers only requests that already exist,
		/// so the window rolls forward at each launch, wake, and settings change.
		package static let rollingWindowDays = 7
		/// macOS keeps at most 64 pending local notifications per app. Stay well under it.
		package static let maximumPendingRequests = 48
		package static let identifierPrefix = "reset."
		/// The category that adds the Play action to a reset reminder.
		package static let notificationCategory = "reset-reminder"
		package static let playAction = "reset-reminder.play"
		/// The `userInfo` key that carries the server the reminder is about.
		package static let regionUserInfoKey = "region"
	}

	package enum Announcements {
		/// The most recently seen announcement IDs kept in the local history.
		package static let seenHistoryLimit = 100
	}

	package enum Screenshots {
		/// The folder under Pictures that holds screenshots unless the user picks another.
		package static let defaultFolderName = "Arknights"
		package static let notificationCategory = "screenshot"
		package static let showInFinderAction = "screenshot.show-in-finder"
		/// The `userInfo` key that carries the saved file path.
		package static let pathUserInfoKey = "path"
		package static let shutterSoundName = "Grab"
		/// The System Settings pane that lists the apps allowed to record the screen.
		package static let screenRecordingSettingsAddress =
			"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
		/// Highest ` (n)` suffix tried before the save fails.
		package static let maximumNameSuffix = 1_000
	}

	package enum Music {
		static let defaultLauncherMusicURL =
			"https://www.youtube.com/playlist?list=PLbuSQ8SJFnFEHL4_T9S0whD-TevceJIsl"
		package static let backgroundMusicViewFrame: Double = 300
		package static let backgroundMusicOpacity: Double = 0.01
		package static let backgroundMusicOffscreenOffset: Double = -10_000
		package static let skipMetadataPlaceholderTitle = "YouTube"
		package static let fadeInDuration: Double = 1.5
		package static let fadeOutDuration: Double = 1.0
		package static let fadeSteps: Int = 10
		package static let sourceChangeDebounce: Duration = .milliseconds(300)
		package static let trackStartTimeout: Duration = .seconds(20)
		/// How often a track change reads the player when YouTube reports no usable event.
		package static let trackStartRecheckInterval: Duration = .seconds(1)
		package static let maxConsecutivePlayerFailures = 3
		package static let playerEventBufferLimit = 32
		package static let collapsedTitleMaxWidth: Double = 300
		package static let titleLineHeight: Double = 14
		package static let titleScrollGap: Double = 24
		package static let titleScrollSpeed: Double = 24
		package static let titleScrollDelay: Duration = .seconds(1.25)
		package static let titleScrollMinimumDuration: Double = 3
		package static let collapsedPlayerHeight: Double = 28
		package static let expandedPlayerWidth: Double = 330
		package static let expandedPlayerHeight: Double = 94
		package static let secondaryControlDimension: Double = 34
		package static let prominentControlDimension: Double = 38
		package static let volumeControlExpandedWidth: Double = 132
		package static let volumeSliderWidth: Double = 82
	}

	package enum Storage {
		/// Reuse a completed directory measurement briefly while Settings is reopened, while
		/// allowing later installs, repairs, and external cache changes to become visible.
		package static let overviewCacheLifetime: TimeInterval = 30
		/// Last measurements that seed Settings until the next measurement replaces them.
		/// The format version lets a future layout be ignored instead of misread.
		package static let overviewCacheFormatVersion = 1

		package static let overviewCacheMaximumBytes = 64 * 1_024
		/// Records the Application Support layout; startup stamps a missing file.
		package static let layoutFilename = "layout.json"
		package static let layoutSchemaVersion = 1
		package static let overviewCacheEntryLimit = 8
	}

	package enum Settings {
		package static let minWidth: Double = 760
		/// Fits the window's 560 pt minimum content height minus the top inset and margins.
		package static let minHeight: Double = 480
		package static let maxWidth: Double = 820
		package static let maxHeight: Double = 570
		package static let windowMargin: Double = 24
	}

	package enum HUD {
		package static let collapsedVersionMaxWidth: Double = 150
		package static let collapsedVersionTitleMaxWidth: Double = 100
		package static let collapsedStatusMaxWidth: Double = 280
		package static let collapsedStatusTitleMaxWidth: Double = 210
		package static let expandedStatusMinWidth: Double = 240
		package static let expandedStatusWidth: Double = 360
		package static let downloadProgressDetailMinWidth: Double = 132
		package static let downloadSpeedDetailMinWidth: Double = 84
		package static let expandedVersionWidth: Double = 260
		package static let expandedVersionHeight: Double = 72
		package static let pillRowTrailingInset: Double = 2
	}

	package enum Network {
		package static let concurrentDownloads = 6
		package static let maxDownloadAttempts = 3
		package static let retryBackoffStep: Duration = .milliseconds(400)
		/// Network samples shorter than this interval are accumulated before being
		/// converted into a rate. This keeps individual HTTP chunks from making the
		/// displayed speed oscillate.
		package static let transferRateSampleInterval: Duration = .milliseconds(250)
		package static let progressEmissionInterval: Duration = .milliseconds(100)
		/// No useful rate can be inferred after this much time without network data.
		/// This deliberately exceeds a normal file/stream hand-off gap.
		package static let transferRateStallTimeout: Duration = .seconds(5)
		/// Refresh stalled-download state even when the HTTP stream has no new chunks.
		package static let transferRateMonitorInterval: Duration = .seconds(1)
		package static let transferRateSmoothingFactor = 0.35
		package static let maximumBufferedStreamBytes = 8 * 1_024 * 1_024
		package static let announcementFeedMaximumBytes = 128 * 1_024
		package static let yostarAPIResponseMaximumBytes = 4 * 1_024 * 1_024
		package static let yostarManifestMaximumBytes = 32 * 1_024 * 1_024
	}

	package enum Presets {
		package static let characterCatalogMaximumBytes = 32 * 1_024 * 1_024
		package static let wallpaperCatalogMaximumBytes = 4 * 1_024 * 1_024
		package static let wallpaperTagsMaximumBytes = 1_024 * 1_024
		/// The repository's current tag manifest, so tags for new wallpapers ship without a release.
		/// App-owned, so it follows `main` on purpose and is not pinned. Bound: `wallpaperTagsMaximumBytes`.
		/// Fallback: the bundled and cached tags.
		package static let wallpaperTagsURL = StaticURL.url(
			"https://raw.githubusercontent.com/LuMiSxh/Arknights-MacOS-Client/main/Sources/ArknightsCore/Resources/WallpaperTags.json"
		)
		package static let imageMaximumBytes = 24 * 1_024 * 1_024
		package static let imageCacheMaximumBytes: Int64 = 256 * 1_024 * 1_024
		/// Downloaded artwork and logos; least recently used files go first.
		package static let artworkCacheMaximumBytes: Int64 = 128 * 1_024 * 1_024
		package static let indexSchemaVersion = 1
		/// In-memory decoded gallery thumbnails; `NSCache` cost is bytes.
		package static let thumbnailCacheMaximumBytes = 32 * 1_024 * 1_024
		/// In-memory rendered Launcher and Game icon pairs (about 8 MiB each).
		package static let iconPairCacheMaximumBytes = 48 * 1_024 * 1_024
		package static let imageDownloadAttempts = 2
		/// Concurrent remote image downloads. The gallery requests a whole grid at once; the image
		/// hosts multiplex over HTTP/2, so this bounds work in flight, not connections.
		package static let imageFetchConcurrency = 16
		// Shares the artwork limits so the gallery never offers an image that cannot be applied.
		package static let imageMaximumDimension = Artwork.maximumDimension
		package static let imageMaximumPixels = Artwork.maximumPixels
		// The CDN resizes on demand. 480 px covers the 400 px decode in CachedPresetImage on Retina.
		package static let thumbnailWidth = 480
		package static let avatarIdentifierMaximumLength = 96
		package static let wallpaperPageSize = 50
		package static let wallpaperPageLimit = 5
		package static let gallerySuggestionLimit = 6
		package static let requestTimeout: TimeInterval = 8
	}

	package enum IO {
		package static let checksumBufferSize = 4 * 1024 * 1024
		package static let fileComparisonBufferSize = 1 * 1_024 * 1_024
		/// Files hashed at once during the check pass; bounds open descriptors and read buffers.
		package static let verificationConcurrency = 4
		package static let processDiagnosticMaximumBytes = 16 * 1_024
		package static let processDiagnosticMaximumCharacters = 4_096
	}

	package enum Logging {
		package static let installerSignpostCategory = "Installer"
		static let maximumFileSize = 4 * 1_024 * 1_024
		static let maximumMessageBytes = 16 * 1_024
		static let truncationMarker = " [trunc]"
		package static let wineLogTailBytes = 2_000
		/// How much of the runtime log a failed Wine setup step reads back for its `err:` lines.
		package static let wineStepTailBytes = 64 * 1_024
		/// How many trailing `err:` lines a failed setup step keeps.
		package static let wineErrorLines = 10
		package static let sdkLogMaximumBytes = 2 * 1_024 * 1_024
		package static let crashReportSearchWindow: TimeInterval = 120
	}

	/// Bounds for the extra files a diagnostics archive collects from the game folder and macOS.
	enum Diagnostics {
		static let recentFileWindow: TimeInterval = 7 * 24 * 60 * 60
		static let recentFileLimit = 20
		static let recentFileMaximumBytes = 2 * 1_024 * 1_024
		/// How much of a crash report is read to find its process path.
		static let crashReportHeaderBytes = 8 * 1_024
	}

	package enum Playtime {
		package static let schemaVersion = 1
		static let statisticsFilename = "playtime.json"
		package static let statisticsMaximumBytes = 64 * 1_024
		package static let dailyHistoryLimit = 31
	}

	package enum Artwork {
		package static let launcherMaximumBytes = 25 * 1_024 * 1_024
		package static let videoMaximumBytes = 200 * 1_024 * 1_024
		// The poster is the placeholder until the player layer draws, and the still when the video
		// cannot play. Its long edge is a floor: the controller raises it to the largest display's
		// backing size, so the still is not upscaled.
		package static let videoPosterMinimumDimension = 2_560
		package static let officialLogoMaximumBytes = 2 * 1_024 * 1_024
		// Measured 2026-11-04: the largest official wallpaper, "The Masses' Travels", is
		// 13,280 x 7,470 px (99.2 MP, 16.4 MiB). Limits add about 10% and round to gallery limits.
		package static let maximumDimension = 16_384
		package static let maximumPixels = 120_000_000
		// Server artwork that fails transiently waits this long before the first retry, then doubles.
		package static let transientRetryLimit = 3
		package static let transientRetryBaseDelay: Duration = .seconds(4)
		// Home shows the server name when a logo takes longer than this. A logo is about 20 KB, so
		// this leaves room for two lost connection attempts, which macOS repeats after 1 and 2 s.
		package static let logoLoadTimeout: Duration = .seconds(5)
		// Home keeps the previous server's logo this long while the next one loads.
		package static let wordmarkHoldLimit: Duration = .seconds(1)
	}

	package enum Timeouts {
		package static let processTerminateGracePeriod: TimeInterval = 3
		package static let processKillGracePeriod: TimeInterval = 1

		/// Covers helper retirement and final wineserver verification before prefix ownership ends.
		package static let runtimeShutdown: Duration = .seconds(20)
		package static let windowReadiness: Duration = .seconds(90)
		package static let windowPollInterval: Duration = .milliseconds(250)
		/// Bound on waiting for AppKit to detach a sheet before the quit path proceeds anyway.
		package static let quitSheetDetachTimeout: Duration = .seconds(3)
	}

	package enum Theme {
		package static let wallpaperSampleSide = 32
		package static let accentHueBuckets = 24
		// Hero artwork can be anything from near-monochrome to neon: these only exclude
		// true noise (near-gray, near-black, blown-out highlights) when picking a hue.
		// Muted pixels are excluded here and weighted down further in the accent score.
		package static let minimumPixelSaturation = 0.25
		package static let minimumPixelBrightness = 0.08
		package static let maximumPixelBrightness = 0.97
		// The winning hue's own saturation/brightness are clamped into this range so the
		// rendered accent stays legible against the launcher's dark chrome regardless of
		// how dark, pale, or muted the source artwork actually was.
		package static let minimumRenderSaturation = 0.65
		package static let maximumRenderSaturation = 0.85
		package static let minimumRenderBrightness = 0.80
		package static let maximumRenderBrightness = 0.95
		// Home controls follow the artwork's composition. The score is the perceptual lightness (0 to 1)
		// of linear-light Rec. 709 luminance, measured on a square of `artworkLuminanceSampleSide` pixels.
		// It mixes the median of the whole frame with the median of the pixels under the Home controls.
		package static let artworkLuminanceSampleSide = 64
		package static let homeLuminanceOverallWeight = 0.4
		package static let homeLuminanceControlWeight = 0.6
		// Unit rectangles with the origin at the top left, in the row order of the sampled bitmap.
		package static let homeControlRegions: [CGRect] = [
			CGRect(x: 0, y: 0, width: 0.35, height: 0.22),  // Branding, top left
			CGRect(x: 0.82, y: 0, width: 0.18, height: 0.16),  // Settings, top right
			CGRect(x: 0.15, y: 0.80, width: 0.70, height: 0.20),  // Launch bar, bottom
			CGRect(x: 0.72, y: 0.88, width: 0.28, height: 0.12),  // Version pill, bottom right
		]
		// Light glass above the light threshold, dark glass below the dark one. Between them the
		// previous decision holds, so artwork near a boundary does not flip back and forth.
		package static let lightHomeLuminanceThreshold = 0.52
		package static let darkHomeLuminanceThreshold = 0.44
		// Cached scores carry this version; bump it when the score changes.
		package static let homeLuminanceVersion = "homeLuminance.v1"
		package static let homeLuminanceCacheLimit = 64
		/// Cached artwork accents; the least recently used entries go first.
		package static let themeAccentCacheLimit = 64
		package static let themeCacheSchemaVersion = 1
	}

	package enum Support {
		package static let copyConfirmationDuration: Duration = .seconds(2)
	}
}
