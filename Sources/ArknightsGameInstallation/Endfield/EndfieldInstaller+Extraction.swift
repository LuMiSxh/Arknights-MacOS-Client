// SPDX-License-Identifier: MPL-2.0

import ArknightsCore
import ArknightsInfrastructure
import Foundation
import Synchronization

extension EndfieldInstaller {
	/// The part range each entry's bytes occupy, indexed like `entries`. An entry ends where the
	/// next one starts, and the last one ends where the central directory starts.
	static func entrySpans(
		of entries: [Zip64StreamReader.Entry],
		directoryOffset: UInt64,
		layout: SplitLayout
	) throws -> [ClosedRange<Int>] {
		let order = entries.indices.sorted { entries[$0].offset < entries[$1].offset }
		var spans = [ClosedRange<Int>](repeating: 0...0, count: entries.count)
		for (position, index) in order.enumerated() {
			let start = entries[index].offset
			let end =
				position + 1 < order.count ? entries[order[position + 1]].offset : directoryOffset
			let first = try layout.partIndex(containing: start)
			let last = try layout.partIndex(containing: end > start ? end - 1 : start)
			spans[index] = first...last
		}
		return spans
	}

	/// Core sliding-window extraction loop, injectable for offline unit tests.
	private func hasExpectedSize(_ url: URL, _ size: Int64) -> Bool {
		guard FileManager.default.fileExists(atPath: url.path) else { return false }
		do {
			let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
			return (attributes[.size] as? NSNumber)?.int64Value == size
		} catch {
			log?.warning(
				.install, "endfield-cached-part-unreadable", ["part": url.lastPathComponent],
				error: error)
			return false
		}
	}

	func runExtraction(
		manifest: EndfieldManifest,
		directory: Zip64StreamReader.CentralDirectory,
		gameDirectory: InstallerDirectory,
		downloadsDirectory: URL,
		stateFile: URL,
		providePart: @Sendable (EndfieldPart, URL, @Sendable (Int64) -> Void) async throws -> Void,
		onProgress: (@Sendable (Progress) -> Void)? = nil
	) async throws {
		let entries = directory.entries
		let validatedPaths = try entries.map { try Zip64StreamReader.checkEntry($0) }
		let reader = try VirtualPartReader(
			sizes: manifest.parts.map(\.size),
			urls: manifest.parts.map { downloadsDirectory.appending(path: $0.name) }
		)
		let spans = try Self.entrySpans(
			of: entries, directoryOffset: directory.offset, layout: reader.layout)
		let order = entries.indices.sorted { entries[$0].offset < entries[$1].offset }

		var state = loadState(from: stateFile, matching: manifest.signature)
		// A completed part may have been truncated since the state was saved; extraction reads it
		// before the download loop would re-verify it, so drop parts whose size no longer matches.
		state.completed = state.completed.filter { index in
			guard manifest.parts.indices.contains(index) else { return false }
			if state.deleted.contains(index) { return true }
			let part = manifest.parts[index]
			return hasExpectedSize(downloadsDirectory.appending(path: part.name), part.size)
		}
		let totalDownload = manifest.downloadSize
		let gate = Mutex(
			ProgressEmissionGate(clock: ContinuousClock(), interval: .milliseconds(100)))

		func completedDownloadBytes() -> Int64 {
			var sum: Int64 = 0
			for (idx, part) in manifest.parts.enumerated()
			where state.completed.contains(idx) || state.deleted.contains(idx) {
				sum += part.size
			}
			return min(sum, totalDownload)
		}

		func emit() {
			guard let onProgress else { return }
			_ = gate.withLock { $0.admit(force: true) }
			onProgress(
				Progress(
					completedParts: state.completed.union(state.deleted).count,
					totalParts: manifest.parts.count,
					downloadedBytes: completedDownloadBytes(),
					totalDownloadBytes: totalDownload,
					extractedEntries: state.extracted.count,
					totalEntries: entries.count
				))
		}

		func extractReady(isolation: isolated (any Actor)? = #isolation) async throws {
			let present = state.completed.subtracting(state.deleted)
			var changed = false
			do {
				for index in order where !state.extracted.contains(index) {
					guard spans[index].allSatisfy({ present.contains($0) }) else { continue }
					try await Zip64StreamReader.extract(
						entries[index], parts: validatedPaths[index], from: reader,
						into: gameDirectory, log: log)
					state.extracted.insert(index)
					changed = true
				}
			} catch {
				if changed {
					log?.attempt(.install, "endfield-state-save-after-failure") {
						try Self.saveState(state, to: stateFile)
					}
				}
				throw error
			}
			if changed { try Self.saveState(state, to: stateFile) }
		}

		func deleteFinished() throws {
			let present = state.completed.subtracting(state.deleted)
			var needed = Set<Int>()
			for (index, span) in spans.enumerated() where !state.extracted.contains(index) {
				needed.formUnion(span)
			}
			let removable = present.subtracting(needed).sorted()
			for partIdx in removable {
				let url = downloadsDirectory.appending(path: manifest.parts[partIdx].name)
				if FileManager.default.fileExists(atPath: url.path) {
					try FileManager.default.removeItem(at: url)
				}
				state.deleted.insert(partIdx)
			}
			if !removable.isEmpty { try Self.saveState(state, to: stateFile) }
		}

		try await extractReady()
		try deleteFinished()
		emit()

		for (index, part) in manifest.parts.enumerated() {
			try Task.checkCancellation()
			if state.deleted.contains(index) { continue }
			let partURL = downloadsDirectory.appending(path: part.name)
			if !(state.completed.contains(index)
				&& FileManager.default.fileExists(atPath: partURL.path))
			{
				state.completed.remove(index)
				let baseBytes = completedDownloadBytes()
				let snapshot = Progress(
					completedParts: state.completed.union(state.deleted).count,
					totalParts: manifest.parts.count,
					downloadedBytes: baseBytes,
					totalDownloadBytes: totalDownload,
					extractedEntries: state.extracted.count,
					totalEntries: entries.count
				)
				try await providePart(part, downloadsDirectory) { bytes in
					guard let onProgress, gate.withLock({ $0.admit(force: false) }) else {
						return
					}
					onProgress(
						Progress(
							completedParts: snapshot.completedParts,
							totalParts: snapshot.totalParts,
							downloadedBytes: min(baseBytes + bytes, totalDownload),
							totalDownloadBytes: totalDownload,
							extractedEntries: snapshot.extractedEntries,
							totalEntries: snapshot.totalEntries
						))
				}
				state.completed.insert(index)
				try Self.saveState(state, to: stateFile)
			}
			try await extractReady()
			try deleteFinished()
			emit()
		}

		let remaining = entries.count - state.extracted.count
		guard remaining == 0 else {
			throw EndfieldInstallError.invalidArchive("\(remaining) entries were not extracted")
		}
		do {
			let items = try FileManager.default.contentsOfDirectory(
				atPath: downloadsDirectory.path)
			if items.isEmpty {
				try FileManager.default.removeItem(at: downloadsDirectory)
			}
		} catch {
			log?.warning(.install, "endfield-downloads-cleanup-failed", error: error)
		}
	}
}
