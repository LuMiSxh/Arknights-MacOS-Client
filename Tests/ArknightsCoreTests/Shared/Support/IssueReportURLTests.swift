// SPDX-License-Identifier: MPL-2.0

import Foundation
import Testing

@testable import ArknightsCore

@Test
func issueReportURLIncludesOnlyApprovedFailureContext() {
	let emptyContext = URLComponents(
		url: IssueReportURL.build(source: .settings),
		resolvingAgainstBaseURL: false
	)!
	#expect(emptyContext.host == "github.com")
	#expect(emptyContext.path == "/LuMiSxh/Arknights-MacOS-Client/issues/new")
	#expect(
		emptyContext.queryItems?.first { $0.name == "template" }?.value == "problem-report.yml")
	#expect(emptyContext.queryItems?.contains { $0.name == "logs" } == false)
	#expect(
		Set(emptyContext.queryItems?.map(\.name) ?? []) == [
			"template", "version", "environment", "source",
		],
		"empty context"
	)

	let failureContext = URLComponents(
		url: IssueReportURL.build(
			code: .remoteContentInvalid,
			context: SupportContext(operation: .repair, region: .japan),
			source: .error
		), resolvingAgainstBaseURL: false)!

	#expect(failureContext.queryItems?.first { $0.name == "code" }?.value == "SV-CNT")
	#expect(failureContext.queryItems?.first { $0.name == "operation" }?.value == "repair")
	#expect(failureContext.queryItems?.first { $0.name == "region" }?.value == "Japan")
	#expect(
		Set(failureContext.queryItems?.map(\.name) ?? []) == [
			"template", "version", "environment", "code", "operation", "region",
			"source",
		],
		"failure context"
	)
}
