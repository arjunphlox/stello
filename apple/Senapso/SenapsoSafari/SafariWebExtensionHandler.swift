import Foundation
import SafariServices

/// Senapso Safari extension: answers the extension's messages by reading (and, for Senapso web
/// in Safari, writing) the person's added folders. Each message names a route:
/// - "direct": this extension reads the folder itself, from the plain bookmarks the
///   Senapso app leaves in the shared App Group defaults.
/// - "relay": the request goes to the running Senapso app over its local message port.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    static let groupID = AppIdentity.appGroup
    static let portName = groupID + ".safari-bridge"
    static let bookmarksKey = "senapso.safariBridge.bookmarks"

    func beginRequest(with context: NSExtensionContext) {
        let item = context.inputItems.first as? NSExtensionItem
        let message = item?.userInfo?[SFExtensionMessageKey] as? [String: Any] ?? [:]
        let route = message["route"] as? String ?? "relay"
        let started = Date()
        var reply: [String: Any]
        switch message["cmd"] as? String {
        case "canvases", "save", "status":
            reply = SafariSaves.answer(message)
        default:
            switch route {
            case "direct": reply = Self.direct(message)
            case "relay": reply = Self.relay(message)
            default: reply = Self.auto(message)
            }
            if reply["route"] == nil { reply["route"] = route }
        }
        reply["totalMs"] = Int(Date().timeIntervalSince(started) * 1000)

        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    /// Senapso web's route: the extension reads and writes the folder itself. On a Mac, when
    /// the extension may not do that (no folders shared, or a write refused), the running
    /// app is asked instead.
    static func auto(_ message: [String: Any]) -> [String: Any] {
        var reply = direct(message)
        reply["route"] = "direct"
        #if os(macOS)
        let noFolders = (reply["error"] as? String)?.hasPrefix("No folders") == true
        if noFolders || reply["denied"] as? Bool == true {
            var relayed = relay(message)
            if relayed["error"] == nil { relayed["route"] = "relay"; reply = relayed }
        }
        #endif
        return reply
    }

    static func direct(_ message: [String: Any]) -> [String: Any] {
        guard let defaults = UserDefaults(suiteName: groupID) else {
            return ["error": "No App Group defaults"]
        }
        let saved = defaults.array(forKey: bookmarksKey) as? [[String: Any]] ?? []
        if saved.isEmpty {
            let count = defaults.object(forKey: bookmarksKey + ".folderCount") as? Int
            let problems = defaults.stringArray(forKey: bookmarksKey + ".problems") ?? []
            let why = count == nil ? "the app hasn't shared anything yet (open it once)"
                : "the app has \(count!) folder(s) but shared none" + (problems.isEmpty ? "" : ": " + problems.joined(separator: "; "))
            return ["error": "No folders: " + why]
        }
        var resolveErrors: [String] = []
        let roots: [SafariBridgeFiles.Root] = saved.compactMap { entry in
            guard let id = entry["id"] as? String, let name = entry["name"] as? String,
                  let data = entry["bookmark"] as? Data else { return nil }
            var stale = false
            do {
                let url = try URL(resolvingBookmarkData: data, options: [], relativeTo: nil, bookmarkDataIsStale: &stale)
                return SafariBridgeFiles.Root(id: id, name: name, url: url)
            } catch {
                resolveErrors.append("\(name): \(error.localizedDescription)")
                return nil
            }
        }
        var reply = SafariBridgeFiles.answer(message) { id in id == nil ? roots : roots.filter { $0.id == id } }
        if !resolveErrors.isEmpty { reply["resolveErrors"] = resolveErrors }
        return reply
    }

    static func relay(_ message: [String: Any]) -> [String: Any] {
        #if !os(macOS)
        return ["error": "Asking the app is Mac only; iPhone and iPad use the first way"]
        #else
        guard let remote = CFMessagePortCreateRemote(nil, portName as CFString) else {
            return ["error": "Senapso app is not running, or its port is blocked"]
        }
        guard let body = try? JSONSerialization.data(withJSONObject: message) else {
            return ["error": "Bad message"]
        }
        var out: Unmanaged<CFData>?
        let status = CFMessagePortSendRequest(remote, 0, body as CFData, 10, 30,
                                              CFRunLoopMode.defaultMode.rawValue, &out)
        guard status == kCFMessagePortSuccess, let data = out?.takeRetainedValue() as Data? else {
            return ["error": "Relay failed (status \(status))"]
        }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? ["error": "Bad reply"]
        #endif
    }
}
