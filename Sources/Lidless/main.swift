// Lidless: keeps a Mac awake, even with the lid closed, from the menu bar.
//
// How it works: macOS has a built-in power setting, `pmset disablesleep`,
// that stops the machine from sleeping (lid closed included). Lidless turns
// that setting on while "Always On" is ticked and turns it back off when it
// is unticked, paused, or the app quits. The installer adds a narrow sudoers
// rule so this one command runs without a password prompt.

import AppKit
import IOKit.ps

/// Below this battery percentage (while unplugged) Lidless lets the Mac sleep.
let lowBatteryCutoff = 15

enum PauseReason {
    case lowBattery
    case heat
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private let defaultsKey = "alwaysOn"

    /// What the person asked for with the toggle. On by default.
    private var wanted = true
    /// Why Lidless is temporarily letting the Mac sleep, if it is.
    private var pause: PauseReason?
    /// Whether sleep is actually switched off right now.
    private var holding = false
    /// When the current awake stretch started.
    private var since: Date?
    /// True when the pmset command could not be run (installer not completed).
    private var setupProblem = false

    private var activity: NSObjectProtocol?
    private var timer: Timer?
    private var signalSources: [DispatchSourceSignal] = []

    // MARK: Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let saved = UserDefaults.standard.object(forKey: defaultsKey) as? Bool {
            wanted = saved
        }

        menu.delegate = self
        statusItem.menu = menu

        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(refresh),
                           name: ProcessInfo.thermalStateDidChangeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(refresh),
            name: NSWorkspace.didWakeNotification, object: nil)

        let tick = Timer(timeInterval: 20, target: self, selector: #selector(refresh),
                         userInfo: nil, repeats: true)
        RunLoop.main.add(tick, forMode: .common)
        timer = tick

        installSignalHandlers()
        refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Always hand the Mac back in its normal state.
        if holding {
            setSleepDisabled(false)
        }
    }

    /// Quit cleanly (restoring sleep) when the system asks the app to stop.
    private func installSignalHandlers() {
        for sig in [SIGTERM, SIGINT] {
            signal(sig, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
            source.setEventHandler {
                NSApp.terminate(nil)
            }
            source.resume()
            signalSources.append(source)
        }
    }

    // MARK: Deciding and applying

    @objc private func refresh() {
        var reason: PauseReason?
        let thermal = ProcessInfo.processInfo.thermalState
        if thermal == .serious || thermal == .critical {
            reason = .heat
        } else if let battery = batteryState(), battery.onBattery,
                  battery.percent <= lowBatteryCutoff {
            reason = .lowBattery
        }
        pause = reason

        let shouldHold = wanted && reason == nil
        if shouldHold != holding {
            setSleepDisabled(shouldHold)
        }
        render()
    }

    private func setSleepDisabled(_ on: Bool) {
        let ok = run("/usr/bin/sudo", ["-n", "/usr/bin/pmset", "-a", "disablesleep", on ? "1" : "0"])
        setupProblem = !ok
        guard ok else { return }

        holding = on
        if on {
            since = Date()
            if activity == nil {
                activity = ProcessInfo.processInfo.beginActivity(
                    options: [.idleSystemSleepDisabled],
                    reason: "Lidless is keeping this Mac awake")
            }
        } else {
            since = nil
            if let current = activity {
                ProcessInfo.processInfo.endActivity(current)
                activity = nil
            }
        }
    }

    private func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return false
        }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// Battery level and whether the Mac is running on battery. Nil on desktops.
    private func batteryState() -> (percent: Int, onBattery: Bool)? {
        guard let blobRef = IOPSCopyPowerSourcesInfo() else { return nil }
        let blob = blobRef.takeRetainedValue()
        guard let listRef = IOPSCopyPowerSourcesList(blob) else { return nil }
        let list = listRef.takeRetainedValue() as [AnyObject]

        for source in list {
            guard let descriptionRef = IOPSGetPowerSourceDescription(blob, source) else { continue }
            let dictionary = descriptionRef.takeUnretainedValue() as NSDictionary
            guard let info = dictionary as? [String: Any],
                  (info[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType,
                  let current = info[kIOPSCurrentCapacityKey] as? Int,
                  let capacity = info[kIOPSMaxCapacityKey] as? Int,
                  capacity > 0 else { continue }
            let state = info[kIOPSPowerSourceStateKey] as? String
            return (current * 100 / capacity, state == kIOPSBatteryPowerValue)
        }
        return nil
    }

    // MARK: Menu bar

    private func render() {
        guard let button = statusItem.button else { return }

        let symbol: String
        let title: String
        if setupProblem {
            symbol = "exclamationmark.triangle"
            title = "Setup needed"
        } else if holding, let start = since {
            symbol = "bolt.fill"
            title = duration(since: start)
        } else if wanted, pause != nil {
            symbol = "pause.circle"
            title = "Paused"
        } else {
            symbol = "moon.zzz"
            title = "Off"
        }

        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Lidless")
        image?.isTemplate = true
        button.image = image
        button.imagePosition = .imageLeading
        button.title = image == nil ? "Lidless \(title)" : " \(title)"
        button.toolTip = statusLine()
    }

    private func statusLine() -> String {
        if setupProblem {
            return "Setup needed: run ./install.sh again"
        }
        if holding, let start = since {
            return "Awake for \(duration(since: start)), lid closed included"
        }
        if wanted, let reason = pause {
            switch reason {
            case .lowBattery:
                return "Paused: battery at or below \(lowBatteryCutoff)%. Resumes when charging."
            case .heat:
                return "Paused: this Mac is running hot. Resumes when it cools."
            }
        }
        return "Off: this Mac sleeps normally"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        refresh()
        menu.removeAllItems()

        let status = NSMenuItem(title: statusLine(), action: nil, keyEquivalent: "")
        status.isEnabled = false
        menu.addItem(status)

        let uptime = NSMenuItem(
            title: "Mac running since restart: \(format(seconds: ProcessInfo.processInfo.systemUptime))",
            action: nil, keyEquivalent: "")
        uptime.isEnabled = false
        menu.addItem(uptime)

        menu.addItem(.separator())

        let toggle = NSMenuItem(title: "Always On", action: #selector(toggleAlwaysOn), keyEquivalent: "")
        toggle.target = self
        toggle.state = wanted ? .on : .off
        menu.addItem(toggle)

        let cutoff = NSMenuItem(
            title: "Pauses itself at \(lowBatteryCutoff)% battery or when hot",
            action: nil, keyEquivalent: "")
        cutoff.isEnabled = false
        menu.addItem(cutoff)

        menu.addItem(.separator())

        let quit = NSMenuItem(title: "Quit Lidless (normal sleep returns)",
                              action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    @objc private func toggleAlwaysOn() {
        wanted.toggle()
        UserDefaults.standard.set(wanted, forKey: defaultsKey)
        refresh()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }

    // MARK: Formatting

    private func duration(since start: Date) -> String {
        return format(seconds: Date().timeIntervalSince(start))
    }

    private func format(seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(minutes)m" }
        return "\(minutes)m"
    }
}

// Only one copy should ever run.
if let bundleID = Bundle.main.bundleIdentifier,
   NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
