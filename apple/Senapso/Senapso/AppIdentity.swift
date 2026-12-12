import Foundation

/// Which app this build is: the real **Senapso** (Release builds, the only ones installed
/// from main) or **Senapso Dev** (every Debug build: compile checks, tests, simulator runs,
/// test copies on a device).
///
/// Senapso Dev has its own bundle ID (`com.arjunphlox.Senapso.dev`, extensions under it),
/// its own App Group, its own settings and folder list, and no iCloud: no CloudKit
/// library. A test copy can't touch the real app's folder access or
/// library, which is what broke folder writes on Dec 1 2026.
///
/// The bundle IDs, App Group and display name come from the `SENAPSO_*` build settings in
/// the project; keep the values here in step with them.
nonisolated enum AppIdentity {
    #if DEBUG
    static let isDev = true
    static let appGroup = "group.com.arjunphlox.Senapso.dev"
    /// Widget links. Dev gets its own scheme so a tap never opens the real app.
    static let urlScheme = "senapso-dev"
    #else
    static let isDev = false
    static let appGroup = "group.com.arjunphlox.Senapso"
    static let urlScheme = "senapso"
    #endif

    /// The real library's CloudKit container. Senapso Dev has no iCloud entitlement and
    /// never opens it.
    static let cloudKitContainer = "iCloud.com.arjunphlox.Senapso"

    /// Senapso Dev, a unit-test run or a screenshot run on the sample library: background
    /// work that touches the real library or the Mac (sorting saves, the Safari inbox, the
    /// menu bar drop icon) stays off.
    nonisolated static var isDevOrTestRun: Bool {
        if isDev { return true }
        let info = ProcessInfo.processInfo
        return info.arguments.contains("-screenshotCleanStore")
            || info.environment["XCTestConfigurationFilePath"] != nil
    }
}
