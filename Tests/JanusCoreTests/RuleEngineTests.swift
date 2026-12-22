import Foundation
import JanusCore
import XCTest

final class RuleEngineTests: XCTestCase {
    private let engine = RuleEngine()
    private let workTarget = RouteTarget.chromeProfile(channel: .stable, directoryName: "Profile 2")
    private let personalTarget = RouteTarget.chromeProfile(channel: .stable, directoryName: "Default")

    func testDomainAndSubdomainMatching() throws {
        let rule = RoutingRule(urlPattern: "acme.dev", target: workTarget)

        XCTAssertTrue(engine.matches(rule: rule, url: try XCTUnwrap(URL(string: "https://acme.dev/docs")), sourceAppBundleID: nil))
        XCTAssertTrue(engine.matches(rule: rule, url: try XCTUnwrap(URL(string: "https://www.acme.dev/docs")), sourceAppBundleID: nil))
        XCTAssertTrue(engine.matches(rule: rule, url: try XCTUnwrap(URL(string: "https://jira.acme.dev/browse/ENG-1")), sourceAppBundleID: nil))
        XCTAssertFalse(engine.matches(rule: rule, url: try XCTUnwrap(URL(string: "https://notacme.dev/")), sourceAppBundleID: nil))
    }

    func testPathWildcardAndRegexMatching() throws {
        let pathRule = RoutingRule(urlPattern: "github.com/my-org/*", target: workTarget)
        XCTAssertTrue(engine.matches(rule: pathRule, url: try XCTUnwrap(URL(string: "https://github.com/my-org/repo/pull/1")), sourceAppBundleID: nil))
        XCTAssertFalse(engine.matches(rule: pathRule, url: try XCTUnwrap(URL(string: "https://github.com/other/repo")), sourceAppBundleID: nil))

        let regexRule = RoutingRule(urlPattern: "/^https:\\/\\/linear\\.app\\/acme\\//", target: workTarget)
        XCTAssertTrue(engine.matches(rule: regexRule, url: try XCTUnwrap(URL(string: "https://linear.app/acme/issue/123")), sourceAppBundleID: nil))
        XCTAssertFalse(engine.matches(rule: regexRule, url: try XCTUnwrap(URL(string: "https://linear.app/personal/issue/1")), sourceAppBundleID: nil))
    }

    func testSourceAppFiltering() throws {
        let slackRule = RoutingRule(
            urlPattern: "",
            sourceAppBundleID: "com.tinyspeck.slackmacgap",
            target: workTarget
        )

        let url = try XCTUnwrap(URL(string: "https://docs.google.com/document/d/123"))
        XCTAssertTrue(engine.matches(rule: slackRule, url: url, sourceAppBundleID: "com.tinyspeck.slackmacgap"))
        XCTAssertFalse(engine.matches(rule: slackRule, url: url, sourceAppBundleID: "com.apple.mail"))
        XCTAssertFalse(engine.matches(rule: slackRule, url: url, sourceAppBundleID: nil))
    }

    func testDecisionPrecedenceAndForcePrompt() throws {
        let rule = RoutingRule(urlPattern: "acme.dev", target: workTarget, openInIncognito: true)
        var settings = JanusSettings(
            routingBehavior: .rulesThenAsk,
            defaultTarget: personalTarget,
            rules: [rule]
        )

        let workURL = try XCTUnwrap(URL(string: "https://app.acme.dev"))
        let otherURL = try XCTUnwrap(URL(string: "https://news.ycombinator.com"))

        // Matching rule opens directly
        XCTAssertEqual(
            engine.decide(url: workURL, sourceAppBundleID: nil, settings: settings),
            .open(target: workTarget, incognito: true, matchedRule: rule)
        )

        // Force prompt (Option held) overrides rule and temporary override
        XCTAssertEqual(
            engine.decide(
                url: workURL,
                sourceAppBundleID: nil,
                settings: settings,
                forcePrompt: true,
                temporaryOverride: personalTarget
            ),
            .prompt
        )

        // Unmatched link asks in rulesThenAsk mode
        XCTAssertEqual(
            engine.decide(url: otherURL, sourceAppBundleID: nil, settings: settings),
            .prompt
        )

        // Always ask ignores rules
        settings.routingBehavior = .alwaysAsk
        XCTAssertEqual(
            engine.decide(url: workURL, sourceAppBundleID: nil, settings: settings),
            .prompt
        )

        // Temporary override takes precedence when not forcePrompt
        XCTAssertEqual(
            engine.decide(
                url: otherURL,
                sourceAppBundleID: nil,
                settings: settings,
                temporaryOverride: personalTarget
            ),
            .open(target: personalTarget, incognito: false, matchedRule: nil)
        )
    }
}
