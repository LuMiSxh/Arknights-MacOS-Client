// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsGameInstallation
import ArknightsInfrastructure
import Foundation
import Observation

/// Manages install state, update checks, split-ZIP downloads, and incremental patching for
/// Arknights: Endfield.
@MainActor
@Observable
package final class EndfieldInstallationController {
	private let lifecycle: LauncherLifecycleStore
	private let paths: AppPaths
	private let preferences: LauncherPreferencesStore
	private let api: EndfieldLauncherAPI
	private let installer: EndfieldInstaller
	private let patcher: EndfieldPatcher
	private let log: LauncherLog
	@ObservationIgnored private let refreshSlot = TaskSlot()
	@ObservationIgnored private var installTask: Task<Void, Never>?

	package private(set) var server: EndfieldServer
	package private(set) var installDirectory: URL
	package private(set) var installedVersion: String?
	package private(set) var latestVersion: String?
	package private(set) var latestManifest: EndfieldManifest?
	package private(set) var latestPatch: EndfieldPatch?
	package private(set) var isChecking = false
	package private(set) var progress: EndfieldInstaller.Progress?

	/// The executable exists and `config.ini` names a version. A half-finished download has no
	/// readable `config.ini`, so it never counts as installed.
	package var isInstalled: Bool {
		let exe = installDirectory.appending(path: AppConstants.Endfield.executableName)
		return installedVersion != nil && FileManager.default.fileExists(atPath: exe.path)
	}

	package func isServerInstalled(_ targetServer: EndfieldServer) -> Bool {
		let directory = preferences.endfieldInstallDirectory(
			for: targetServer, default: paths.endfieldGameInstall(for: targetServer))
		let exe = directory.appending(path: AppConstants.Endfield.executableName)
		guard FileManager.default.fileExists(atPath: exe.path) else { return false }
		do {
			_ = try EndfieldInstalledGame.read(from: directory)
			return true
		} catch {
			return false
		}
	}

	package var installedServers: [EndfieldServer] {
		EndfieldServer.allCases.filter { isServerInstalled($0) }
	}

	#if DEBUG
		package func simulateState(server newServer: EndfieldServer, isInstalled: Bool) {
			refreshSlot.invalidate()
			server = newServer
			installDirectory = preferences.endfieldInstallDirectory(
				for: newServer, default: paths.endfieldGameInstall(for: newServer))
			installedVersion = isInstalled ? "1.0.0" : nil
			latestVersion = "1.0.0"
			isChecking = false
		}
	#endif

	package var hasUpdateAvailable: Bool {
		guard isInstalled, let latestVersion else { return false }
		return installedVersion != latestVersion && (latestPatch != nil || latestManifest != nil)
	}

	package var isDownloading: Bool {
		installTask != nil
	}

	package init(
		lifecycle: LauncherLifecycleStore,
		paths: AppPaths,
		preferences: LauncherPreferencesStore,
		api: EndfieldLauncherAPI = EndfieldLauncherAPI(),
		installer: EndfieldInstaller? = nil,
		patcher: EndfieldPatcher? = nil,
		log: LauncherLog
	) {
		self.lifecycle = lifecycle
		self.paths = paths
		self.preferences = preferences
		self.api = api
		self.installer = installer ?? EndfieldInstaller(log: log)
		self.patcher = patcher ?? EndfieldPatcher(log: log)
		self.log = log
		let initialServer = preferences.selectedEndfieldServer()
		self.server = initialServer
		self.installDirectory = preferences.endfieldInstallDirectory(
			for: initialServer, default: paths.endfieldGameInstall(for: initialServer))
		reloadInstalledVersion()
	}

	package func selectServer(_ newServer: EndfieldServer) {
		guard lifecycle.activity == .idle, server != newServer else { return }
		server = newServer
		preferences.setSelectedEndfieldServer(newServer)
		installDirectory = preferences.endfieldInstallDirectory(
			for: newServer, default: paths.endfieldGameInstall(for: newServer))
		latestVersion = nil
		latestManifest = nil
		latestPatch = nil
		reloadInstalledVersion()
		refresh()
	}

	package func reloadInstalledVersion() {
		do {
			installedVersion = try EndfieldInstalledGame.read(from: installDirectory).version
		} catch {
			installedVersion = nil
			if !isMissingConfig(error) {
				log.warning(.install, "endfield-installed-version-unreadable", error: error)
			}
		}
	}

	private func isMissingConfig(_ error: any Error) -> Bool {
		guard case EndfieldInstallError.missingInstalledConfig = error else { return false }
		return true
	}

	package func setInstallDirectory(_ url: URL) {
		guard lifecycle.activity == .idle else { return }
		installDirectory = url
		preferences.setEndfieldInstallDirectory(url, for: server)
		reloadInstalledVersion()
	}

	package func refresh() {
		reloadInstalledVersion()
		let currentVersion = installedVersion
		let targetServer = server
		isChecking = true
		refreshSlot.replace { [weak self, api, log] token in
			defer {
				if let self, self.refreshSlot.owns(token) {
					self.isChecking = false
				}
			}
			do {
				let response = try await api.fetchLatest(
					installedVersion: currentVersion, for: targetServer)
				let manifest: EndfieldManifest?
				if let pkg = response.manifest {
					manifest = pkg
				} else if currentVersion == nil {
					manifest = try await api.fetchManifest(for: targetServer)
				} else {
					manifest = nil
				}
				guard let self, self.refreshSlot.owns(token), self.server == targetServer else {
					return
				}
				self.latestVersion = response.version
				self.latestManifest = manifest
				self.latestPatch = response.patch
			} catch {
				guard let self, self.refreshSlot.owns(token) else { return }
				if !(error is CancellationError) {
					log.warning(.install, "endfield-refresh-failed", error: error)
				}
			}
		}
	}

	package func installOrUpdate() {
		guard lifecycle.activity == .idle, installTask == nil else { return }
		let installID = UUID()
		guard let lease = lifecycle.begin(.installing(id: installID, stage: .preparing)) else {
			return
		}
		lifecycle.setStatus(.preparingInstallation)
		let targetServer = server
		let targetDir = installDirectory
		let downloadsDir = paths.endfieldDownloadsDirectory(for: targetServer)
		let existingPatch = isInstalled ? latestPatch : nil
		let existingManifest = latestManifest

		installTask = Task { [weak self] in
			guard let self else { return }
			let (updates, continuation) = AsyncStream.makeStream(
				of: EndfieldInstaller.Progress.self, bufferingPolicy: .bufferingNewest(1))
			// The installer already admits progress at 10 Hz; this consumer only keeps the
			// newest value and ends before `progress` is cleared.
			let consumer = Task { [weak self] in
				for await update in updates { self?.progress = update }
			}
			do {
				try await self.runInstall(
					patch: existingPatch, manifest: existingManifest, server: targetServer,
					gameDirectory: targetDir, downloadsDirectory: downloadsDir,
					onProgress: { continuation.yield($0) }
				)
			} catch is CancellationError {
				self.lifecycle.setStatus(.paused)
			} catch {
				self.lifecycle.show(error)
			}
			continuation.finish()
			await consumer.value
			self.installTask = nil
			self.progress = nil
			self.lifecycle.end(lease)
			self.reloadInstalledVersion()
			self.lifecycle.setStatus(self.isInstalled ? .ready : .install)
		}
	}

	/// Tries the incremental patch first, then the full split-ZIP install.
	private func runInstall(
		patch existingPatch: EndfieldPatch?,
		manifest existingManifest: EndfieldManifest?,
		server: EndfieldServer,
		gameDirectory: URL,
		downloadsDirectory: URL,
		onProgress: @escaping @Sendable (EndfieldInstaller.Progress) -> Void
	) async throws {
		if let patch = existingPatch, !patch.urls.isEmpty {
			do {
				lifecycle.setStatus(.downloading)
				try await patcher.applyPatch(
					patch, server: server, gameDirectory: gameDirectory,
					workingDirectory: downloadsDirectory)
				return
			} catch is CancellationError {
				throw CancellationError()
			} catch {
				log.warning(.install, "endfield-patch-fallback-to-full", error: error)
			}
		}
		let manifest: EndfieldManifest
		if let existingManifest {
			manifest = existingManifest
		} else {
			manifest = try await api.fetchManifest(for: server)
		}
		lifecycle.setStatus(.downloading)
		try await installer.install(
			manifest: manifest,
			server: server,
			gameDirectory: gameDirectory,
			downloadsDirectory: downloadsDirectory,
			planFile: paths.endfieldZipPlanFile(for: server, version: manifest.version),
			stateFile: paths.endfieldInstallStateFile(for: server, version: manifest.version),
			onProgress: onProgress
		)
	}

	package func cancelDownload() {
		installTask?.cancel()
	}
}
