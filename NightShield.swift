import Cocoa
import SwiftUI
import CoreGraphics
import Carbon
import IOKit.pwr_mgt
import IOKit.ps

// MARK: - Presets & Keep Awake Modes
enum PresetProfile: String, CaseIterable {
    case soft
    case study
    case evening
    case night
    
    var name: String {
        switch self {
        case .soft: return "Soft"
        case .study: return "Study"
        case .evening: return "Evening"
        case .night: return "Night"
        }
    }
    
    /// The temperature is computed from the warmth the preset applies, so the label always matches the slider readout.
    var title: String {
        "\(name) (\(KelvinColorMath.rgbMultipliers(forWarmth: warmth, dimming: dimming).kelvin)K)"
    }
    
    var warmth: Double {
        switch self {
        case .soft: return 0.35
        case .study: return 0.58
        case .evening: return 0.72
        case .night: return 0.86
        }
    }
    
    var dimming: Double {
        switch self {
        case .soft: return 0.0
        case .study: return 0.0
        case .evening: return 0.05
        case .night: return 0.12
        }
    }
}

enum KeepAwakeMode: String, CaseIterable, Identifiable {
    case off
    case caffeine
    case closedLid
    
    var id: String { rawValue }
    
    var shortTitle: String {
        switch self {
        case .off: return "Off"
        case .caffeine: return "Caffeine"
        case .closedLid: return "Lid Closed"
        }
    }
    
    var explanation: String {
        switch self {
        case .off: return "Your Mac sleeps normally"
        case .caffeine: return "Keeps the screen and Mac awake while the lid is open"
        case .closedLid: return "Keeps your Mac running even with the lid closed"
        }
    }
    
    var symbolName: String {
        switch self {
        case .off: return "powersleep"
        case .caffeine: return "cup.and.saucer.fill"
        case .closedLid: return "bolt.fill"
        }
    }
    
    /// The thin version used in the window.
    var lineSymbol: String {
        switch self {
        case .off: return "moon"
        case .caffeine: return "cup.and.saucer"
        case .closedLid: return "bolt"
        }
    }
}

// MARK: - Exact Planckian Kelvin Color Math 
// Kelvin to RGB approximation adapted from PhotoDemon, Copyright (c) 2012, Tanner Helland, BSD license (see THIRD-PARTY-NOTICES.md):
// https://tannerhelland.com/2012/09/18/convert-temperature-rgb-algorithm-code.html
struct KelvinColorMath {
    /// Converts warmth (0.0 = 6500K, 1.0 = 2100K) and dimming (0.0 = 100% brightness, 0.45 = 55% brightness)
    /// into hardware RGB Gamma table multipliers.
    /// SAFETY GUARANTEE: Multipliers are strictly clamped between 0.32 and 1.0 so the screen can NEVER go black or white!
    static func rgbMultipliers(forWarmth warmth: Double, dimming: Double) -> (r: Float, g: Float, b: Float, kelvin: Int) {
        let clampedWarmth = min(max(warmth, 0.0), 1.0)
        let clampedDim = min(max(dimming, 0.0), 0.45)
        
        // 6500K down to 2100K
        let kelvin = 6500.0 - (clampedWarmth * 4400.0)
        let temp = kelvin / 100.0
        
        let r: Double = 1.0
        
        var g: Double
        if temp <= 66.0 {
            g = 0.39008157876901960784 * log(temp) - 0.63184144378862745098
        } else {
            g = 1.0
        }
        
        var b: Double
        if temp >= 66.0 {
            b = 1.0
        } else if temp <= 19.0 {
            b = 0.0
        } else {
            b = 0.54320678911019607843 * log(temp - 10.0) - 1.19625408914
        }
        
        let blend = min(1.0, clampedWarmth * 1.15)
        let finalG = (1.0 * (1.0 - blend)) + (min(max(g, 0.0), 1.0) * blend)
        let finalB = (1.0 * (1.0 - blend)) + (min(max(b, 0.0), 1.0) * blend)
        
        let brightness = 1.0 - clampedDim
        let kRounded = Int((kelvin / 50.0).rounded() * 50.0)
        
        return (
            r: Float(min(max(r * brightness, 0.45), 1.0)),
            g: Float(min(max(finalG * brightness, 0.32), 1.0)),
            b: Float(min(max(finalB * brightness, 0.05), 1.0)),
            kelvin: kRounded
        )
    }
}

// MARK: - LaunchAtLogin Manager
struct LaunchAtLoginManager {
    private static var plistURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/LaunchAgents/com.moisey.NightShield.plist")
    }
    
    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }
    
    /// Repoints the login item at this copy if it still launches another one (e.g. an older version in ~/Applications).
    /// Only runs from an Applications folder, so a build started from elsewhere never takes over the login item.
    static func repairPathIfNeeded() {
        guard isEnabled,
              let current = Bundle.main.executablePath,
              Bundle.main.bundleURL.deletingLastPathComponent().lastPathComponent == "Applications",
              let data = try? Data(contentsOf: plistURL),
              let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              (plist["ProgramArguments"] as? [String])?.first != current
        else { return }
        setEnabled(true)
    }
    
    static func setEnabled(_ enabled: Bool) {
        let fm = FileManager.default
        if enabled {
            let executablePath = Bundle.main.executablePath ?? "/Applications/NightShield.app/Contents/MacOS/NightShield"
            let launchAgentsDir = plistURL.deletingLastPathComponent()
            try? fm.createDirectory(at: launchAgentsDir, withIntermediateDirectories: true)
            
            let plistContent: [String: Any] = [
                "Label": "com.moisey.NightShield",
                "ProgramArguments": [executablePath],
                "RunAtLoad": true,
                "KeepAlive": false,
                "ProcessType": "Interactive"
            ]
            let data = try? PropertyListSerialization.data(fromPropertyList: plistContent, format: .xml, options: 0)
            try? data?.write(to: plistURL, options: .atomic)
        } else {
            try? fm.removeItem(at: plistURL)
        }
    }
}

// MARK: - Lid Closed Permission
/// Lid Closed is a system sleep setting that only root may change. The first time it is used, macOS asks for the password and one
/// sudo rule is saved. The rule lets this user run exactly two commands without a password: the setting on, and the setting off.
enum LidAccess {
    static let rulePath = "/etc/sudoers.d/nightshield"
    static let pmset = "/usr/bin/pmset"
    static let sudo = "/usr/bin/sudo"
    
    static var isInstalled: Bool { FileManager.default.fileExists(atPath: rulePath) }
    
    static func rule(uid: uid_t = getuid()) -> String {
        "#\(uid) ALL=(root) NOPASSWD: \(pmset) -a disablesleep 0, \(pmset) -a disablesleep 1"
    }
    
    /// The rule is checked by visudo before it is put in place, because a broken file there would affect sudo itself.
    /// sudo ignores names with a dot, so the temporary file is never in effect.
    static func installCommand(rulePath: String = rulePath, owner: String = "root:wheel") -> String {
        """
        set -e
        dir=$(dirname "\(rulePath)")
        [ -d "$dir" ] || mkdir -m 755 "$dir"
        tmp=$(mktemp "$dir/.nightshield.XXXXXX")
        trap 'rm -f "$tmp"' EXIT
        echo '\(rule())' > "$tmp"
        /usr/sbin/visudo -cf "$tmp" > /dev/null
        chown \(owner) "$tmp"
        chmod 440 "$tmp"
        mv -f "$tmp" "\(rulePath)"
        """
    }
    
    /// Changes the setting without a password; if there is no permission yet, asks for it once and tries again.
    static func setSleepDisabled(_ disable: Bool) -> Bool {
        change(disable) || (install() && change(disable))
    }
    
    static func install() -> Bool {
        runAsAdministrator(installCommand(), prompt: "NightShield needs your password once, to turn Lid Closed on and off from now on.")
    }
    
    static func remove() -> Bool {
        runAsAdministrator("rm -f \"\(rulePath)\"", prompt: "NightShield wants to remove its permission to turn Lid Closed on and off.")
    }
    
    private static func change(_ disable: Bool) -> Bool {
        run(sudo, ["-n", pmset, "-a", "disablesleep", disable ? "1" : "0"])
    }
    
    private static func runAsAdministrator(_ command: String, prompt: String) -> Bool {
        run("/usr/bin/osascript", [
            "-e", "on run argv",
            "-e", "do shell script (item 1 of argv) with prompt (item 2 of argv) with administrator privileges",
            "-e", "end run",
            command, prompt
        ])
    }
    
    static func run(_ path: String, _ arguments: [String]) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: path)
        proc.arguments = arguments
        proc.standardInput = FileHandle.nullDevice
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0
        } catch {
            return false
        }
    }
}

// MARK: - Lid Closed Guard
/// A small background loop that ends Lid Closed when its timer runs out or the battery is low, then puts the Mac to sleep if the lid
/// is shut. It is separate from the app so that it also works after "Quit & Keep Lid Awake". It runs as the user, not as root,
/// and exits by itself as soon as the mode is off.
enum LidGuard {
    /// Battery percentages offered in Settings. There is no "never": a Mac left awake in a bag gets hot.
    static let thresholds = [5, 10, 15, 20, 30, 40, 50]
    static let defaultThreshold = 10
    static let interval = 30
    static let folder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/NightShield").path
    static var pidFile: String { folder + "/lid-guard.pid" }
    /// When the timer ends, in seconds since 1970. No file = no timer.
    static var untilFile: String { folder + "/lid-until" }
    /// The battery percentage that ends Lid Closed. The loop reads it on every round, so a change applies right away.
    static var thresholdFile: String { folder + "/lid-battery" }
    
    static var threshold: Int {
        get {
            let saved = UserDefaults.standard.integer(forKey: "lidBatteryThreshold")
            return thresholds.contains(saved) ? saved : defaultThreshold
        }
        set {
            UserDefaults.standard.set(newValue, forKey: "lidBatteryThreshold")
            writeThreshold()
        }
    }
    
    private static func writeThreshold() {
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? String(threshold).write(toFile: thresholdFile, atomically: true, encoding: .utf8)
    }
    
    /// The loop touches its file on every round, so a file left from before a restart does not count.
    static var isActive: Bool {
        guard let text = try? String(contentsOfFile: pidFile, encoding: .utf8),
              let pid = pid_t(text.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1, kill(pid, 0) == 0,
              let touched = try? FileManager.default.attributesOfItem(atPath: pidFile)[.modificationDate] as? Date
        else { return false }
        return Date().timeIntervalSince(touched) < Double(interval * 3)
    }
    
    static func start() {
        writeThreshold()
        _ = LidAccess.run("/bin/sh", ["-c", startCommand()])
    }
    
    static func setTimer(until date: Date?) {
        guard let date else {
            try? FileManager.default.removeItem(atPath: untilFile)
            return
        }
        try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true)
        try? String(Int(date.timeIntervalSince1970.rounded(.up))).write(toFile: untilFile, atomically: true, encoding: .utf8)
    }
    
    /// The parameters exist so the loop can be tested with stand-ins.
    static func startCommand(sudo: String = LidAccess.sudo, pmset: String = LidAccess.pmset, ioreg: String = "/usr/sbin/ioreg",
                             pidFile: String = pidFile, untilFile: String = untilFile,
                             thresholdFile: String = thresholdFile, interval: Int = interval) -> String {
        // Must not contain single quotes: it is passed to sh -c inside them.
        let loop = """
        echo $$ > "\(pidFile)"
        trap "" HUP
        left() {
          end=$(cat "\(untilFile)" 2>/dev/null)
          case "$end" in ""|*[!0-9]*) echo none ;; *) echo $((end - $(date +%s))) ;; esac
        }
        while :; do
          pause=\(interval); rest=$(left)
          [ "$rest" != none ] && [ "$rest" -ge 1 ] && [ "$rest" -lt "$pause" ] && pause=$rest
          sleep "$pause"
          [ "$(cat "\(pidFile)" 2>/dev/null)" = "$$" ] || exit 0
          touch "\(pidFile)"
          power=$(\(ioreg) -r -d1 -k SleepDisabled)
          case "$power" in *"SleepDisabled\\" = Yes"*) ;; *) break ;; esac
          rest=$(left)
          if [ "$rest" = none ] || [ "$rest" -gt 0 ]; then
            battery=$(\(pmset) -g batt)
            case "$battery" in *"Battery Power"*) ;; *) continue ;; esac
            level=$(echo "$battery" | grep -Eo "[0-9]+%" | head -1 | tr -d "%")
            least=$(cat "\(thresholdFile)" 2>/dev/null)
            case "$least" in ""|*[!0-9]*) least=\(defaultThreshold) ;; esac
            [ -n "$level" ] && [ "$level" -le "$least" ] || continue
          fi
          \(sudo) -n \(pmset) -a disablesleep 0 || continue
          case "$power" in *"AppleClamshellState\\" = Yes"*) sleep 2; \(pmset) sleepnow ;; esac
          break
        done
        rm -f "\(pidFile)"
        """
        // set -m gives the loop its own process group; otherwise launchd ends it together with the app.
        return """
        rm -f "\(pidFile)"
        set -m
        /bin/sh -c '\(loop)' > /dev/null 2>&1 < /dev/null &
        for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "\(pidFile)" ] && exit 0; sleep 0.1; done
        exit 1
        """
    }
    
    static var isBatteryLow: Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() as String? == kIOPMBatteryPowerKey,
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return false }
        return list.contains { source in
            let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any]
            return (d?[kIOPSCurrentCapacityKey] as? Int ?? 100) <= threshold
        }
    }
}

// MARK: - Keep Awake Manager (IOKit Caffeine + pmset Closed-Lid Hard Mode)
final class KeepAwakeManager: ObservableObject {
    static let shared = KeepAwakeManager()
    
    @Published private(set) var mode: KeepAwakeMode = .off
    @Published private(set) var isBusy: Bool = false
    @Published var errorMessage: String? = nil
    /// When set, the current mode (Caffeine or Lid Closed) switches itself off at this time. nil = stays on until switched off.
    @Published private(set) var timerUntil: Date?
    /// Lid Closed is on but nothing would end it on a low battery (e.g. it was turned on in Terminal before the permission was given).
    @Published private(set) var needsGuard = false
    /// Lid Closed can be switched without a password.
    @Published private(set) var hasLidAccess = LidAccess.isInstalled
    /// The timer length picked for the current session, in minutes; 0 = no timer.
    @Published private(set) var timerMinutes = 0
    /// Timer lengths offered in the menu bar window, in minutes. Any other time can be typed.
    static let timerChoices = [15, 30, 60, 120]
    /// The choices in Settings.
    static let defaultTimerChoices = [10, 15, 20, 25, 30, 45, 50, 55, 60, 120, 240, 480]
    /// Minutes Caffeine runs each time it is turned on; 0 = until switched off.
    @Published var defaultCaffeineMinutes: Int = KeepAwakeManager.savedDefaultMinutes() {
        didSet { UserDefaults.standard.set(defaultCaffeineMinutes, forKey: "defaultCaffeineMinutes") }
    }
    
    /// Lid Closed turns itself off when the battery drops to this percentage.
    @Published var lowBatteryLevel = LidGuard.threshold {
        didSet { LidGuard.threshold = lowBatteryLevel }
    }
    
    var onStateChange: (() -> Void)?
    
    /// Active IOKit sleep assertions, by type.
    private var assertions: [String: IOPMAssertionID] = [:]
    private var expiryTimer: Timer?
    private var isStartingGuard = false
    
    /// Versions before 1.8 saved the default in hours.
    private static func savedDefaultMinutes() -> Int {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: "defaultCaffeineMinutes") as? Int ?? defaults.integer(forKey: "defaultCaffeineHours") * 60
    }
    
    static func durationText(_ minutes: Int) -> String {
        guard minutes >= 60, minutes % 60 == 0 else { return "\(minutes) min" }
        return minutes == 60 ? "1 hour" : "\(minutes / 60) hours"
    }
    
    /// A typed time in minutes; nil if there is nothing to start.
    static func ownTime(_ text: String) -> Int? {
        Int(text).flatMap { $0 > 0 ? $0 : nil }
    }
    
    private init() {
        // Check if macOS currently has SleepDisabled == 1 (e.g. from previous session or Terminal)
        if Self.readSystemSleepDisabled() {
            self.mode = .closedLid
            acquireIOKitAssertions()
            let wasLidClosed = UserDefaults.standard.string(forKey: "keepAwakeMode") == KeepAwakeMode.closedLid.rawValue
            let until = wasLidClosed ? UserDefaults.standard.object(forKey: "caffeineUntil") as? Date : nil
            setTimer(minutes: until == nil ? 0 : UserDefaults.standard.integer(forKey: "caffeineMinutes"), until: until)
        } else if UserDefaults.standard.string(forKey: "keepAwakeMode") == KeepAwakeMode.caffeine.rawValue {
            let until = UserDefaults.standard.object(forKey: "caffeineUntil") as? Date
            if let until, until <= Date() {
                finishSwitch(to: .off)
            } else {
                setTimer(minutes: UserDefaults.standard.integer(forKey: "caffeineMinutes"), until: until)
                self.mode = .caffeine
                acquireIOKitAssertions()
            }
        }
        
        // Periodically sync SleepDisabled every 15s (a cheap kernel read) in case user toggled pmset in Terminal
        let timer = Timer(timeInterval: 15.0, repeats: true) { [weak self] _ in
            self?.syncWithSystemPmsetState()
            self?.expireIfNeeded() // backs up expiryTimer, e.g. after the Mac slept
            self?.refreshGuardState()
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        refreshGuardState()
    }
    
    /// Quick-toggle between Off and Caffeine (e.g. Option-clicking menu bar icon)
    func toggleCaffeineQuick() {
        // From Lid Closed this also switches off
        setMode(mode == .off ? .caffeine : .off)
    }
    
    func setMode(_ targetMode: KeepAwakeMode) {
        guard !isBusy, targetMode != mode else { return }
        errorMessage = nil
        
        let needsSleepDisabled = (targetMode == .closedLid)
        guard Self.readSystemSleepDisabled() != needsSleepDisabled else {
            finishSwitch(to: targetMode)
            return
        }
        
        isBusy = true
        Self.setSystemSleepDisabledAsync(needsSleepDisabled) { [weak self] success, err in
            guard let self = self else { return }
            self.isBusy = false
            if success {
                self.finishSwitch(to: targetMode)
            } else {
                self.errorMessage = err
            }
        }
    }
    
    private func finishSwitch(to newMode: KeepAwakeMode) {
        if newMode == .off {
            releaseIOKitAssertions()
        } else {
            acquireIOKitAssertions()
        }
        startTimer(minutes: newMode == .caffeine ? defaultCaffeineMinutes : 0)
        mode = newMode
        refreshGuardState()
        UserDefaults.standard.set(newMode.rawValue, forKey: "keepAwakeMode")
        onStateChange?()
    }
    
    /// Starts the guard if Lid Closed runs without one, which needs no password once the permission was given.
    func refreshGuardState() {
        let access = LidAccess.isInstalled
        if access != hasLidAccess { hasLidAccess = access }
        guard !isStartingGuard else { return }
        let missing = mode == .closedLid && !(access && LidGuard.isActive) // without the permission a guard can't end anything
        guard missing && access else {
            if missing != needsGuard { needsGuard = missing }
            return
        }
        isStartingGuard = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            LidGuard.start()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isStartingGuard = false
                let missing = self.mode == .closedLid && !LidGuard.isActive
                if missing != self.needsGuard { self.needsGuard = missing }
            }
        }
    }
    
    /// Lid Closed was turned on elsewhere and there is no permission yet: asks for it, then starts the guard.
    func startGuard() {
        guard mode == .closedLid else { return }
        changeAccess({ LidAccess.install() }, failure: "Low-battery turn-off was not started.")
    }
    
    /// Lid Closed asks for the password again the next time it is used.
    func removeLidAccess() {
        guard mode != .closedLid else { return }
        changeAccess({ LidAccess.remove() }, failure: nil)
    }
    
    private func changeAccess(_ change: @escaping () -> Bool, failure: String?) {
        guard !isBusy else { return }
        errorMessage = nil
        isBusy = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let ok = change()
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.isBusy = false
                self.refreshGuardState()
                if !ok { self.errorMessage = failure }
            }
        }
    }
    
    /// Turns the current mode off the given number of minutes from now; 0 keeps it on until switched off.
    func setDuration(minutes: Int) {
        guard mode != .off else { return }
        startTimer(minutes: minutes)
    }
    
    /// Starts a timer for the current mode; from Off it turns Caffeine on first.
    func startWithTimer(minutes: Int) {
        if mode == .off { setMode(.caffeine) }
        setDuration(minutes: minutes)
    }
    
    private func startTimer(minutes: Int) {
        setTimer(minutes: minutes, until: minutes > 0 ? Date().addingTimeInterval(Double(minutes) * 60) : nil)
    }
    
    private func setTimer(minutes: Int, until date: Date?) {
        timerMinutes = minutes
        timerUntil = date
        UserDefaults.standard.set(minutes, forKey: "caffeineMinutes")
        expiryTimer?.invalidate()
        expiryTimer = nil
        // While Lid Closed is on (or about to be), the guard needs the time too; in any other mode it must not keep an old one
        LidGuard.setTimer(until: Self.readSystemSleepDisabled() ? date : nil)
        guard let date else {
            UserDefaults.standard.removeObject(forKey: "caffeineUntil")
            return
        }
        UserDefaults.standard.set(date, forKey: "caffeineUntil")
        // The guard ends Lid Closed, also with the lid shut. The app looks a moment later, and steps in only if that failed.
        let fireDate = Self.readSystemSleepDisabled() ? date.addingTimeInterval(4) : date
        let timer = Timer(fire: fireDate, interval: 0, repeats: false) { [weak self] _ in
            self?.syncWithSystemPmsetState() // Lid Closed turned on elsewhere must not be switched off here
            self?.expireIfNeeded()
        }
        RunLoop.main.add(timer, forMode: .common)
        expiryTimer = timer
    }
    
    private func expireIfNeeded() {
        guard mode != .off, let until = timerUntil else { return }
        // Leaves the guard time to end Lid Closed first
        guard until.addingTimeInterval(mode == .closedLid ? 3 : 0) <= Date() else { return }
        setMode(.off)
    }
    
    func cleanupBeforeTermination() {
        releaseIOKitAssertions()
    }
    
    /// Synchronously restores `pmset -a disablesleep 0` when user chooses to restore sleep on Quit
    @discardableResult
    func restoreNormalLidSleepSynchronously() -> Bool {
        guard Self.readSystemSleepDisabled() else { return true }
        let ok = LidAccess.setSleepDisabled(false)
        if ok {
            finishSwitch(to: .off)
        }
        return ok
    }
    
    private func syncWithSystemPmsetState() {
        guard !isBusy else { return }
        let disabledInKernel = Self.readSystemSleepDisabled()
        if disabledInKernel && mode != .closedLid {
            finishSwitch(to: .closedLid)
        } else if !disabledInKernel && mode == .closedLid {
            let timerEnded = timerUntil.map { $0 <= Date() } ?? false
            finishSwitch(to: .off)
            if !timerEnded && LidGuard.isBatteryLow {
                errorMessage = "Lid Closed turned off: battery at \(lowBatteryLevel)% or less."
            }
        }
    }
    
    private func acquireIOKitAssertions() {
        acquireAssertion(kIOPMAssertionTypePreventUserIdleDisplaySleep, name: "NightShield Keep Screen Awake")
        acquireAssertion(kIOPMAssertionTypePreventUserIdleSystemSleep, name: "NightShield Keep System Awake")
    }
    
    private func acquireAssertion(_ type: String, name: String) {
        guard assertions[type] == nil else { return }
        var id: IOPMAssertionID = 0
        if IOPMAssertionCreateWithName(type as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), name as CFString, &id) == kIOReturnSuccess {
            assertions[type] = id
        }
    }
    
    private func releaseIOKitAssertions() {
        assertions.values.forEach { IOPMAssertionRelease($0) }
        assertions.removeAll()
    }
    
    // MARK: - Low-Level pmset Inspection & Privileged Toggle
    static func readSystemSleepDisabled() -> Bool {
        // Same value `pmset -g` prints as SleepDisabled, read directly from the kernel without spawning a process.
        let root = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard root != 0 else { return false }
        defer { IOObjectRelease(root) }
        let value = IORegistryEntryCreateCFProperty(root, "SleepDisabled" as CFString, kCFAllocatorDefault, 0)
        return (value?.takeRetainedValue() as? Bool) ?? false
    }
    
    private static func setSystemSleepDisabledAsync(_ disable: Bool, completion: @escaping (Bool, String?) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let ok = LidAccess.setSleepDisabled(disable)
            let verified = (readSystemSleepDisabled() == disable)
            DispatchQueue.main.async {
                if ok && verified {
                    completion(true, nil)
                } else {
                    completion(false, disable ? "Canceled — Closed-Lid mode was not enabled." : "Canceled — Closed-Lid mode remains active.")
                }
            }
        }
    }
}

// MARK: - Pure Hardware Gamma Engine with Manual Priority & Gradual Schedule Transition
final class NightFilterEngine: ObservableObject {
    static let shared = NightFilterEngine()
    
    /// Master Switch: When ON, the app is active.
    /// If the user turns it ON (or adjusts sliders) outside of scheduled hours, Manual Priority is activated
    /// so the schedule will NEVER turn it off behind the user's back!
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: "isEnabled")
            if !isInternalScheduleChange {
                if isEnabled && scheduleEnabled && !isWithinScheduleWindow() {
                    manualPriorityOverride = true
                } else if !isEnabled {
                    manualPriorityOverride = false
                }
                UserDefaults.standard.set(manualPriorityOverride, forKey: "manualPriorityOverride")
            }
            applyHardwareGamma()
            setupScreenshotWatchdog()
            onStateChange?()
        }
    }
    
    @Published var warmth: Double {
        didSet {
            UserDefaults.standard.set(warmth, forKey: "warmth")
            activateManualPriorityIfOutsideSchedule()
            applyHardwareGamma()
        }
    }
    
    @Published var dimming: Double {
        didSet {
            UserDefaults.standard.set(dimming, forKey: "dimming")
            activateManualPriorityIfOutsideSchedule()
            applyHardwareGamma()
        }
    }
    
    @Published var manualPriorityOverride: Bool = false
    
    /// Shows the full tint while a slider in Settings > Schedule is being dragged, even if the filter is off.
    var isPreviewingTint: Bool = false {
        didSet { applyHardwareGamma() }
    }
    
    @Published var scheduleEnabled: Bool {
        didSet {
            UserDefaults.standard.set(scheduleEnabled, forKey: "scheduleEnabled")
            if scheduleEnabled {
                // Decide afresh: a leftover override from an earlier day would keep the schedule from ever turning off.
                manualPriorityOverride = isEnabled && !isWithinScheduleWindow()
                UserDefaults.standard.set(manualPriorityOverride, forKey: "manualPriorityOverride")
                wasInScheduleWindowLastCheck = nil
            }
            setupScheduleTimer()
            evaluateSchedule(isUserTimeEdit: false)
        }
    }
    
    @Published var startHour: Int {
        didSet {
            UserDefaults.standard.set(startHour, forKey: "startHour")
            evaluateSchedule(isUserTimeEdit: true)
        }
    }
    
    @Published var startMinute: Int {
        didSet {
            UserDefaults.standard.set(startMinute, forKey: "startMinute")
            evaluateSchedule(isUserTimeEdit: true)
        }
    }
    
    @Published var endHour: Int {
        didSet {
            UserDefaults.standard.set(endHour, forKey: "endHour")
            evaluateSchedule(isUserTimeEdit: true)
        }
    }
    
    @Published var endMinute: Int {
        didSet {
            UserDefaults.standard.set(endMinute, forKey: "endMinute")
            evaluateSchedule(isUserTimeEdit: true)
        }
    }
    
    @Published var launchAtLogin: Bool {
        didSet {
            LaunchAtLoginManager.setEnabled(launchAtLogin)
        }
    }
    
    var onStateChange: (() -> Void)?
    
    private var scheduleTimer: Timer?
    private var gammaGuardTimer: Timer?
    private var isInternalScheduleChange: Bool = false
    private var isEditingScheduleTint: Bool = false
    private var wasInScheduleWindowLastCheck: Bool?
    private var wasCaptureOverlayActive: Bool = false
    private var periodicForceCounter: Int = 0
    private var burstID: Int = 0
    private var nudgeParity: Bool = false
    private var isGammaApplied: Bool = false
    
    private init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            "isEnabled": true,
            "warmth": 0.58, // 3800K warm Night Shift
            "dimming": 0.0,
            "scheduleEnabled": false,
            "manualPriorityOverride": true,
            "startHour": 17,
            "startMinute": 30,
            "endHour": 7,
            "endMinute": 0
        ])
        
        self.isEnabled = defaults.bool(forKey: "isEnabled")
        self.warmth = defaults.double(forKey: "warmth")
        self.dimming = min(defaults.double(forKey: "dimming"), 0.45)
        self.scheduleEnabled = defaults.bool(forKey: "scheduleEnabled")
        self.manualPriorityOverride = defaults.bool(forKey: "manualPriorityOverride")
        self.startHour = defaults.integer(forKey: "startHour")
        self.startMinute = defaults.integer(forKey: "startMinute")
        self.endHour = defaults.integer(forKey: "endHour")
        self.endMinute = defaults.integer(forKey: "endMinute")
        self.launchAtLogin = LaunchAtLoginManager.isEnabled
        
        // The schedule turned the filter on, and its window ended while the app was not running (e.g. Mac shut down overnight).
        if self.isEnabled && self.scheduleEnabled && !self.manualPriorityOverride && !self.isWithinScheduleWindow() {
            self.isEnabled = false
            defaults.set(false, forKey: "isEnabled")
        }
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(systemEventTriggered),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemEventTriggered),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(screenshotNotificationTriggered),
            name: NSWorkspace.screensDidWakeNotification,
            object: nil
        )
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemEventTriggered),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil
        )
        
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemEventTriggered),
            name: NSWorkspace.didActivateApplicationNotification,
            object: nil
        )
        
        CGDisplayRegisterReconfigurationCallback({ _, _, _ in
            DispatchQueue.main.async {
                NightFilterEngine.shared.applyHardwareGamma(forceNudge: true)
                NightFilterEngine.shared.reEnforceBurstAfterScreenshot()
            }
        }, nil)

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(screenshotNotificationTriggered),
            name: NSNotification.Name("com.apple.screencapture.initiated"),
            object: nil
        )
        
        // Global Emergency & Screenshot Shortcut Monitor
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            // Built-in macOS screenshots: ⌘⇧3/4/5 (20, 21, 23) + CleanShot X capture: ⌘` (50 ANSI / 10 ISO)
            let isMacScreenshot = flags == [.command, .shift] && (event.keyCode == 20 || event.keyCode == 21 || event.keyCode == 23)
            let isCleanShotBacktick = flags.contains(.command) && (event.keyCode == 50 || event.keyCode == 10)
            if isMacScreenshot || isCleanShotBacktick {
                self?.reEnforceBurstAfterScreenshot()
            }
            // Fallback only: normally EmergencyHotKey owns this shortcut
            if !EmergencyHotKey.isRegistered && flags == [.command, .option] && event.keyCode == 7 {
                DispatchQueue.main.async {
                    AppTerminationHelper.requestQuit(isEmergency: true)
                }
            }
        }
        
        setupScheduleTimer()
        setupScreenshotWatchdog()
        DispatchQueue.main.async {
            self.evaluateSchedule(isUserTimeEdit: false)
            self.applyHardwareGamma()
        }
    }
    
    /// Changes the same warmth and dimming as the main window, but never turns the filter on or takes over from the schedule.
    func editScheduleTint(_ change: () -> Void) {
        isEditingScheduleTint = true
        change()
        isEditingScheduleTint = false
    }
    
    private func activateManualPriorityIfOutsideSchedule() {
        guard !isEditingScheduleTint else { return }
        if !isEnabled {
            setEnabledInternally(true)
        }
        if scheduleEnabled && !isWithinScheduleWindow() {
            manualPriorityOverride = true
            UserDefaults.standard.set(true, forKey: "manualPriorityOverride")
        }
    }
    
    /// Switches the filter without counting it as the user's own choice.
    private func setEnabledInternally(_ enabled: Bool) {
        isInternalScheduleChange = true
        isEnabled = enabled
        isInternalScheduleChange = false
    }
    
    @objc private func systemEventTriggered() {
        applyHardwareGamma(forceNudge: true)
    }

    @objc private func screenshotNotificationTriggered() {
        reEnforceBurstAfterScreenshot()
    }
    
    /// Watchdog checks for screenshot UI every 0.45s and periodically forces a non-deduplicated LUT upload,
    /// ensuring macOS ColorSync / CleanShot X / ScreenCaptureKit / DisplayLink can never leave the screen stuck white.
    private func setupScreenshotWatchdog() {
        gammaGuardTimer?.invalidate()
        gammaGuardTimer = nil
        guard isEnabled else { return }
        
        let timer = Timer(timeInterval: 0.45, repeats: true) { [weak self] _ in
            self?.verifyAndRestoreIfReset()
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        gammaGuardTimer = timer
    }
    
    func reEnforceBurstAfterScreenshot() {
        applyHardwareGamma(forceNudge: true)
        burstID += 1
        let id = burstID
        for delay in [0.06, 0.2, 0.5, 1.0, 1.8, 2.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                // A newer burst covers the rest of this one
                guard let self, self.burstID == id else { return }
                self.applyHardwareGamma(forceNudge: true)
            }
        }
    }
    
    private func effectiveWarmthAndDimming() -> (warmth: Double, dimming: Double) {
        guard scheduleEnabled && !isPreviewingTint else {
            return (warmth, dimming)
        }
        
        if isWithinScheduleWindow() {
            let progress = computeGradualNightProgress()
            let baseWarmth = manualPriorityOverride ? warmth * 0.85 : 0.0
            let baseDimming = manualPriorityOverride ? dimming * 0.85 : 0.0
            let effW = baseWarmth + (warmth - baseWarmth) * progress
            let effD = baseDimming + (dimming - baseDimming) * progress
            return (effW, effD)
        } else {
            if manualPriorityOverride || isEnabled {
                return (warmth, dimming)
            } else {
                return (0.0, 0.0)
            }
        }
    }
    
    private func hasActiveScreenshotOverlay() -> Bool {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        return list.contains { w in
            // Cheapest test first: ordinary windows are all on lower layers
            guard (w[kCGWindowLayer as String] as? Int ?? 0) >= 18,
                  let owner = (w[kCGWindowOwnerName as String] as? String)?.lowercased(),
                  owner.contains("cleanshot") || owner.contains("screencapture") || owner == "screenshot",
                  let bounds = w[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return rect.width >= 300 && rect.height >= 200
        }
    }
    
    private func verifyAndRestoreIfReset() {
        guard isEnabled else { return }
        let eff = effectiveWarmthAndDimming()
        guard eff.warmth > 0.01 || eff.dimming > 0.01 else { return }

        let capturingNow = hasActiveScreenshotOverlay()
        if wasCaptureOverlayActive && !capturingNow {
            wasCaptureOverlayActive = false
            reEnforceBurstAfterScreenshot()
            return
        }
        wasCaptureOverlayActive = capturingNow

        periodicForceCounter += 1
        if capturingNow || periodicForceCounter >= 4 {
            periodicForceCounter = 0
            applyHardwareGamma(forceNudge: true)
            return
        }

        let target = KelvinColorMath.rgbMultipliers(forWarmth: eff.warmth, dimming: eff.dimming)
        
        for display in activeDisplays() {
            var rMin: CGGammaValue = 0, rMax: CGGammaValue = 0, rGamma: CGGammaValue = 0
            var gMin: CGGammaValue = 0, gMax: CGGammaValue = 0, gGamma: CGGammaValue = 0
            var bMin: CGGammaValue = 0, bMax: CGGammaValue = 0, bGamma: CGGammaValue = 0
            
            if CGGetDisplayTransferByFormula(
                display,
                &rMin, &rMax, &rGamma,
                &gMin, &gMax, &gGamma,
                &bMin, &bMax, &bGamma
            ) == .success, abs(bMax - target.b) > 0.02 || abs(gMax - target.g) > 0.02 {
                applyHardwareGamma(forceNudge: true)
                break
            }
        }
    }
    
    private func activeDisplays() -> ArraySlice<CGDirectDisplayID> {
        var count: UInt32 = 0
        var displays = [CGDirectDisplayID](repeating: 0, count: 16)
        guard CGGetActiveDisplayList(16, &displays, &count) == .success else { return [] }
        return displays.prefix(Int(count))
    }
    
    func toggleManual() {
        isEnabled.toggle()
    }
    
    func applyPreset(_ preset: PresetProfile) {
        if !isEnabled {
            isEnabled = true
        }
        activateManualPriorityIfOutsideSchedule()
        warmth = preset.warmth
        dimming = preset.dimming
    }
    
    var kelvinEstimate: Int {
        let eff = effectiveWarmthAndDimming()
        return KelvinColorMath.rgbMultipliers(forWarmth: eff.warmth, dimming: eff.dimming).kelvin
    }
    
    // MARK: - Smart Schedule & Gradual Transition Logic
    private func setupScheduleTimer() {
        scheduleTimer?.invalidate()
        scheduleTimer = nil
        guard scheduleEnabled else { return }
        
        let timer = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            self?.evaluateSchedule(isUserTimeEdit: false)
        }
        timer.tolerance = 5.0
        RunLoop.main.add(timer, forMode: .common)
        scheduleTimer = timer
    }
    
    private var minutesSinceMidnight: Int {
        let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
        return (now.hour ?? 0) * 60 + (now.minute ?? 0)
    }
    
    func isWithinScheduleWindow() -> Bool {
        let currentMins = minutesSinceMidnight
        let startMins = startHour * 60 + startMinute
        let endMins = endHour * 60 + endMinute
        
        if startMins == endMins {
            return true
        } else if startMins < endMins {
            return currentMins >= startMins && currentMins < endMins
        } else {
            return currentMins >= startMins || currentMins < endMins
        }
    }
    
    /// Strength of the tint after the schedule starts: from 25% to 100% over 30 minutes.
    private func computeGradualNightProgress() -> Double {
        let minsSinceStart = (minutesSinceMidnight - (startHour * 60 + startMinute) + 24 * 60) % (24 * 60)
        return min(1.0, 0.25 + 0.75 * (Double(minsSinceStart) / 30.0))
    }
    
    func evaluateSchedule(isUserTimeEdit: Bool) {
        guard scheduleEnabled else { return }
        
        let inWindow = isWithinScheduleWindow()
        
        if isUserTimeEdit && !inWindow && isEnabled {
            manualPriorityOverride = true
            UserDefaults.standard.set(true, forKey: "manualPriorityOverride")
        }
        
        if inWindow {
            if !isEnabled && wasInScheduleWindowLastCheck != true {
                setEnabledInternally(true)
            }
        } else if wasInScheduleWindowLastCheck == true && !manualPriorityOverride {
            setEnabledInternally(false)
        }
        applyHardwareGamma()
        
        wasInScheduleWindowLastCheck = inWindow
    }
    
    // MARK: - Hardware Gamma Table Application (100% Windowless, Safe & True Night Shift Color)
    func applyHardwareGamma(forceNudge: Bool = false) {
        let eff = effectiveWarmthAndDimming()
        guard (isEnabled || isPreviewingTint) && (eff.warmth > 0.005 || eff.dimming > 0.005) else {
            if isGammaApplied {
                isGammaApplied = false
                CGDisplayRestoreColorSyncSettings()
            }
            return
        }
        isGammaApplied = true
        
        let rgb = KelvinColorMath.rgbMultipliers(forWarmth: eff.warmth, dimming: eff.dimming)
        let appliedB: Float
        if forceNudge {
            nudgeParity.toggle()
            let raw = nudgeParity ? min(Float(1.0), rgb.b + 0.0008) : max(Float(0.05), rgb.b - 0.0008)
            appliedB = (raw == rgb.b) ? (rgb.b < 0.5 ? rgb.b + 0.0008 : rgb.b - 0.0008) : raw
        } else {
            appliedB = rgb.b
        }
        
        for display in activeDisplays() {
            CGSetDisplayTransferByFormula(display, 0, rgb.r, 1.0, 0, rgb.g, 1.0, 0, appliedB, 1.0)
        }
    }
}

// MARK: - Emergency Shortcut (⌥⌘X)
/// A system hot key works in every app and needs no Accessibility / Input Monitoring permission.
enum EmergencyHotKey {
    private(set) static var isRegistered = false
    private static var hotKeyRef: EventHotKeyRef?
    
    static func register() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, _, _ in
            DispatchQueue.main.async { AppTerminationHelper.requestQuit(isEmergency: true) }
            return noErr
        }
        guard InstallEventHandler(GetApplicationEventTarget(), handler, 1, &spec, nil, nil) == noErr else { return }
        let id = EventHotKeyID(signature: 0x4E53_4C44, id: 1)
        isRegistered = RegisterEventHotKey(
            UInt32(kVK_ANSI_X), UInt32(cmdKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef
        ) == noErr
    }
}

// MARK: - Safe Quit Helper (Protects against leaving Closed-Lid Hard Mode on accidentally)
enum AppTerminationHelper {
    /// The screen colours and sleep assertions are released in applicationWillTerminate.
    static func requestQuit(isEmergency: Bool = false) {
        guard KeepAwakeManager.readSystemSleepDisabled() else {
            NSApp.terminate(nil)
            return
        }
        
        if isEmergency {
            // Before the password prompt, so the screen is readable
            CGDisplayRestoreColorSyncSettings()
            KeepAwakeManager.shared.restoreNormalLidSleepSynchronously()
            NSApp.terminate(nil)
            return
        }
        
        let answer = QuestionWindow.ask(
            "Lid Closed Mode Is Still On",
            "Your Mac is currently set to stay awake even when the lid is closed (disablesleep = 1).\n\nRestore normal MacBook lid sleep before quitting?",
            buttons: ["Restore Normal Sleep & Quit", "Quit & Keep Lid Awake", "Cancel"]
        )
        switch answer {
        case 0:
            if KeepAwakeManager.shared.restoreNormalLidSleepSynchronously() { NSApp.terminate(nil) }
        case 1:
            NSApp.terminate(nil)
        default:
            break
        }
    }
}

// MARK: - Logo
/// The setting sun used in the app icon, the menu bar and the window. Both shapes share one 100 x 100 grid.
struct SettingSun: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        var path = Path()
        path.addArc(center: CGPoint(x: rect.minX + 50 * unit, y: rect.minY + 55 * unit), radius: 29 * unit,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The horizon and, below it, the sun's reflection as shorter lines.
struct Horizon: Shape {
    var lines: Range<Int>
    
    func path(in rect: CGRect) -> Path {
        let unit = min(rect.width, rect.height) / 100
        var path = Path()
        for line in lines {
            let y = rect.minY + [69, 81, 92][line] * unit, half = [36, 21, 9][line] * unit
            path.move(to: CGPoint(x: rect.minX + 50 * unit - half, y: y))
            path.addLine(to: CGPoint(x: rect.minX + 50 * unit + half, y: y))
        }
        return path
    }
}

/// The logo in one colour: a solid sun with its reflection, or only an outline and the horizon.
struct LogoMark: View {
    var isOn: Bool
    var size: CGFloat
    
    var body: some View {
        let stroke = StrokeStyle(lineWidth: size * 0.08, lineCap: .round, lineJoin: .round)
        ZStack {
            if isOn {
                SettingSun()
            } else {
                SettingSun().stroke(style: stroke)
            }
            Horizon(lines: 0..<(isOn ? 2 : 1)).stroke(style: stroke)
        }
        .frame(width: size, height: size)
        .offset(y: size * -0.05) // the drawing sits a little low in its grid
    }
}

// MARK: - Menu Bar Icon
/// Filter: solid sun when on, outline when off. Keep Awake adds a small symbol next to it.
/// Lid Closed is the only coloured state, because it should not be forgotten.
enum StatusBarIconRenderer {
    @MainActor
    static func makeStatusImage(filterEnabled: Bool, awakeMode: KeepAwakeMode) -> NSImage {
        let isLidMode = awakeMode == .closedLid
        let view = HStack(spacing: 4) {
            LogoMark(isOn: filterEnabled, size: 17)
            if awakeMode != .off {
                Image(systemName: awakeMode.symbolName)
                    .font(.system(size: isLidMode ? 11 : 10, weight: .medium))
            }
        }
        .foregroundColor(isLidMode ? .orange : .black)
        .padding(.horizontal, 1)
        .frame(height: 18)
        
        let renderer = ImageRenderer(content: view)
        let scale: CGFloat = max(NSScreen.main?.backingScaleFactor ?? 2.0, 3.0)
        renderer.scale = scale
        guard let cgImage = renderer.cgImage else { return NSImage() }
        let image = NSImage(cgImage: cgImage, size: NSSize(width: CGFloat(cgImage.width) / scale, height: CGFloat(cgImage.height) / scale))
        image.isTemplate = !isLidMode
        image.accessibilityDescription = "NightShield"
        return image
    }
}

// MARK: - Look
/// Every colour, size, corner and motion of the windows. The colour always comes from the chosen tint.
enum Look {
    static let width: CGFloat = 320
    static let windowRadius: CGFloat = 26, cardRadius: CGFloat = 12, buttonRadius: CGFloat = 9
    static let small: CGFloat = 8, large: CGFloat = 16
    
    static let title = Font.system(size: 15, weight: .semibold)
    static let fine = Font.system(size: 12)
    static func body(_ strong: Bool = false) -> Font { .system(size: 13, weight: strong ? .semibold : .regular) }
    
    static let quiet = Color.white.opacity(0.76)
    static let card = 0.09, hover = 0.17, selected = 0.14
    /// Lid Closed keeps its own colour, because it should not be forgotten.
    static let warning = Color(red: 1, green: 0.70, blue: 0.25)
    static let error = Color(red: 1, green: 0.58, blue: 0.53)
    
    /// What a warmth does to white, exaggerated so small areas are easy to tell apart.
    static func tint(_ warmth: Double, green: Double = 1, blue: Double = 1) -> Color {
        let rgb = KelvinColorMath.rgbMultipliers(forWarmth: warmth, dimming: 0)
        return Color(red: 1, green: pow(Double(rgb.g), 1.5) * green, blue: pow(Double(rgb.b), 2) * blue)
    }
    
    /// nil when Reduce Motion is on.
    static var motion: Animation? {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .spring(response: 0.22, dampingFraction: 1)
    }
}

/// Whether the pointer is over one control. An object, because the command line tools can't build @State.
final class HoverState: ObservableObject {
    @Published var isOver = false
}

/// The soft white background of everything that can be pressed.
struct Card: ViewModifier {
    var fill: Double
    var radius = Look.buttonRadius
    var color = Color.white
    @StateObject private var hover = HoverState()
    
    func body(content: Content) -> some View {
        content
            .background(color.opacity(hover.isOver ? max(fill, fill == 0 ? Look.card : Look.hover) : fill),
                        in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .contentShape(Rectangle())
            .onHover { hover.isOver = $0 }
    }
}

/// An icon or a word without a background; it only gets brighter under the pointer.
struct Quiet: ViewModifier {
    @StateObject private var hover = HoverState()
    
    func body(content: Content) -> some View {
        content
            .foregroundColor(hover.isOver ? .white : Look.quiet)
            .contentShape(Rectangle())
            .onHover { hover.isOver = $0 }
    }
}

/// Black at the top, with the light of the current tint rising from the bottom corners. Blue light when the filter is off.
struct GlowSurface: View {
    var isOn: Bool
    var warmth: Double
    var dimming: Double
    /// 0 in a window that macOS rounds itself.
    var radius = Look.windowRadius
    
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        ZStack {
            Color.black
            light(isOn ? Look.tint(warmth) : Color(red: 0.31, green: 0.55, blue: 1), from: UnitPoint(x: 0, y: 1.04))
            light(isOn ? Look.tint(warmth, green: 0.62, blue: 0.35) : Color(red: 0.21, green: 0.82, blue: 0.93), from: UnitPoint(x: 1, y: 1.04))
            LinearGradient(colors: [.black, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        }
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(radius > 0 ? 0.08 : 0)))
    }
    
    private func light(_ color: Color, from corner: UnitPoint) -> some View {
        Rectangle()
            .fill(color)
            .opacity(isOn ? (1 - dimming * 1.3) * min(1, 0.64 + 0.5 * warmth) : 0.55) // a pale tint shines less, so text stays readable
            .mask(EllipticalGradient(stops: [.init(color: .black, location: 0), .init(color: .black.opacity(0.45), location: 0.42), .init(color: .clear, location: 1)],
                                     center: corner, startRadiusFraction: 0, endRadiusFraction: 0.86))
    }
}

/// A slider made of thin bars that also show what each position does.
struct BarSlider: View, Animatable {
    var title: String
    var value: Binding<Double>
    var range: ClosedRange<Double>
    var color: (Double) -> Color
    /// Called with true when a drag starts and false when it ends.
    var onEditing: (Bool) -> Void
    private var count: Int
    /// The drawn position, 0 to 1. It travels when a preset is picked.
    var animatableData: Double
    
    init(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, bars: Int = 55,
         color: @escaping (Double) -> Color, onEditing: @escaping (Bool) -> Void = { _ in }) {
        count = bars
        self.onEditing = onEditing
        self.title = title
        self.value = value
        self.range = range
        self.color = color
        animatableData = (value.wrappedValue - range.lowerBound) / (range.upperBound - range.lowerBound)
    }
    
    var body: some View {
        GeometryReader { area in
            Canvas { context, size in
                let last = Double(count - 1)
                let current = Int((min(max(animatableData, 0), 1) * last).rounded())
                for bar in 0..<count {
                    let height: CGFloat = bar == current ? size.height : 14
                    let x = (size.width - 2) * Double(bar) / last
                    let shade = bar == current ? .white : (bar < current ? color(Double(bar) / last) : .white.opacity(0.2))
                    context.fill(Path(roundedRect: CGRect(x: x, y: (size.height - height) / 2, width: 2, height: height), cornerRadius: 1),
                                 with: .color(shade))
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if drag.translation == .zero { onEditing(true) }
                    set(fraction: drag.location.x / area.size.width)
                }
                .onEnded { _ in onEditing(false) })
        }
        .frame(height: 24)
        .focusable(NSApp?.isFullKeyboardAccessEnabled ?? false)
        .onMoveCommand { direction in
            let step = direction == .left || direction == .down ? -0.02 : 0.02
            set(fraction: (value.wrappedValue - range.lowerBound) / (range.upperBound - range.lowerBound) + step)
        }
        .accessibilityRepresentation { Slider(value: value, in: range) { Text(title) } }
    }
    
    private func set(fraction: Double) {
        value.wrappedValue = range.lowerBound + min(max(fraction, 0), 1) * (range.upperBound - range.lowerBound)
    }
}

extension NightFilterEngine {
    /// The tint, a little stronger, so the white knob stands out on it.
    var switchColor: Color { Look.tint(warmth, green: 0.85, blue: 0.6) }
}

/// The on/off switch, filled with the tint.
struct TintSwitch: ToggleStyle {
    var color: Color
    
    func makeBody(configuration: Configuration) -> some View {
        Button(action: { withAnimation(Look.motion) { configuration.isOn.toggle() } }) {
            Capsule()
                .fill(configuration.isOn ? color : .white.opacity(0.22))
                .frame(width: 40, height: 24)
                .overlay(alignment: configuration.isOn ? .trailing : .leading) { Circle().fill(.white).padding(2) }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// Whether the timer choice is open in the window, and the time being typed.
final class TimerChoice: ObservableObject {
    static let shared = TimerChoice()
    @Published var isOpen = false
    @Published var typed = ""
    
    func close() {
        isOpen = false
        typed = ""
    }
}

// MARK: - Menu Bar Window (daily controls only; everything else lives in Settings)
struct NightShieldPopoverView: View {
    @ObservedObject var engine = NightFilterEngine.shared
    @ObservedObject var awake = KeepAwakeManager.shared
    var openSettings: () -> Void = {}
    var quit: () -> Void = {}
    @ObservedObject var timerChoice = TimerChoice.shared
    @FocusState private var isTypingTime: Bool
    
    private var tint: Color { engine.isEnabled ? Look.tint(engine.warmth) : Look.quiet }
    
    var body: some View {
        VStack(alignment: .leading, spacing: Look.large) {
            header
            presetRow
            VStack(spacing: Look.small) {
                sliderRow("Warmth", value: $engine.warmth, range: 0.0...1.0, readout: "\(engine.kelvinEstimate)K") { Look.tint($0) }
                sliderRow("Dimming", value: $engine.dimming, range: 0.0...0.45, readout: "\(Int((engine.dimming * 100).rounded()))%") {
                    tint.opacity(1 - $0 * 0.45)
                }
            }
            awakeSection
            footer
        }
        .font(Look.body())
        .foregroundColor(.white)
        .padding(Look.large)
        .frame(width: Look.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlowSurface(isOn: engine.isEnabled, warmth: engine.warmth, dimming: engine.dimming))
        .clipShape(RoundedRectangle(cornerRadius: Look.windowRadius, style: .continuous))
        .environment(\.colorScheme, .dark)
        .animation(Look.motion, value: awake.mode)
        .animation(Look.motion, value: awake.timerUntil)
        .animation(Look.motion, value: awake.errorMessage)
    }
    
    private var header: some View {
        HStack(spacing: Look.small) {
            LogoMark(isOn: true, size: 24)
                .foregroundColor(tint)
                .accessibilityHidden(true)
            Text("NightShield")
                .font(Look.title)
                .lineLimit(1)
                .fixedSize()
            Spacer(minLength: 0)
            if let scheduleText {
                Text(scheduleText)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundColor(Look.quiet)
            }
            Toggle("Night filter", isOn: $engine.isEnabled)
                .toggleStyle(TintSwitch(color: engine.switchColor))
        }
        .frame(height: 24)
    }
    
    /// Only shown while the schedule is what decides the next change.
    private var scheduleText: String? {
        guard engine.scheduleEnabled else { return nil }
        let inWindow = engine.isWithinScheduleWindow()
        if !engine.isEnabled && !inWindow {
            return String(format: "Off until %02d:%02d", engine.startHour, engine.startMinute)
        }
        if engine.isEnabled && inWindow && !engine.manualPriorityOverride {
            return String(format: "Until %02d:%02d", engine.endHour, engine.endMinute)
        }
        return nil
    }
    
    // MARK: Tint
    private var presetRow: some View {
        HStack(spacing: Look.small) {
            ForEach(PresetProfile.allCases, id: \.rawValue) { preset in
                let isSelected = isCurrentPreset(preset)
                Button(action: { withAnimation(Look.motion) { engine.applyPreset(preset) } }) {
                    VStack(spacing: Look.small) {
                        Circle()
                            .fill(Look.tint(preset.warmth))
                            .frame(width: 28, height: 28)
                            .opacity(engine.isEnabled ? 1 : 0.5)
                        Text(preset.name)
                            .font(Look.body(isSelected))
                            .foregroundColor(isSelected ? .white : Look.quiet)
                    }
                    .padding(.top, 10)
                    .padding(.bottom, Look.small)
                    .frame(maxWidth: .infinity)
                    .modifier(Card(fill: isSelected ? Look.selected : 0, radius: Look.cardRadius))
                }
                .buttonStyle(.plain)
                .help(preset.title)
                .accessibilityLabel(preset.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
    
    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, readout: String,
                           color: @escaping (Double) -> Color) -> some View {
        HStack(spacing: Look.small) {
            Text(title)
                .foregroundColor(Look.quiet)
                .frame(width: 60, alignment: .leading)
                .accessibilityHidden(true)
            BarSlider(title, value: value, range: range, color: engine.isEnabled ? color : { _ in .white.opacity(0.5) })
            Text(verbatim: readout)
                .font(Look.fine)
                .monospacedDigit()
                .foregroundColor(Look.quiet)
                .frame(width: 44, alignment: .trailing)
        }
    }
    
    // MARK: Keep Awake
    private var awakeSection: some View {
        VStack(alignment: .leading, spacing: Look.small) {
            HStack {
                Text("Keep Awake").font(Look.body(true))
                Spacer()
                if awake.isBusy {
                    ProgressView().controlSize(.small).scaleEffect(0.7)
                } else if !awake.needsGuard {
                    timerButton
                }
            }
            .frame(height: 24)
            
            HStack(spacing: 4) {
                ForEach(KeepAwakeMode.allCases) { awakeSegment($0) }
            }
            .disabled(awake.isBusy)
            
            if timerChoice.isOpen && !awake.needsGuard {
                VStack(alignment: .leading, spacing: Look.small) {
                    note(awake.mode == .closedLid ? "Keep running with the lid closed for how long?" : "Keep the screen on for how long?", color: Look.quiet)
                    timerRow
                }
                .padding(.top, 4)
                .disabled(awake.isBusy)
                .transition(.opacity)
            }
            
            if let err = awake.errorMessage {
                note(err, color: Look.error)
            } else if awake.mode == .closedLid {
                if awake.needsGuard {
                    HStack {
                        note("Low-battery turn-off isn’t active.", color: Look.warning)
                        Spacer()
                        Button(action: { awake.startGuard() }) {
                            Text("Turn On…")
                                .font(Look.fine)
                                .padding(.horizontal, 9)
                                .frame(height: 24)
                                .modifier(Card(fill: Look.card))
                        }
                        .buttonStyle(.plain)
                        .disabled(awake.isBusy)
                    }
                } else {
                    note("Turns off at \(awake.lowBatteryLevel)% battery. Don’t put your Mac in a bag while it’s on.", color: Look.quiet)
                }
            }
        }
    }
    
    private func awakeSegment(_ mode: KeepAwakeMode) -> some View {
        let isSelected = awake.mode == mode
        let isLid = isSelected && mode == .closedLid
        return Button(action: { awake.setMode(mode) }) {
            HStack(spacing: 5) {
                Image(systemName: mode.lineSymbol)
                    .font(.system(size: 13))
                    .foregroundColor(isSelected && mode == .caffeine && engine.isEnabled ? tint : nil)
                    .accessibilityHidden(true)
                Text(mode.shortTitle)
                    .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundColor(isLid ? Look.warning : (isSelected ? .white : Look.quiet))
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .modifier(Card(fill: isLid ? 0.24 : (isSelected ? Look.hover : 0.07), radius: 11, color: isLid ? .orange : .white))
        }
        .buttonStyle(.plain)
        .help(mode.explanation)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
    
    /// Opens the choice of time. With a timer running it shows when the mode ends, and the small x removes the timer.
    private var timerButton: some View {
        HStack(spacing: 4) {
            Button(action: {
                withAnimation(Look.motion) { timerChoice.isOpen ? timerChoice.close() : (timerChoice.isOpen = true) }
            }) {
                HStack(spacing: 5) {
                    Image(systemName: "timer")
                    Text(awake.timerUntil.map { "Until \($0.formatted(date: .omitted, time: .shortened))" } ?? "Timer")
                        .monospacedDigit()
                }
                .font(Look.fine)
                .padding(.horizontal, 9)
                .frame(height: 24)
                .modifier(Card(fill: timerChoice.isOpen ? Look.hover : Look.card))
            }
            .help("Turn \(timedMode) off after a set time")
            .accessibilityLabel(awake.timerUntil == nil ? "Timer" : "Change the timer")
            .accessibilityValue(timerChoice.isOpen ? "Open" : "")
            if awake.timerUntil != nil {
                Button(action: { awake.setDuration(minutes: 0) }) {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .medium))
                        .frame(width: 24, height: 24)
                        .modifier(Quiet())
                }
                .padding(.trailing, -6) // lines the x up with the edge below
                .help("Remove the timer and stay on")
                .accessibilityLabel("Remove the timer and stay on")
            }
        }
        .buttonStyle(.plain)
    }
    
    /// The mode a timer applies to; from Off it starts Caffeine.
    private var timedMode: String { (awake.mode == .closedLid ? KeepAwakeMode.closedLid : .caffeine).shortTitle }
    
    /// Picking a time turns Caffeine on if everything is off, starts the timer from now and closes the choice.
    private func startTimer(_ minutes: Int) {
        withAnimation(Look.motion) {
            awake.startWithTimer(minutes: minutes)
            timerChoice.close()
        }
    }
    
    /// Four ready times and a blank to fill in, all in one row.
    private var timerRow: some View {
        HStack(spacing: 4) {
            ForEach(KeepAwakeManager.timerChoices, id: \.self) { minutes in
                let isSelected = awake.timerUntil != nil && awake.timerMinutes == minutes
                Button(action: { startTimer(minutes) }) {
                    timeLabel(isSelected) { Text(KeepAwakeManager.durationText(minutes)) }
                }
                .buttonStyle(.plain)
                .help("Turn \(timedMode) off after \(KeepAwakeManager.durationText(minutes))")
                .accessibilityLabel("Turn \(timedMode) off after \(KeepAwakeManager.durationText(minutes))")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
            let isOwnTime = awake.timerUntil != nil && !KeepAwakeManager.timerChoices.contains(awake.timerMinutes)
            timeLabel(isOwnTime) {
                HStack(spacing: 3) {
                    TextField("", text: Binding(get: { timerChoice.typed },
                                                set: { timerChoice.typed = String($0.filter { ("0"..."9").contains($0) }.prefix(3)) }),
                              prompt: isOwnTime ? Text(verbatim: "\(awake.timerMinutes)").foregroundColor(.white) : nil)
                        .textFieldStyle(.plain)
                        .multilineTextAlignment(.center)
                        .frame(width: 22)
                        .overlay(alignment: .bottom) { Rectangle().fill(.white.opacity(0.45)).frame(height: 1).offset(y: 1) }
                        .focused($isTypingTime)
                        .tint(.white)
                        .onSubmit {
                            if let minutes = KeepAwakeManager.ownTime(timerChoice.typed) { startTimer(minutes) }
                        }
                        .accessibilityLabel("Turn \(timedMode) off after this many minutes")
                    Text("min")
                }
            }
            .onTapGesture { isTypingTime = true }
            .help("Type your own time in minutes and press Return")
        }
    }
    
    private func timeLabel<Label: View>(_ isSelected: Bool, @ViewBuilder label: () -> Label) -> some View {
        label()
            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
            .foregroundColor(.white.opacity(isSelected ? 1 : 0.8))
            .lineLimit(1)
            .frame(maxWidth: .infinity)
            .frame(height: 28)
            .modifier(Card(fill: isSelected ? 0.2 : Look.card))
    }
    
    // MARK: Footer
    private var footer: some View {
        HStack {
            Button(action: openSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 16))
                    .frame(width: 28, height: 28)
                    .modifier(Quiet())
            }
            .help("Settings (⌘,)")
            .accessibilityLabel("Settings")
            .padding(.leading, -5)
            Spacer()
            Button(action: quit) {
                Text("Quit")
                    .frame(height: 28)
                    .padding(.horizontal, 2)
                    .modifier(Quiet())
            }
            .help("Quit NightShield (⌘Q)")
        }
        .buttonStyle(.plain)
        .padding(.vertical, -4)
    }
    
    private func note(_ text: String, color: Color) -> some View {
        Text(text)
            .font(Look.fine)
            .foregroundColor(color)
            .fixedSize(horizontal: false, vertical: true)
    }
    
    private func isCurrentPreset(_ preset: PresetProfile) -> Bool {
        abs(engine.warmth - preset.warmth) < 0.005 && abs(engine.dimming - preset.dimming) < 0.005
    }
}

// MARK: - The Window Under The Menu Bar Icon
/// A plain panel in place of NSPopover, which can't have a black surface and large corners.
final class MenuWindow: NSPanel {
    private(set) var isOpen = false
    /// Room around the surface for its shadow.
    private static let margin: CGFloat = 24, gap: CGFloat = 6, height: CGFloat = 640
    private var monitors: [Any] = []
    private weak var anchor: NSView?
    
    init<Content: View>(content: Content) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: Look.width + 2 * Self.margin, height: Self.height),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false // drawn by the surface, so it follows the height without lagging behind
        level = .popUpMenu
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        isReleasedWhenClosed = false
        animationBehavior = .none
        setAccessibilityLabel("NightShield")
        let host = NSHostingView(rootView: MenuWindowContent(margin: Self.margin, gap: Self.gap, content: content))
        host.sizingOptions = []
        let stage = NSView(frame: NSRect(origin: .zero, size: frame.size))
        stage.wantsLayer = true
        host.frame = stage.bounds
        host.autoresizingMask = [.width, .height]
        stage.addSubview(host)
        contentView = stage
        // Switching to another app closes it, except for the password prompt of Lid Closed
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            if !KeepAwakeManager.shared.isBusy { self?.dismiss() }
        }
    }
    
    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { dismiss() }
    override func performClose(_ sender: Any?) { dismiss() }
    
    func show(below view: NSView) {
        guard let anchorFrame = Self.screenFrame(of: view) else { return }
        anchor = view
        let screen = (view.window?.screen ?? NSScreen.main)?.visibleFrame ?? anchorFrame
        let inset = Self.margin - Look.small
        let x = min(max(anchorFrame.midX - frame.width / 2, screen.minX - inset), screen.maxX - frame.width + inset)
        setFrameOrigin(NSPoint(x: x.rounded(), y: anchorFrame.minY - frame.height))
        isOpen = true
        grow()
        NSApp.activate(ignoringOtherApps: true)
        makeKeyAndOrderFront(nil)
        makeFirstResponder(nil)
        startMonitoring()
    }
    
    /// Can be turned around halfway: opening again while it closes simply carries on from there.
    func dismiss() {
        guard isOpen else { return }
        isOpen = false
        grow()
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
        DispatchQueue.main.asyncAfter(deadline: .now() + (Look.motion == nil ? 0 : 0.25)) { [weak self] in
            guard let self, !self.isOpen else { return }
            self.orderOut(nil)
            TimerChoice.shared.close()
        }
    }
    
    /// Grows the finished picture out of the menu bar icon, or back into it, from wherever it is now.
    /// Core Animation moves it on the graphics chip; doing the same in SwiftUI redrew the whole window for every frame.
    private func grow() {
        guard let layer = contentView?.layer else { return }
        let top = CGPoint(x: frame.width / 2, y: frame.height - Self.gap)
        let small = CATransform3DTranslate(CATransform3DScale(CATransform3DMakeTranslation(top.x, top.y, 0), 0.9, 0.9, 1), -top.x, -top.y, 0)
        let isMoving = layer.animation(forKey: "grow") != nil
        let now = isMoving ? layer.presentation() : nil
        let scale = CABasicAnimation(keyPath: "transform"), fade = CABasicAnimation(keyPath: "opacity")
        scale.fromValue = now?.transform ?? (isOpen ? small : CATransform3DIdentity)
        scale.toValue = isOpen ? CATransform3DIdentity : small
        fade.fromValue = now?.opacity ?? (isOpen ? 0 : 1)
        fade.toValue = isOpen ? 1 : 0
        let both = CAAnimationGroup()
        both.animations = [scale, fade]
        both.duration = Look.motion == nil ? 0.001 : 0.22
        both.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.85, 0.25, 1)
        both.fillMode = .forwards // stays closed until the panel is gone
        both.isRemovedOnCompletion = isOpen
        layer.add(both, forKey: "grow")
    }
    
    /// A click anywhere else closes it. The menu bar icon is left out, because it does that itself.
    private func startMonitoring() {
        guard monitors.isEmpty else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        let outside: (NSEvent) -> Void = { [weak self] event in
            guard let self, event.window !== self, !KeepAwakeManager.shared.isBusy else { return }
            if let anchor = self.anchor, let icon = Self.screenFrame(of: anchor),
               event.window === anchor.window || icon.contains(NSEvent.mouseLocation) { return }
            self.dismiss()
        }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: clicks, handler: outside) { monitors.append(monitor) }
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: clicks, handler: { outside($0); return $0 }) { monitors.append(monitor) }
    }
    
    private static func screenFrame(of view: NSView) -> NSRect? {
        view.window?.convertToScreen(view.convert(view.bounds, to: nil))
    }
}

/// Keeps the surface at the top of the panel.
struct MenuWindowContent<Content: View>: View {
    var margin: CGFloat
    var gap: CGFloat
    var content: Content
    
    var body: some View {
        content
            .background(RoundedRectangle(cornerRadius: Look.windowRadius, style: .continuous)
                .fill(.black)
                .shadow(color: .black.opacity(0.3), radius: 10, y: 4)) // under the surface, so it is not redrawn with the content
            .padding(.horizontal, margin)
            .padding(.top, gap)
            .frame(maxHeight: .infinity, alignment: .top)
    }
}

// MARK: - Settings Window
enum SettingsTab: String, CaseIterable {
    case general = "General", schedule = "Schedule", awake = "Keep Awake", shortcuts = "Shortcuts"
    
    var symbol: String {
        switch self {
        case .general: return "gearshape"
        case .schedule: return "clock"
        case .awake: return "cup.and.saucer"
        case .shortcuts: return "keyboard"
        }
    }
}

final class SettingsState: ObservableObject {
    @Published var tab = SettingsTab.general
}

/// The same surface as the menu bar window: one row of tabs, and a pane that is only as tall as what it holds.
struct SettingsView: View {
    static let width: CGFloat = 480
    @ObservedObject var state: SettingsState
    @ObservedObject var engine = NightFilterEngine.shared
    
    var body: some View {
        VStack(spacing: Look.large) {
            HStack(spacing: 4) {
                ForEach(SettingsTab.allCases, id: \.self) { tabButton($0) }
            }
            .frame(maxWidth: .infinity)
            .padding(.leading, 30) // the close button
            VStack(alignment: .leading, spacing: Look.small) {
                switch state.tab {
                case .general: GeneralPane()
                case .schedule: SchedulePane()
                case .awake: KeepAwakePane()
                case .shortcuts: ShortcutsPane()
                }
            }
        }
        .font(Look.body())
        .foregroundColor(.white)
        .padding([.horizontal, .bottom], Look.large)
        .padding(.top, Look.small)
        .frame(width: Self.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlowSurface(isOn: engine.isEnabled, warmth: engine.warmth, dimming: engine.dimming, radius: 0))
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }
    
    private func tabButton(_ tab: SettingsTab) -> some View {
        let isSelected = state.tab == tab
        return Button(action: { state.tab = tab }) {
            HStack(spacing: 6) {
                Image(systemName: tab.symbol).font(.system(size: 13)).accessibilityHidden(true)
                Text(tab.rawValue)
                    .font(.system(size: 12, weight: .semibold))
                    .fixedSize()
                    .hidden() // keeps the width, so the other tabs stay still
                    .overlay { Text(tab.rawValue).font(.system(size: 12, weight: isSelected ? .semibold : .regular)).fixedSize() }
            }
            .foregroundColor(isSelected ? .white : Look.quiet)
            .padding(.horizontal, 10)
            .frame(height: 34)
            .modifier(Card(fill: isSelected ? Look.selected : 0, radius: 11))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Rows that belong together, on one soft card.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    
    var body: some View {
        VStack(spacing: 0) { content }
            .padding(.horizontal, 14)
            .padding(.vertical, 4)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// A quiet symbol, a title with an optional explanation, and a control at the end.
struct SettingsRow<Control: View>: View {
    var title: String
    var detail: String?
    var symbol: String?
    @ViewBuilder var control: Control
    
    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 15))
                    .foregroundColor(Look.quiet)
                    .frame(width: 22)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                if let detail { SettingsNote(detail) }
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 6)
        .frame(minHeight: 40)
    }
}

struct SettingsNote: View {
    var text: String
    init(_ text: String) { self.text = text }
    
    var body: some View {
        Text(text)
            .font(Look.fine)
            .foregroundColor(Look.quiet)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The small button and the closed menu look the same.
struct Chip: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(Look.fine)
            .monospacedDigit()
            .foregroundColor(.white)
            .padding(.horizontal, 10)
            .frame(height: 26)
            .modifier(Card(fill: Look.card))
    }
}

/// A menu of choices that looks like the other buttons.
struct ChipMenu<Value: Hashable>: View {
    var title: String
    @Binding var value: Value
    var choices: [Value]
    var text: (Value) -> String
    
    var body: some View {
        Menu {
            Picker(title, selection: $value) {
                ForEach(choices, id: \.self) { Text(text($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Text(text(value)).modifier(Chip())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel(title)
        .accessibilityValue(text(value))
    }
}

struct GeneralPane: View {
    @ObservedObject var engine = NightFilterEngine.shared
    
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
    
    var body: some View {
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("NightShield").font(.system(size: 17, weight: .semibold))
                Text("Version \(version)").foregroundColor(Look.quiet)
            }
        }
        .padding(.leading, 4)
        .padding(.bottom, Look.small)
        SettingsGroup {
            SettingsRow(title: "Start at login", detail: "Open NightShield when you sign in to your Mac.", symbol: "power") {
                Toggle("Start at login", isOn: $engine.launchAtLogin).toggleStyle(TintSwitch(color: engine.switchColor))
            }
        }
    }
}

struct SchedulePane: View {
    @ObservedObject var engine = NightFilterEngine.shared
    
    var body: some View {
        SettingsGroup {
            SettingsRow(title: "Turn on automatically at night", detail: "Warms up gradually over 30 minutes.", symbol: "moon") {
                Toggle("Turn on automatically at night", isOn: $engine.scheduleEnabled).toggleStyle(TintSwitch(color: engine.switchColor))
            }
            if engine.scheduleEnabled {
                NightBars(start: engine.startHour * 60 + engine.startMinute, end: engine.endHour * 60 + engine.endMinute,
                          color: Look.tint(engine.warmth))
                    .padding(.vertical, Look.small)
                HStack(spacing: 4) {
                    time("From", hour: $engine.startHour, minute: $engine.startMinute)
                    Spacer()
                    time("To", hour: $engine.endHour, minute: $engine.endMinute)
                }
                .padding(.top, 4)
                .padding(.bottom, 10)
            }
        }
        if engine.scheduleEnabled {
            SettingsNote("If you turn the filter on yourself during the day, it stays on until you turn it off.")
                .padding(.horizontal, 14)
            Text("Tint")
                .font(Look.body(true))
                .padding(.horizontal, 14)
                .padding(.top, Look.small)
            SettingsGroup {
                tintRow("Warmth", value: \.warmth, range: 0.0...1.0, readout: "\(fullTintKelvin)K") { Look.tint($0) }
                tintRow("Dimming", value: \.dimming, range: 0.0...0.45, readout: "\(Int((engine.dimming * 100).rounded()))%") {
                    Look.tint(engine.warmth).opacity(1 - $0 * 0.45)
                }
            }
            SettingsNote("The same tint as in the menu bar window.")
                .padding(.horizontal, 14)
        }
    }
    
    /// The chosen tint itself, not the partial one shown while the schedule fades in.
    private var fullTintKelvin: Int {
        KelvinColorMath.rgbMultipliers(forWarmth: engine.warmth, dimming: engine.dimming).kelvin
    }
    
    private func tintRow(_ title: String, value: ReferenceWritableKeyPath<NightFilterEngine, Double>,
                         range: ClosedRange<Double>, readout: String, color: @escaping (Double) -> Color) -> some View {
        let binding = Binding(
            get: { engine[keyPath: value] },
            set: { new in engine.editScheduleTint { engine[keyPath: value] = new } }
        )
        return HStack(spacing: 12) {
            Text(title)
                .frame(width: 60, alignment: .leading)
                .accessibilityHidden(true)
            BarSlider(title, value: binding, range: range, bars: 100, color: color) { engine.isPreviewingTint = $0 }
            Text(verbatim: readout)
                .font(Look.fine)
                .monospacedDigit()
                .foregroundColor(Look.quiet)
                .frame(width: 44, alignment: .trailing)
        }
        .frame(height: 40)
    }
    
    private func time(_ title: String, hour: Binding<Int>, minute: Binding<Int>) -> some View {
        HStack(spacing: 4) {
            Text(title).padding(.trailing, 4)
            ChipMenu(title: "\(title) hour", value: hour, choices: Array(0..<24)) { String(format: "%02d", $0) }
            Text(":").foregroundColor(Look.quiet)
            ChipMenu(title: "\(title) minute", value: minute, choices: [0, 15, 30, 45]) { String(format: "%02d", $0) }
        }
    }
}

/// The day from noon to noon, a bar for every quarter of an hour. Lit bars are the hours with the tint.
struct NightBars: View {
    var start: Int
    var end: Int
    var color: Color
    
    var body: some View {
        Canvas { context, size in
            let count = 96
            for bar in 0..<count {
                let minute = (bar * 15 + 12 * 60) % (24 * 60)
                let isLit = start == end || (start < end ? minute >= start && minute < end : minute >= start || minute < end)
                let x = (size.width - 2) * Double(bar) / Double(count - 1)
                context.fill(Path(roundedRect: CGRect(x: x, y: 0, width: 2, height: size.height), cornerRadius: 1),
                             with: .color(isLit ? color : .white.opacity(0.2)))
            }
        }
        .frame(height: 20)
        .accessibilityHidden(true) // From and To say the same
    }
}

struct KeepAwakePane: View {
    @ObservedObject var awake = KeepAwakeManager.shared
    
    var body: some View {
        SettingsGroup {
            SettingsRow(title: "Turn Caffeine off after", detail: "Applies the next time you turn it on.", symbol: "cup.and.saucer") {
                ChipMenu(title: "Turn Caffeine off after", value: $awake.defaultCaffeineMinutes,
                         choices: [0] + KeepAwakeManager.defaultTimerChoices) { $0 == 0 ? "Never" : KeepAwakeManager.durationText($0) }
            }
        }
        SettingsGroup {
            SettingsRow(title: "Turn Lid Closed off on low battery", detail: "Your Mac then sleeps if the lid is shut.", symbol: "battery.25") {
                ChipMenu(title: "Turn Lid Closed off on low battery", value: $awake.lowBatteryLevel,
                         choices: LidGuard.thresholds) { "At \($0)%" }
            }
            SettingsRow(title: "Lid Closed without a password",
                        detail: awake.hasLidAccess ? "Covers only turning Lid Closed on and off."
                                                   : "macOS asks once, the next time you turn it on.",
                        symbol: "key") {
                if awake.hasLidAccess {
                    let isLocked = awake.isBusy || awake.mode == .closedLid
                    Button(action: { awake.removeLidAccess() }) { Text("Remove…").modifier(Chip()) }
                        .buttonStyle(.plain)
                        .disabled(isLocked)
                        .opacity(isLocked ? 0.4 : 1)
                } else {
                    Text("Not set up").foregroundColor(Look.quiet)
                }
            }
            if awake.needsGuard {
                SettingsRow(title: "Low-battery turn-off isn’t active", symbol: "exclamationmark.triangle") {
                    Button(action: { awake.startGuard() }) { Text("Turn On…").modifier(Chip()) }
                        .buttonStyle(.plain)
                        .disabled(awake.isBusy)
                }
                .foregroundColor(Look.warning)
            }
        }
    }
}

struct ShortcutsPane: View {
    var body: some View {
        group("Menu bar icon") {
            row("Open NightShield", ["Click"])
            row("Turn the filter on or off", ["Right-click"])
            row("Turn Caffeine on or off", ["⌥", "Click"])
        }
        group("Keyboard") {
            row("Reset the screen and quit, from any app", ["⌥", "⌘", "X"])
            row("Open Settings", ["⌘", ","])
        }
        .padding(.top, Look.small)
    }
    
    private func group<Rows: View>(_ title: String, @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: Look.small) {
            Text(title)
                .font(Look.body(true))
                .padding(.horizontal, 14)
            SettingsGroup(content: rows)
        }
    }
    
    private func row(_ title: String, _ keys: [String]) -> some View {
        SettingsRow(title: title) {
            HStack(spacing: 4) {
                ForEach(keys, id: \.self) { key in
                    Text(key)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .frame(minWidth: 24, minHeight: 24)
                        .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
            }
        }
    }
}

// MARK: - Question Window
/// Asks one question in the app's own look and waits for the answer.
final class QuestionWindow: NSPanel {
    override var canBecomeKey: Bool { true }
    
    /// The index of the pressed button. Return presses the first one, Esc the last.
    static func ask(_ title: String, _ text: String, buttons: [String]) -> Int {
        let window = QuestionWindow(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: QuestionView(title: title, text: text, buttons: buttons) {
            NSApp.stopModal(withCode: NSApplication.ModalResponse($0))
        })
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.isReleasedWhenClosed = false
        window.level = .modalPanel
        window.setAccessibilityLabel(title)
        window.contentView = host
        window.setContentSize(host.fittingSize)
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        let answer = NSApp.runModal(for: window).rawValue
        window.orderOut(nil)
        return buttons.indices.contains(answer) ? answer : buttons.count - 1
    }
}

struct QuestionView: View {
    var title: String
    var text: String
    var buttons: [String]
    var answer: (Int) -> Void
    @ObservedObject var engine = NightFilterEngine.shared
    
    var body: some View {
        VStack(alignment: .leading, spacing: Look.small) {
            Text(title).font(Look.title)
            Text(text)
                .foregroundColor(Look.quiet)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.bottom, Look.small)
            ForEach(buttons.indices, id: \.self) { index in
                let isMain = index == 0
                Button(action: { answer(index) }) {
                    Text(buttons[index])
                        .font(Look.body(isMain))
                        .foregroundColor(isMain ? .black : .white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .modifier(Card(fill: isMain ? 1 : Look.card, radius: 11, color: isMain ? Look.warning : .white))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(isMain ? .defaultAction : (index == buttons.count - 1 ? .cancelAction : nil))
            }
        }
        .font(Look.body())
        .foregroundColor(.white)
        .padding(Look.large)
        .frame(width: Look.width)
        .fixedSize(horizontal: false, vertical: true)
        .background(GlowSurface(isOn: engine.isEnabled, warmth: engine.warmth, dimming: engine.dimming))
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - AppDelegate & Menu Bar Controller
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var menuWindow: MenuWindow!
    private var settingsWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        
        // Two copies would fight over the screen colours
        if let id = Bundle.main.bundleIdentifier,
           NSRunningApplication.runningApplications(withBundleIdentifier: id).contains(where: { $0 != .current }) {
            exit(0)
        }
        LaunchAtLoginManager.repairPathIfNeeded()
        EmergencyHotKey.register()
        installMainMenu()
        
        let engine = NightFilterEngine.shared
        let awake = KeepAwakeManager.shared
        
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            updateStatusBarIcon()
            button.action = #selector(handleStatusItemClick(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.target = self
        }
        
        menuWindow = MenuWindow(content: NightShieldPopoverView(openSettings: { [weak self] in self?.showSettings() },
                                                                quit: { [weak self] in self?.quit() }))
        
        engine.onStateChange = { [weak self] in
            self?.updateStatusBarIcon()
        }
        awake.onStateChange = { [weak self] in
            self?.updateStatusBarIcon()
        }
        
        engine.applyHardwareGamma()
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        CGDisplayRestoreColorSyncSettings()
        KeepAwakeManager.shared.cleanupBeforeTermination()
    }
    
    /// Never visible in a menu bar app, but gives the window and Settings their standard ⌘, ⌘W and ⌘Q.
    private func installMainMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit NightShield", action: #selector(quit), keyEquivalent: "q").target = self
        let root = NSMenuItem()
        root.submenu = menu
        let main = NSMenu()
        main.addItem(root)
        NSApp.mainMenu = main
    }
    
    @objc private func quit() {
        menuWindow.dismiss() // it would cover the question about Lid Closed
        AppTerminationHelper.requestQuit(isEmergency: false)
    }
    
    @objc private func showSettings() {
        menuWindow.dismiss()
        if settingsWindow == nil {
            let host = NSHostingController(rootView: SettingsView(state: SettingsState()))
            host.sizingOptions = [.preferredContentSize]
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] } // the tabs sit beside the close button
            let window = NSWindow(contentViewController: host)
            window.title = "NightShield Settings"
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = .black
            [NSWindow.ButtonType.miniaturizeButton, .zoomButton].forEach { window.standardWindowButton($0)?.isHidden = true }
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }
    
    private func updateStatusBarIcon() {
        guard let button = statusItem.button else { return }
        let isFilterOn = NightFilterEngine.shared.isEnabled
        let awakeMode = KeepAwakeManager.shared.mode
        // Every caller is on the main thread
        MainActor.assumeIsolated {
            button.image = StatusBarIconRenderer.makeStatusImage(filterEnabled: isFilterOn, awakeMode: awakeMode)
        }
        button.toolTip = "NightShield: filter \(isFilterOn ? "on" : "off"), keep awake: \(awakeMode.shortTitle)"
    }
    
    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        
        // Right-click: Quick-toggle Night Shift filter
        if event.type == .rightMouseUp {
            NightFilterEngine.shared.toggleManual()
            return
        }
        
        // Option + Left-click: Quick-toggle Caffeine (Screen Awake)
        if event.modifierFlags.contains(.option) {
            KeepAwakeManager.shared.toggleCaffeineQuick()
            return
        }
        
        if menuWindow.isOpen {
            menuWindow.dismiss()
        } else if let button = statusItem.button {
            // Refresh values that change while the window is closed (display count, schedule window)
            NightFilterEngine.shared.objectWillChange.send()
            KeepAwakeManager.shared.refreshGuardState()
            menuWindow.show(below: button)
        }
    }
}

// MARK: - Main Entry Point
@main
struct NightShieldApp {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        // NSApplication holds its delegate weakly
        withExtendedLifetime(delegate) { app.run() }
    }
}
