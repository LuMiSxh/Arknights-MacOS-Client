// SPDX-License-Identifier: MPL-2.0

import AVFoundation

// Draws the custom background video. Pausing holds the current frame and resuming continues from
// it. The poster underneath is only the placeholder until the layer draws its first frame.
final class LauncherVideoBackground {
	let layer: AVPlayerLayer
	private let player: AVQueuePlayer
	private let looper: AVPlayerLooper
	private var isPlaying = false

	init(url: URL) {
		let player = AVQueuePlayer()
		player.isMuted = true
		// A decorative background must not keep the display awake.
		player.preventsDisplaySleepDuringVideoPlayback = false
		// A local looping background has nothing to buffer, so start on the first frame instead of
		// waiting for the player to decide it can keep up.
		player.automaticallyWaitsToMinimizeStalling = false
		self.player = player
		looper = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
		layer = AVPlayerLayer(player: player)
		layer.videoGravity = .resizeAspectFill
	}

	func setPlaying(_ playing: Bool) {
		guard playing != isPlaying else { return }
		isPlaying = playing
		if playing {
			player.play()
		} else {
			// Hold the current frame so resuming continues in place.
			player.pause()
		}
	}

	func stop() {
		looper.disableLooping()
		player.pause()
	}
}
