import AppKit
import RitmoCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let recorder: Recorder
    private let uploader: Uploader?
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    private var uploadTimer: Timer?
    private var isUploading = false
    private var lastSync: Date?
    private var problem: String?
    private var terminateSignal: DispatchSourceSignal?

    init(store: SegmentStore) {
        recorder = Recorder(store: store)
        if let server = Files.server(), let token = Files.token() {
            uploader = Uploader(store: store, transport: SupabaseTransport(
                url: server.url, publicKey: server.publicKey, token: token, version: version))
        } else {
            uploader = nil
            problem = "Not set up: run install.sh again"
        }
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let image = NSImage(systemSymbolName: "clock", accessibilityDescription: "Ritmo is recording work activity")
        image?.isTemplate = true
        statusItem.button?.image = image
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        // launchd stops the agent with SIGTERM, which AppKit would not turn into a clean exit.
        signal(SIGTERM, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { NSApp.terminate(nil) } }
        source.resume()
        terminateSignal = source

        recorder.onWake = { [weak self] in self?.scheduleUpload(after: 20) } // give Wi-Fi time to return
        recorder.start()
        scheduleUpload(after: 5)
    }

    func applicationWillTerminate(_ notification: Notification) { recorder.finish() }

    // MARK: Uploading

    private func scheduleUpload(after delay: TimeInterval) {
        uploadTimer?.invalidate()
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.upload() }
        }
        timer.tolerance = delay / 10
        RunLoop.main.add(timer, forMode: .common)
        uploadTimer = timer
    }

    private func upload() {
        guard let uploader, !isUploading else { return }
        isUploading = true
        Task { @MainActor in
            let result = await uploader.run()
            self.isUploading = false
            switch result.outcome {
            case .synced:
                self.lastSync = Date()
                self.problem = nil
            case .offline: self.problem = "Offline: saved on this Mac, will retry"
            case .unauthorized: self.problem = "This Mac is not authorized: contact the admin"
            }
            self.scheduleUpload(after: result.nextDelay)
        }
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let minutes = Int(recorder.activeSecondsToday() / 60)
        add(menu, recorder.isPaused ? "Ritmo: paused" : "Ritmo: recording")
        add(menu, "Active today: \(minutes / 60)h \(minutes % 60)m")
        add(menu, "Last sync: " + (lastSync.map { DateFormatter.localizedString(from: $0, dateStyle: .none, timeStyle: .short) } ?? "not yet"))
        if let problem { add(menu, problem) }
        if recorder.isWebsiteAccessDenied {
            add(menu, "Website names off: see System Settings > Privacy & Security > Automation")
        }
        menu.addItem(.separator())
        let about = NSMenuItem(title: "What is recorded…", action: #selector(showWhatIsRecorded), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        add(menu, "Version \(version)")
    }

    private func add(_ menu: NSMenu, _ title: String) {
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.isEnabled = false
        menu.addItem(item)
    }

    @objc private func showWhatIsRecorded() {
        let alert = NSAlert()
        alert.messageText = "What Ritmo records"
        alert.informativeText = """
            Recorded: the name of the app in front, the name of the website in front in Chrome and \
            Safari (such as web.whatsapp.com), whether you are active, idle or the editor is \
            processing, the start and end times, how long the display is on, and how long the mouse or pen \
            is moving. The studio admin can see this.

            Never recorded: full web addresses, page titles, searches, messages, other open tabs, file names, what you type, what is on your \
            screen, where the pointer goes, or what you click.

            Chrome Incognito windows are recorded only as Google Chrome. Safari private windows cannot be \
            told apart, so their website names are recorded.

            Nothing is recorded while the Mac is asleep, locked or logged out.
            """
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}

try? FileManager.default.createDirectory(at: Files.support, withIntermediateDirectories: true,
                                         attributes: [.posixPermissions: 0o700])
guard Files.acquireLock() else { exit(0) } // already running; launchd does not restart a clean exit

let store: SQLiteStore
do {
    store = try SQLiteStore(path: Files.queue.path)
} catch {
    NSLog("Ritmo: cannot open its queue: \(error)")
    exit(1) // launchd tries again in 30 seconds
}

// Keeps App Nap from stretching the sampling timer. The Mac can still sleep normally.
let activity = ProcessInfo.processInfo.beginActivity(
    options: .userInitiatedAllowingIdleSystemSleep, reason: "Recording work activity")

let app = NSApplication.shared
let delegate = AppDelegate(store: store)
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
withExtendedLifetime(activity) {}
