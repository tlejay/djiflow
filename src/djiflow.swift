// djiflow — press the DJI Mic Mini TX "link" button to drive Wispr Flow.
// The receiver reports the link button as Consumer "Volume Up" (page 0x0C, usage 0xE9).
//   press 1: (optionally) focus TARGET_APP, send Wispr hands-free shortcut (Fn+Space) -> recording
//   press 2: send Fn+Space again -> stop; wait for Wispr to paste (pasteboard change) -> Return
import Foundation
import IOKit.hid
import AppKit

// ---- config (env overrides) ----
let env = ProcessInfo.processInfo.environment
let targetApp = env["DJIFLOW_APP"] ?? ""                 // bundle id or app name; empty = stay in current app
let pressEnter = (env["DJIFLOW_ENTER"] ?? "1") != "0"
let pasteTimeout = Double(env["DJIFLOW_PASTE_TIMEOUT"] ?? "60") ?? 60
let soundName = env["DJIFLOW_SOUND"] ?? "Glass"            // macOS system sound; "" = silent
let enterDelay = Double(env["DJIFLOW_ENTER_DELAY"] ?? "0.6") ?? 0.6   // wait after paste before Return
let startDelay = Double(env["DJIFLOW_START_DELAY"] ?? "0.3") ?? 0.3   // let the start beep finish before Wispr listens
let seize = (env["DJIFLOW_SEIZE"] ?? "1") != "0"         // swallow the volume-up so Mac volume doesn't change

func log(_ s: String) { print(ISO8601DateFormatter().string(from: Date()) + " " + s); fflush(stdout) }

// ---- key synthesis ----
let src = CGEventSource(stateID: .hidSystemState)
func post(_ e: CGEvent?) { e?.post(tap: .cghidEventTap); usleep(15_000) }

func fnSpace() {
    // Fn down
    let fnDown = CGEvent(keyboardEventSource: src, virtualKey: 63, keyDown: true)
    fnDown?.type = .flagsChanged; fnDown?.flags = .maskSecondaryFn; post(fnDown)
    let spDown = CGEvent(keyboardEventSource: src, virtualKey: 49, keyDown: true)
    spDown?.flags = .maskSecondaryFn; post(spDown)
    let spUp = CGEvent(keyboardEventSource: src, virtualKey: 49, keyDown: false)
    spUp?.flags = .maskSecondaryFn; post(spUp)
    let fnUp = CGEvent(keyboardEventSource: src, virtualKey: 63, keyDown: false)
    fnUp?.type = .flagsChanged; fnUp?.flags = []; post(fnUp)
}

func pressReturn() {
    post(CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: true))
    post(CGEvent(keyboardEventSource: src, virtualKey: 36, keyDown: false))
}

func isTargetFrontmost() -> Bool {
    guard let f = NSWorkspace.shared.frontmostApplication else { return false }
    return f.bundleIdentifier == targetApp || f.localizedName == targetApp
}

func focusTarget() {
    guard !targetApp.isEmpty else { return }
    // Fast path: target already in front (the usual case) -> no app switch, no settle wait.
    if isTargetFrontmost() { log("frontmost: already \(targetApp)"); return }
    // NSRunningApplication.activate() is ignored for background (LaunchAgent) processes on macOS 14+;
    // LaunchServices via `open` reliably brings the app to the front.
    let isBundleId = targetApp.contains(".") && !targetApp.hasSuffix(".app")
    let p = Process(); p.launchPath = "/usr/bin/open"
    p.arguments = isBundleId ? ["-b", targetApp] : ["-a", targetApp]
    try? p.run(); p.waitUntilExit()
    // wait until it is actually frontmost (max ~2s), then a short settle so the text field has focus
    for _ in 0..<40 { if isTargetFrontmost() { break }; usleep(50_000) }
    usleep(150_000)
    log("frontmost: \(NSWorkspace.shared.frontmostApplication?.bundleIdentifier ?? "?") (switched)")
}

// ---- feedback sounds: start and stop use different system sounds ----
let busySoundName = env["DJIFLOW_BUSY_SOUND"] ?? "Tink"     // press ignored while Wispr is still transcribing
let noPermSoundName = env["DJIFLOW_NOPERM_SOUND"] ?? "Basso" // Accessibility permission missing: keys can't be sent
let stopSoundName = env["DJIFLOW_STOP_SOUND"] ?? "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/SentMessage.caf"
var playing: [NSSound] = []   // keep references alive while playing
func play(_ name: String, times: Int = 1) {
    guard !name.isEmpty else { return }
    for i in 0..<times {
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.22) {
            // name = system sound name (e.g. "Glass") or an absolute file path
            let base = name.hasPrefix("/") ? NSSound(contentsOfFile: name, byReference: true) : NSSound(named: NSSound.Name(name))
            guard let snd = base?.copy() as? NSSound else { log("sound not found: \(name)"); return }
            snd.volume = 1.0; playing.append(snd); snd.play()
            if playing.count > 8 { playing.removeFirst(playing.count - 8) }
        }
    }
}

// ---- state machine ----
enum Phase { case idle, recording, finishing }   // finishing = stopped, waiting for Wispr to paste
var phase = Phase.idle
var recording: Bool { phase == .recording }
var generation = 0

// Wispr Flow history: a row reaching status 'formatted' means the transcript is ready/pasted.
let wisprDB = NSHomeDirectory() + "/Library/Application Support/Wispr Flow/flow.sqlite"
func sqlite(_ q: String) -> String {
    let p = Process(); p.launchPath = "/usr/bin/sqlite3"; p.arguments = ["-readonly", wisprDB, q]
    let out = Pipe(); p.standardOutput = out; p.standardError = Pipe()
    do { try p.run() } catch { return "" }
    p.waitUntilExit()
    return String(data: out.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
}
func wisprMaxRowId() -> Int { Int(sqlite("select ifnull(max(rowid),0) from History;")) ?? 0 }
func wisprFormattedSince(_ row: Int) -> Bool {
    (Int(sqlite("select count(*) from History where rowid > \(row) and status = 'formatted';")) ?? 0) > 0
}
var lastPress = Date.distantPast
var recordStart = Date()

func onLinkButton() {
    if Date().timeIntervalSince(lastPress) < 0.6 { return }   // debounce
    lastPress = Date()
    // Without Accessibility the synthetic keys are dropped silently: warn instead of pretending to work.
    if !AXIsProcessTrusted() {
        log("press ignored: Accessibility permission missing (System Settings > Privacy & Security > Accessibility)")
        play(noPermSoundName, times: 2)
        return
    }
    switch phase {
    case .finishing:
        // Wispr is still transcribing: never start a new take here (that used to swallow the Return)
        log("press ignored: still waiting for Wispr to paste")
        play(busySoundName)
    case .idle:
        log("start: focus + Fn+Space")
        generation += 1
        phase = .recording
        play(soundName)
        // run focus + shortcut off the main thread so the beeps aren't blocked; start after the beeps
        let t0 = Date()
        recordStart = t0
        DispatchQueue.global().asyncAfter(deadline: .now() + startDelay) {
            focusTarget(); fnSpace()
            log(String(format: "recording after %.2fs", Date().timeIntervalSince(t0)))
        }
    case .recording:
        let spoke = String(format: "%.1f", Date().timeIntervalSince(recordStart))
        log("stop: Fn+Space after speaking \(spoke)s, waiting for Wispr to finish")
        generation += 1
        let gen = generation
        let before = NSPasteboard.general.changeCount
        let rowBefore = wisprMaxRowId()
        fnSpace()
        play(stopSoundName)
        guard pressEnter else { phase = .idle; return }
        phase = .finishing
        DispatchQueue.global().async {
            let started = Date(), deadline = started.addingTimeInterval(pasteTimeout)
            var reason = ""
            while Date() < deadline && gen == generation {
                if NSPasteboard.general.changeCount != before { reason = "clipboard"; break }
                if wisprFormattedSince(rowBefore) { reason = "wispr history"; break }
                usleep(300_000)
            }
            let waited = String(format: "%.1f", Date().timeIntervalSince(started))
            if reason.isEmpty {
                DispatchQueue.main.async { if gen == generation { phase = .idle }; log("no finish signal after \(waited)s (spoke \(spoke)s), skip Return") }
                return
            }
            usleep(useconds_t(enterDelay * 1_000_000))
            DispatchQueue.main.async {
                guard gen == generation else { return }
                pressReturn(); phase = .idle
                log("done (\(reason) after \(waited)s, spoke \(spoke)s) -> Return +\(enterDelay)s")
            }
        }
    }
}

// ---- HID ----
let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x2ca3, kIOHIDProductIDKey: 0x4011] as CFDictionary)
IOHIDManagerRegisterInputValueCallback(mgr, { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    if IOHIDElementGetUsagePage(el) == 0x0C && IOHIDElementGetUsage(el) == 0xE9 && IOHIDValueGetIntegerValue(value) == 1 {
        onLinkButton()
    }
}, nil)
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
var r = IOHIDManagerOpen(mgr, IOOptionBits(seize ? kIOHIDOptionsTypeSeizeDevice : kIOHIDOptionsTypeNone))
if r != kIOReturnSuccess && seize {
    log("seize failed (\(r)), falling back to shared mode — Mac volume will still change")
    r = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
}
log("djiflow ready (open=\(r), seize=\(seize), app='\(targetApp)', enter=\(pressEnter)). Accessibility trusted: \(AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary))")
if !AXIsProcessTrusted() { play(noPermSoundName, times: 2) }
CFRunLoopRun()
