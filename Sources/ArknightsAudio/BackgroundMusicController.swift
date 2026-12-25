// SPDX-License-Identifier: MPL-2.0

import AppKit
import ArknightsCore
import ArknightsCustomization
import Combine
import Foundation
import Observation
import YouTubePlayerKit

/// Owns the hidden YouTube player and coordinates launcher, game, and user playback actions.
@MainActor
@Observable
package final class BackgroundMusicController {
	var player: YouTubePlayer?
	var playbackState: YouTubePlayer.PlaybackState?
	var operation: BackgroundMusicOperation = .idle
	var playbackExpectation: BackgroundMusicPlaybackExpectation?

	let lifecycle: LauncherLifecycleStore
	let settings: LauncherPreferencesController
	let nowPlaying: NowPlayingCoordinator
	let playerCommands: BackgroundMusicPlayerCommands
	let clock: any Clock<Duration>
	let openURL: (URL) -> Void
	package var currentMusicTitle: String?
	var currentMusicVideoID: String?
	var currentSource: YouTubePlayer.Source?
	/// Changes only through `transition(_:)`, apart from tests that stage a phase.
	var phase: MusicPhase = .off
	/// Picks the first playlist track; the argument is the playlist length.
	let randomIndex: (Int) -> Int
	@ObservationIgnored var didStartCurrentPlaylist = false
	@ObservationIgnored var consecutiveFailures = 0
	@ObservationIgnored let eventSlot = TaskSlot()
	@ObservationIgnored let sourceChangeSlot = TaskSlot()
	@ObservationIgnored let playerSlot = TaskSlot()
	@ObservationIgnored let loadingSlot = TaskSlot()
	@ObservationIgnored let operationSlot = TaskSlot()
	@ObservationIgnored let expectationSlot = TaskSlot()
	@ObservationIgnored let fadeSlot = TaskSlot()
	@ObservationIgnored let volumeSlot = TaskSlot()
	@ObservationIgnored let titleSlot = TaskSlot()
	/// The running fade; `fadeSlot` owns it. Non-nil only while a fade runs.
	@ObservationIgnored var fadeTask: Task<Void, Never>?
	/// The running track or playback change; `operationSlot` decides whether its result is current.
	@ObservationIgnored var operationTask: Task<Void, Never>?
	@ObservationIgnored var playerGeneration: TaskSlot.Token
	@ObservationIgnored var lastObservedTitle: String?
	@ObservationIgnored var lastObservedVideoID: String?
	@ObservationIgnored var activityObserverID: UUID?
	@ObservationIgnored var lifecycleObservationTask: Task<Void, Never>?
	@ObservationIgnored var isFollowingChanges = false
	@ObservationIgnored var observedMusicPreferences: MusicPreferencesSnapshot?
	@ObservationIgnored var observedIsChecking: Bool?

	package convenience init(
		lifecycle: LauncherLifecycleStore,
		settings: LauncherPreferencesController,
		launcherIconManager: LauncherIconManager,
		initialMusicTitle: String? = nil,
		openURL: @escaping (URL) -> Void
	) {
		self.init(
			lifecycle: lifecycle,
			settings: settings,
			launcherIconManager: launcherIconManager,
			initialMusicTitle: initialMusicTitle,
			playerCommands: .live,
			openURL: openURL
		)
	}

	init(
		lifecycle: LauncherLifecycleStore,
		settings: LauncherPreferencesController,
		launcherIconManager: LauncherIconManager,
		initialMusicTitle: String? = nil,
		playerCommands: BackgroundMusicPlayerCommands = .live,
		clock: any Clock<Duration> = ContinuousClock(),
		randomIndex: @escaping (Int) -> Int = { Int.random(in: 0..<$0) },
		openURL: @escaping (URL) -> Void
	) {
		self.randomIndex = randomIndex
		self.lifecycle = lifecycle
		self.settings = settings
		self.playerCommands = playerCommands
		self.clock = clock
		self.openURL = openURL
		playerGeneration = playerSlot.begin()
		currentMusicTitle = initialMusicTitle
		nowPlaying = NowPlayingCoordinator(icon: launcherIconManager.currentIcon)
		launcherIconManager.iconDidChange = { [weak self] icon in
			self?.nowPlaying.updateArtwork(icon)
		}
	}

	/// Sleeps on the injected clock with 10% leeway.
	func sleep(for duration: Duration) async throws {
		try await clock.sleep(for: duration, tolerance: duration / 10)
	}

	var isPlaying: Bool {
		if let playbackIntent { return playbackIntent == .playing }
		return playbackState == .playing || playbackState == .buffering
	}

	/// True from the single game fade-out until the game process ends.
	var isSilencedForGame: Bool { phase.isSilencedForGame }

	var isUnavailable: Bool { phase.isUnavailable }

	func transition(_ event: MusicPhaseEvent) {
		phase = phase.applying(event)
	}

	var isChangingTrack: Bool { operation.isChangingTrack }

	var isChangingPlayback: Bool { operation.isChangingPlayback }

	var playbackIntent: PlaybackIntent? {
		guard let playbackExpectation, isCurrent(playbackExpectation) else { return nil }
		return playbackExpectation.intent
	}

	var canNavigatePlaylist: Bool {
		guard case .playlist = currentSource else { return false }
		return true
	}

	var controlsAreUnavailable: Bool {
		phase == .off || lifecycle.activity.hasGameProcess
	}

	var isMuted: Bool { settings.launcherMusicMuted }

	var effectiveVolume: Double {
		isMuted ? 0 : settings.launcherMusicVolume
	}

	func startIfNeeded() {
		guard !lifecycle.state.refresh.isChecking,
			settings.playsLauncherMusic,
			!lifecycle.activity.hasGameProcess
		else { return }
		setupPlayer()
	}

	func refreshDidChange(isChecking: Bool) {
		guard !isChecking, player == nil else { return }
		startIfNeeded()
	}

	/// Starts following launcher activity and music preferences while the view is mounted.
	func start() {
		guard !isFollowingChanges else { return }
		isFollowingChanges = true
		lifecycle.log.info(
			.music, "started-following-state",
			["enabled": settings.playsLauncherMusic]
		)
		activityObserverID = lifecycle.observeActivityChanges { [weak self] in
			guard let self else { return }
			self.gameActivityDidChange(to: self.lifecycle.activity)
		}
		observedMusicPreferences = musicPreferences
		observedIsChecking = lifecycle.state.refresh.isChecking
		observeFollowedState()
		startIfNeeded()
	}

	private var musicPreferences: MusicPreferencesSnapshot {
		MusicPreferencesSnapshot(
			url: settings.launcherMusicURL,
			isEnabled: settings.playsLauncherMusic,
			volume: settings.launcherMusicVolume,
			isMuted: settings.launcherMusicMuted
		)
	}

	/// One cancellable task follows settings and the refresh flag. Observation tracking fires
	/// once, so the loop re-arms it after every change.
	private func observeFollowedState() {
		lifecycleObservationTask?.cancel()
		lifecycleObservationTask = Task { [weak self] in
			while !Task.isCancelled {
				guard let self else { return }
				let (changes, continuation) = AsyncStream<Void>.makeStream(
					bufferingPolicy: .bufferingNewest(1))
				withObservationTracking {
					_ = self.musicPreferences
					_ = self.lifecycle.state.refresh.isChecking
				} onChange: {
					continuation.yield(())
				}
				var iterator = changes.makeAsyncIterator()
				guard await iterator.next() != nil, !Task.isCancelled else { return }
				self.followedStateDidChange()
			}
		}
	}

	/// Applies every followed value that changed since the previous observation.
	private func followedStateDidChange() {
		guard isFollowingChanges else { return }
		let previousPreferences = observedMusicPreferences
		let currentPreferences = musicPreferences
		observedMusicPreferences = currentPreferences
		if let previousPreferences, previousPreferences != currentPreferences {
			if previousPreferences.url != currentPreferences.url { sourceDidChange() }
			if previousPreferences.isEnabled != currentPreferences.isEnabled {
				enabledDidChange(to: currentPreferences.isEnabled)
			}
			if previousPreferences.volume != currentPreferences.volume
				|| previousPreferences.isMuted != currentPreferences.isMuted
			{
				volumeDidChange(to: currentPreferences.volume)
			}
		}
		let isChecking = lifecycle.state.refresh.isChecking
		guard observedIsChecking != isChecking else { return }
		observedIsChecking = isChecking
		refreshDidChange(isChecking: isChecking)
	}

	func sourceDidChange() {
		guard settings.playsLauncherMusic, !lifecycle.activity.hasGameProcess else { return }
		sourceChangeSlot.replace { [weak self, clock] token in
			do {
				let debounce = AppConstants.Music.sourceChangeDebounce
				try await clock.sleep(for: debounce, tolerance: debounce / 10)
			} catch {
				return
			}
			guard let self, sourceChangeSlot.owns(token) else { return }
			sourceChangeSlot.invalidate()
			// A paused player is left alone; the next press on Play loads the new source.
			guard settings.playsLauncherMusic, !lifecycle.activity.hasGameProcess,
				!phase.isUserPaused
			else { return }
			if let source = parsedYouTubeSource, player != nil, currentSource == source { return }
			setupPlayer()
		}
	}

	func enabledDidChange(to isEnabled: Bool) {
		if isEnabled {
			// During a game the normal path starts playback after the game ends.
			if !lifecycle.activity.hasGameProcess { setupPlayer() }
		} else {
			stopAndClearPlayer()
		}
	}

	func volumeDidChange(to volume: Double) {
		guard fadeTask == nil else { return }
		scheduleVolumeUpdate(to: isMuted ? 0 : volume)
	}

	func toggleMute() {
		settings.launcherMusicMuted.toggle()
		// A running fade reads the volume at every step; it must still finish and pause.
		guard fadeTask == nil else { return }
		scheduleVolumeUpdate(to: effectiveVolume)
	}

	/// The launcher music keeps playing while the game loads and fades out once, when its window appears.
	func gameActivityDidChange(to activity: LauncherActivity) {
		if case .runningGame = activity {
			guard !isSilencedForGame else { return }
			transition(.gameWindowAppeared)
			if isSilencedForGame { performFadeOut() }
		} else if !activity.hasGameProcess {
			// A launch that stops before the window appears never silenced the music.
			let wasSilenced = isSilencedForGame
			transition(.gameProcessEnded)
			guard settings.playsLauncherMusic, !phase.isUserPaused else { return }
			// A Music URL changed during the game loads now, like a change outside a game.
			if let currentSource, parsedYouTubeSource != currentSource {
				setupPlayer()
				return
			}
			if phase == .off {
				startIfNeeded()
			} else if wasSilenced {
				performFadeIn()
			}
		}
	}

	func togglePlayback() {
		guard !controlsAreUnavailable, !isChangingTrack, !isChangingPlayback else { return }
		if isPlaying {
			pauseFromUserAction()
		} else if phase.isUserPaused, parsedYouTubeSource != currentSource {
			// The Music URL changed during the pause.
			setupPlayer()
		} else {
			transition(.userResumed)
			guard let player else { return }
			let operation = beginOperation(.playbackChange(.playing))
			performFadeIn(on: player, userPlaybackOperation: operation)
		}
	}

	func playNextTrack() {
		changeTrack(direction: .next)
	}

	func playPreviousTrack() {
		changeTrack(direction: .previous)
	}

	func stop() {
		isFollowingChanges = false
		lifecycleObservationTask?.cancel()
		lifecycleObservationTask = nil
		if let activityObserverID {
			lifecycle.removeActivityObserver(activityObserverID)
			self.activityObserverID = nil
		}
		observedMusicPreferences = nil
		observedIsChecking = nil
		stopAndClearPlayer()
	}

	private func setupPlayer() {
		guard let source = parsedYouTubeSource else {
			stopAndClearPlayer()
			lifecycle.log.error(.music, "invalid-url")
			return
		}
		let sourceType = sourceTypeName(source)

		invalidatePlayerTasks()
		// Only a new player or source picks a random start; reusing the playlist resumes it.
		if player == nil || currentSource != source {
			didStartCurrentPlaylist = false
		}
		consecutiveFailures = 0
		currentSource = source
		transition(.sourceLoaded)

		if let player {
			observeEvents(of: player)
			loadingSlot.replace { [weak self] token in
				guard let self else { return }
				do {
					let isNewSource = player.source == nil || player.source != source
					if isNewSource {
						try await playerCommands.load(player, source)
					}
					guard loadingSlot.owns(token) else { return }
					lifecycle.log.info(.music, "source-loaded", ["source": sourceType])
					// A freshly cued playlist starts from its `.cued` event, once YouTube knows its tracks.
					// The user can pause while the source loads.
					if !(isNewSource && source.isPlaylist), !phase.isUserPaused {
						performFadeIn(on: player)
					}
				} catch {
					guard loadingSlot.owns(token) else { return }
					lifecycle.log.error(.music, "source-load-failed", error: error)
				}
				guard loadingSlot.owns(token) else { return }
				loadingSlot.invalidate()
			}
			return
		}

		let newPlayer = YouTubePlayer(
			source: source,
			parameters: .init(
				// A playlist starts on a random track, so it must not play track 0 first.
				autoPlay: !source.isPlaylist,
				showControls: false,
				restrictRelatedVideosToSameChannel: false
			)
		)
		lifecycle.log.debug(.music, "player-initializing", ["source": sourceType])
		player = newPlayer
		observeEvents(of: newPlayer)
	}

	var parsedYouTubeSource: YouTubePlayer.Source? {
		let trimmedURL = settings.launcherMusicURL.trimmingCharacters(in: .whitespacesAndNewlines)
		guard
			let url = URL(string: trimmedURL),
			let host = url.host?.lowercased()
		else { return nil }

		if host.contains("youtube.com") || host.contains("youtu.be") {
			if let listID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
				.queryItems?.first(where: { $0.name == "list" })?.value
			{
				return .playlist(id: listID)
			}
			if host.contains("youtu.be") {
				return .video(id: url.lastPathComponent)
			}
			if let videoID = URLComponents(url: url, resolvingAgainstBaseURL: false)?
				.queryItems?.first(where: { $0.name == "v" })?.value
			{
				return .video(id: videoID)
			}
		}
		return .init(url: url)
	}

	private func sourceTypeName(_ source: YouTubePlayer.Source) -> String {
		if case .playlist = source { return "playlist" }
		if case .video = source { return "video" }
		return "custom URL"
	}

	package func openCurrentMusicURL() {
		if let currentMusicVideoID,
			let url = URL(string: "https://www.youtube.com/watch?v=\(currentMusicVideoID)")
		{
			openURL(url)
			return
		}
		let trimmed = settings.launcherMusicURL.trimmingCharacters(in: .whitespacesAndNewlines)
		if let url = URL(string: trimmed),
			url.scheme?.lowercased() == "https",
			!(url.host ?? "").isEmpty
		{
			openURL(url)
		}
	}

}

/// The launcher music preferences the controller follows while the view is mounted.
struct MusicPreferencesSnapshot: Equatable {
	let url: String
	let isEnabled: Bool
	let volume: Double
	let isMuted: Bool
}
