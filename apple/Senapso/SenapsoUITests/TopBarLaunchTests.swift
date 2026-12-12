import XCTest

/// The View pill and the Settings picture (which holds Folders since Dec 3 2026) must be on
/// screen however Senapso opens (Arjun, Dec 3 2026: a launch into a saved view filled the
/// Senapso card and hid the top pills on iPhone, PR #192).
/// Run on the iPhone simulator before merging Apple changes to the top bar:
/// `xcodebuild test -scheme SenapsoUITests -destination 'platform=iOS Simulator,name=iPhone 18 Pro,OS=27.3'`
/// (~2 min with the build). Use a simulator on the SDK's iOS: on iOS 27.0 the widget extension
/// crashes at launch (missing AppIntents symbol) and fails the run.
/// Not part of the Senapso scheme, so builds, installs and unit test runs don't include it.
final class TopBarLaunchTests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    /// Each way Senapso can start: Cover (All by time), a saved view, Kind, Free.
    private let starts: [(name: String, args: [String])] = [
        ("Cover", []),
        ("Saved view", ["-senapso.canvas.show", "local-test"]),
        ("Kind", ["-senapso.canvas.arrange", "kind"]),
        ("Free", ["-senapso.canvas.arrange", "free"]),
        // The Senapso card filling the window outside Cover (zoomed in on it in Free, or the
        // Dec 3 saved-view launch): the state the old rule hid the pills in.
        ("Free, Senapso card open", ["-senapso.canvas.arrange", "free", "-uiTestFillSenapso"]),
        ("Saved view, Senapso card open", ["-senapso.canvas.show", "local-test", "-uiTestFillSenapso"]),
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

    /// Tapping the picture shows Settings with its Folders section (Dec 5 2026: on iPad the
    /// Settings card drew blank, so a new device couldn't reach Allow access). Run on an iPad
    /// simulator too: iPad opens Settings as a card over the bottom bar, iPhone as a sheet.
    func testSettingsShowsFolders() {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshotCleanStore"]
        app.launch()
        let picture = app.descendants(matching: .any)["bottom.settings"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 15), "Settings picture missing")
        picture.tap()
        let addFolder = app.buttons["Add folder…"].firstMatch
        XCTAssertTrue(addFolder.waitForExistence(timeout: 5), "Settings shows no Folders section")
        // The card animates in: wait for the button to settle on screen.
        let onScreen = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: addFolder)
        wait(for: [onScreen], timeout: 5)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
    }
}
