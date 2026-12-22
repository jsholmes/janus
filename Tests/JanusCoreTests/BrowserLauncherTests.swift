import Foundation
import JanusCore
import XCTest

final class BrowserLauncherTests: XCTestCase {
    private let launcher = BrowserLauncher()

    func testBuildsChromeProfileArguments() throws {
        let url = try XCTUnwrap(URL(string: "https://github.com/jsholmes/janus"))
        let plan = launcher.makeLaunchPlan(
            url: url,
            target: .chromeProfile(channel: .stable, directoryName: "Profile 2"),
            incognito: false
        )

        XCTAssertEqual(plan.bundleIdentifier, "com.google.Chrome")
        XCTAssertEqual(plan.arguments, [
            "--profile-directory=Profile 2",
            "https://github.com/jsholmes/janus",
        ])
    }

    func testBuildsChromeIncognitoArguments() throws {
        let url = try XCTUnwrap(URL(string: "https://example.com"))
        let plan = launcher.makeLaunchPlan(
            url: url,
            target: .chromeProfile(channel: .canary, directoryName: "Default"),
            incognito: true
        )

        XCTAssertEqual(plan.bundleIdentifier, "com.google.Chrome.canary")
        XCTAssertEqual(plan.arguments, [
            "--profile-directory=Default",
            "--incognito",
            "https://example.com",
        ])
    }
}
