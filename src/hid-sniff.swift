// Logs every HID input report from the DJI Mic Mini receiver (VID 0x2ca3).
import Foundation
import IOKit.hid

let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
IOHIDManagerSetDeviceMatching(mgr, [kIOHIDVendorIDKey: 0x2ca3] as CFDictionary)

let valueCB: IOHIDValueCallback = { _, _, _, value in
    let el = IOHIDValueGetElement(value)
    let page = IOHIDElementGetUsagePage(el), usage = IOHIDElementGetUsage(el)
    let v = IOHIDValueGetIntegerValue(value)
    let ts = String(format: "%.3f", Date().timeIntervalSince1970)
    print("\(ts) VALUE page=0x\(String(page, radix: 16)) usage=0x\(String(usage, radix: 16)) value=\(v)")
    fflush(stdout)
}
IOHIDManagerRegisterInputValueCallback(mgr, valueCB, nil)
let reportCB: IOHIDReportCallback = { _, _, _, _, rid, rpt, len in
    let bytes = (0..<len).map { String(format: "%02x", rpt[$0]) }.joined(separator: " ")
    print(String(format: "%.3f", Date().timeIntervalSince1970) + " REPORT id=0x\(String(rid, radix: 16)) len=\(len) [\(bytes)]")
    fflush(stdout)
}
// report callback disabled: it suppressed value callbacks
_ = reportCB
IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
let r = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
print("open result: \(r) (0 = ok)"); fflush(stdout)
if let devs = IOHIDManagerCopyDevices(mgr) as? Set<IOHIDDevice> { print("devices matched: \(devs.count)") }
fflush(stdout)
CFRunLoopRun()
