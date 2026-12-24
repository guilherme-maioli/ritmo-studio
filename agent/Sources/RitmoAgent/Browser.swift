import AppKit
import CoreServices
import RitmoCore

/// Asks Chrome or Safari which website is in front. Only the site name leaves this class.
/// Needs the macOS permission "Automation"; without it, only the browser's name is recorded.
/// Main thread only, except for the permission question.
final class BrowserReader {
    private enum Access {
        case unknown, asking, allowed
        case denied(checkAgainAt: Date)
    }

    /// The window is pinned by its id, so switching windows halfway cannot reveal an Incognito address.
    private static let sources = [
        "com.google.Chrome": """
            if application id "com.google.Chrome" is running then
              with timeout of 2 seconds
                tell application id "com.google.Chrome"
                  if (count of windows) is 0 then return ""
                  set windowId to id of front window
                  if mode of window id windowId is not "normal" then return ""
                  return URL of active tab of window id windowId
                end tell
              end timeout
            end if
            return ""
            """,
        "com.apple.Safari": """
            if application id "com.apple.Safari" is running then
              with timeout of 2 seconds
                tell application id "com.apple.Safari"
                  if (count of windows) is 0 then return ""
                  return URL of current tab of front window
                end tell
              end timeout
            end if
            return ""
            """,
    ]
    private static let notPermitted = -1743 // errAEEventNotPermitted
    private static let timedOut = -1712 // errAETimeout

    private var access: [String: Access] = [:]
    private var scripts: [String: NSAppleScript] = [:]
    private var skipUntil = Date.distantPast

    var isDenied: Bool {
        access.values.contains { if case .denied = $0 { return true } else { return false } }
    }

    /// The site in front, or nil when it is unknown, private or not permitted.
    func site(of bundleId: String) -> String? {
        guard let source = Self.sources[bundleId], Date() >= skipUntil else { return nil }
        switch access[bundleId] ?? .unknown {
        case .asking: return nil
        case .unknown: ask(bundleId); return nil
        case .denied(let checkAgainAt):
            if Date() >= checkAgainAt { ask(bundleId) }
            return nil
        case .allowed: break
        }

        if scripts[bundleId] == nil { scripts[bundleId] = NSAppleScript(source: source) }
        var error: NSDictionary?
        let result = scripts[bundleId]?.executeAndReturnError(&error)
        if let error {
            let code = error[NSAppleScript.errorNumber] as? Int
            if code == Self.notPermitted { access[bundleId] = .denied(checkAgainAt: Date().addingTimeInterval(300)) }
            if code == Self.timedOut { skipUntil = Date().addingTimeInterval(60) } // busy browser: leave it alone
            return nil
        }
        return result?.stringValue.flatMap(Site.name(fromAddress:))
    }

    /// macOS shows its question the first time only. The call waits for the answer, so it must not
    /// run on the main thread.
    private func ask(_ bundleId: String) {
        access[bundleId] = .asking
        DispatchQueue.global(qos: .utility).async {
            let target = NSAppleEventDescriptor(bundleIdentifier: bundleId)
            let status = withExtendedLifetime(target) {
                AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, true)
            }
            DispatchQueue.main.async { [weak self] in
                switch Int(status) {
                case 0: self?.access[bundleId] = .allowed
                case Self.notPermitted: self?.access[bundleId] = .denied(checkAgainAt: Date().addingTimeInterval(300))
                default: self?.access[bundleId] = .unknown // for example, the browser has just quit
                }
            }
        }
    }
}
