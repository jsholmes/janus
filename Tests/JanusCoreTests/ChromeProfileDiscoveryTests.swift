import Foundation
import JanusCore
import XCTest

final class ChromeProfileDiscoveryTests: XCTestCase {
    func testParsesLocalStateProfilesAndSkipsEphemeral() throws {
        let json = """
        {
          "profile": {
            "last_used": "Profile 2",
            "info_cache": {
              "Default": {
                "name": "Personal",
                "gaia_name": "Alex Rivera",
                "user_name": "alex@gmail.com",
                "profile_highlight_color": -15391981,
                "is_ephemeral": false,
                "active_time": 1000.0
              },
              "Profile 2": {
                "name": "Work",
                "gaia_name": "Alex Rivera",
                "user_name": "alex@acme.dev",
                "profile_highlight_color": -13952472,
                "is_ephemeral": false,
                "active_time": 2000.0
              },
              "Guest Profile": {
                "name": "Guest",
                "is_ephemeral": true
              },
              "Profile 9": {
                "name": "HiddenSystem",
                "is_omitted_from_profile_list": true
              }
            }
          }
        }
        """

        let discovery = ChromeProfileDiscovery()
        let profiles = discovery.parseLocalState(
            data: Data(json.utf8),
            channel: .stable,
            channelDirectoryURL: nil,
            verifyDirectoriesExist: false
        )

        XCTAssertEqual(profiles.count, 2)
        // Last used profile sorts first by default
        XCTAssertEqual(profiles[0].directoryName, "Profile 2")
        XCTAssertEqual(profiles[0].displayName, "Work")
        XCTAssertEqual(profiles[0].email, "alex@acme.dev")
        XCTAssertTrue(profiles[0].isLastUsed)

        XCTAssertEqual(profiles[1].directoryName, "Default")
        XCTAssertEqual(profiles[1].displayName, "Personal")
        XCTAssertFalse(profiles[1].isLastUsed)

        // Verify signed ARGB decoding (-15391981 == 0xFF152313)
        let color = try XCTUnwrap(profiles[1].accentColor)
        XCTAssertEqual(color.red, Double(0x15) / 255.0, accuracy: 0.001)
        XCTAssertEqual(color.green, Double(0x23) / 255.0, accuracy: 0.001)
        XCTAssertEqual(color.blue, Double(0x13) / 255.0, accuracy: 0.001)
    }

    func testRespectsCustomProfileOrdering() {
        let p1 = ChromeProfile(directoryName: "Default", displayName: "Alpha", isLastUsed: true)
        let p2 = ChromeProfile(directoryName: "Profile 2", displayName: "Beta", isLastUsed: false)
        let p3 = ChromeProfile(directoryName: "Profile 3", displayName: "Gamma", isLastUsed: false)

        let discovery = ChromeProfileDiscovery()
        let sorted = discovery.sortProfiles([p1, p2, p3], preferredOrder: [p3.id, p1.id])

        XCTAssertEqual(sorted.map(\.directoryName), ["Profile 3", "Default", "Profile 2"])
    }

    func testDiscoversAvatarImageOnDisk() throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let chromeDir = tempDir.appendingPathComponent("Google/Chrome", isDirectory: true)
        let defaultProfileDir = chromeDir.appendingPathComponent("Default", isDirectory: true)
        try FileManager.default.createDirectory(at: defaultProfileDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let avatarFile = defaultProfileDir.appendingPathComponent("Google Profile Picture.png")
        try Data([0x89, 0x50, 0x4E, 0x47]).write(to: avatarFile)

        let localState = """
        {
          "profile": {
            "last_used": "Default",
            "info_cache": {
              "Default": {
                "name": "John",
                "user_name": "john@example.com",
                "gaia_picture_file_name": "Google Profile Picture.png"
              },
              "Deleted Profile": {
                "name": "Ghost"
              }
            }
          }
        }
        """
        try Data(localState.utf8).write(to: chromeDir.appendingPathComponent("Local State"))

        let discovery = ChromeProfileDiscovery(applicationSupportURL: tempDir)
        let profiles = discovery.discoverProfiles(channels: [.stable])

        XCTAssertEqual(profiles.count, 1)
        XCTAssertEqual(profiles[0].avatarPath, avatarFile.path)
    }
}
