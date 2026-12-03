import XCTest

/// Folders and the View pill must be on screen however Stello opens (Arjun, Dec 3 2026:
/// a launch into a saved view filled the Stello card and hid both on iPhone, PR #192).
/// Run on the iPhone simulator before merging Apple changes to the top bar:
/// `xcodebuild test -scheme StelloUITests -destination 'platform=iOS Simulator,name=iPhone 17 Pro'`.
/// Not part of the Stello scheme, so builds, installs and unit test runs don't include it.
final class TopBarLaunchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Each way Stello can start: Cover (All by time), a saved view, Kind, Free.
    private let starts: [(name: String, args: [String])] = [
        ("Cover", []),
        ("Saved view", ["-stello.canvas.show", "local-test"]),
        ("Kind", ["-stello.canvas.arrange", "kind"]),
        ("Free", ["-stello.canvas.arrange", "free"]),
    ]

    func testFoldersAndViewPillShowOnEveryStart() {
        for start in starts {
            let app = XCUIApplication()
            app.launchArguments = ["-screenshotCleanStore"] + start.args
            app.launch()
            for id in ["top.folders", "top.view"] {
                let pill = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(pill.waitForExistence(timeout: 15), "\(start.name): \(id) missing")
                XCTAssertTrue(pill.isHittable, "\(start.name): \(id) not on screen")
                XCTAssertTrue(app.windows.firstMatch.frame.contains(pill.frame), "\(start.name): \(id) off screen")
            }
            app.terminate()
        }
    }
}
