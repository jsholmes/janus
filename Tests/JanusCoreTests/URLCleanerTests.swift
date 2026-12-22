import Foundation
import JanusCore
import XCTest

final class URLCleanerTests: XCTestCase {
    private let cleaner = URLCleaner()

    func testStripsCommonTrackingParametersAndPreservesRealParams() throws {
        let input = try XCTUnwrap(URL(string: "https://example.com/article?id=42&utm_source=newsletter&utm_medium=email&fbclid=abc123&page=2"))
        let result = cleaner.clean(input)

        XCTAssertEqual(result.url.absoluteString, "https://example.com/article?id=42&page=2")
        XCTAssertEqual(result.removedParameters, ["utm_source", "utm_medium", "fbclid"])
    }

    func testRemovesQueryStringEntirelyWhenAllParamsAreTrackers() throws {
        let input = try XCTUnwrap(URL(string: "https://github.com/jsholmes/janus?utm_campaign=launch&gclid=xyz"))
        let result = cleaner.clean(input)

        XCTAssertEqual(result.url.absoluteString, "https://github.com/jsholmes/janus")
        XCTAssertEqual(result.removedParameters, ["utm_campaign", "gclid"])
    }

    func testStripsHostSpecificShareParams() throws {
        let yt = try XCTUnwrap(URL(string: "https://youtu.be/dQw4w9WgXcQ?si=sharetoken123&t=43"))
        let ytResult = cleaner.clean(yt)
        XCTAssertEqual(ytResult.url.absoluteString, "https://youtu.be/dQw4w9WgXcQ?t=43")
        XCTAssertEqual(ytResult.removedParameters, ["si"])

        let nonYT = try XCTUnwrap(URL(string: "https://example.com/search?si=keepme"))
        let nonYTResult = cleaner.clean(nonYT)
        XCTAssertEqual(nonYTResult.url.absoluteString, "https://example.com/search?si=keepme")
        XCTAssertTrue(nonYTResult.removedParameters.isEmpty)
    }
}
