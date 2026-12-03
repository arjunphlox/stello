import XCTest

/// The View pill and the Settings picture (which holds Folders since Dec 3 2026) must be on
/// screen however Stello opens (Arjun, Dec 3 2026: a launch into a saved view filled the
/// Stello card and hid the top pills on iPhone, PR #192).
/// Run on the iPhone simulator before merging Apple changes to the top bar:
/// `xcodebuild test -scheme StelloUITests -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'`
/// (~2 min with the build). Use a simulator on the SDK's iOS: on iOS 27.0 the widget extension
/// crashes at launch (missing AppIntents symbol) and fails the run.
/// Not part of the Stello scheme, so builds, installs and unit test runs don't include it.
final class TopBarLaunchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Each way Stello can start: Cover (All by time), a saved view, Kind, Free.
    private let starts: [(name: String, args: [String])] = [
        ("Cover", []),
        ("Saved view", ["-stello.canvas.show", "local-test"]),
        ("Kind", ["-stello.canvas.arrange", "kind"]),
        ("Free", ["-stello.canvas.arrange", "free"]),
        // The Stello card filling the window outside Cover (zoomed in on it in Free, or the
        // Dec 3 saved-view launch): the state the old rule hid the pills in.
        ("Free, Stello card open", ["-stello.canvas.arrange", "free", "-uiTestFillStello"]),
        ("Saved view, Stello card open", ["-stello.canvas.show", "local-test", "-uiTestFillStello"]),
    ]

    func testViewPillAndSettingsShowOnEveryStart() {
        for start in starts {
            let app = XCUIApplication()
            app.launchArguments = ["-screenshotCleanStore"] + start.args
            app.launch()
            for id in ["top.view", "bottom.settings"] {
                let pill = app.descendants(matching: .any)[id].firstMatch
                XCTAssertTrue(pill.waitForExistence(timeout: 15), "\(start.name): \(id) missing")
                XCTAssertTrue(pill.isHittable, "\(start.name): \(id) not on screen")
                XCTAssertTrue(app.windows.firstMatch.frame.contains(pill.frame), "\(start.name): \(id) off screen")
            }
            // no terminate: the next launch() replaces this run, and the last one ends with
            // the test (a final terminate cost ~5 minutes of tear-down on Xcode 27.3 beta)
        }
    }
}
