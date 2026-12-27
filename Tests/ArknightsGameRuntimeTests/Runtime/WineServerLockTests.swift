// SPDX-License-Identifier: MPL-2.0

import ArknightsTestSupport
import Darwin
import Foundation
import Testing

@testable import ArknightsGameRuntime

/// `F_GETLK` never reports the caller's own lock, so a child process plays the wineserver.
@Test
func aLockHeldByAnotherProcessMarksThePrefixAsRunning() throws {
	let temporary = try TemporaryDirectory("WineServerLock")
	defer { temporary.remove() }
	var info = stat()
	try #require(stat(temporary.url.path, &info) == 0)
	let serverDirectory = URL(filePath: "/tmp/.wine-\(getuid())").appending(
		path: "server-\(String(info.st_dev, radix: 16))-\(String(info.st_ino, radix: 16))")
	try FileManager.default.createDirectory(
		at: serverDirectory, withIntermediateDirectories: true,
		attributes: [.posixPermissions: 0o700])
	defer { try? FileManager.default.removeItem(at: serverDirectory) }
	let lock = serverDirectory.appending(path: "lock")

	#expect(try !WineServerLock.isHeld(forPrefix: temporary.url))

	// struct flock: l_start, l_len, l_pid, l_type (F_WRLCK = 3), l_whence; F_SETLK = 8.
	let holder = Process()
	holder.executableURL = URL(filePath: "/usr/bin/perl")
	holder.arguments = [
		"-e",
		"""
		open(my $f, '>', $ARGV[0]) or die;
		my $request = pack('q q l s s', 0, 1, 0, 3, 0);
		fcntl($f, 8, $request) or die;
		$| = 1; print "locked"; <STDIN>;
		""",
		lock.path,
	]
	let input = Pipe()
	let output = Pipe()
	holder.standardInput = input
	holder.standardOutput = output
	try holder.run()
	defer {
		input.fileHandleForWriting.closeFile()
		holder.waitUntilExit()
	}
	try #require(try output.fileHandleForReading.read(upToCount: 6) == Data("locked".utf8))

	#expect(try WineServerLock.isHeld(forPrefix: temporary.url))
}
