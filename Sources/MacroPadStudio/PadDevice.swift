import Foundation
import IOKit
import IOKit.hid

final class PadDevice: ObservableObject {
    static let vendorID = 0x1189
    static let productID = 0x8840

    @Published var connected = false
    @Published var status = ""
    @Published var busy = false

    private var manager: IOHIDManager
    private var device: IOHIDDevice?
    private let queue = DispatchQueue(label: "pad.send")

    init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let match: [String: Any] = [
            kIOHIDVendorIDKey: PadDevice.vendorID,
            kIOHIDProductIDKey: PadDevice.productID,
            kIOHIDPrimaryUsagePageKey: 0xFF00,
        ]
        IOHIDManagerSetDeviceMatching(manager, match as CFDictionary)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, dev in
            let s = Unmanaged<PadDevice>.fromOpaque(ctx!).takeUnretainedValue()
            s.attach(dev)
        }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, dev in
            let s = Unmanaged<PadDevice>.fromOpaque(ctx!).takeUnretainedValue()
            s.detach(dev)
        }, me)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        if r != kIOReturnSuccess { status = "Accès HID refusé (code \(r))" }
    }

    private func attach(_ dev: IOHIDDevice) {
        device = dev
        connected = true
        status = "Appareil connecté"
    }

    private func detach(_ dev: IOHIDDevice) {
        if device == dev { device = nil }
        connected = false
        status = "Appareil débranché"
    }

    /// Envoie les trames (64 octets, premier octet = report ID 3).
    func send(_ frames: [[UInt8]], fullFrame: Bool, done: @escaping (String) -> Void) {
        guard let dev = device else { done("Aucun appareil connecté"); return }
        busy = true
        queue.async {
            let open = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
            var error: String?
            if open != kIOReturnSuccess {
                error = "Ouverture impossible (0x\(String(UInt32(bitPattern: open), radix: 16)))"
            } else {
                for f in frames {
                    var buf = f
                    if fullFrame { buf.insert(0x03, at: 0) }   // ID + 64 octets
                    let r = buf.withUnsafeBufferPointer {
                        IOHIDDeviceSetReport(dev, kIOHIDReportTypeOutput, 3, $0.baseAddress!, $0.count)
                    }
                    if r != kIOReturnSuccess {
                        error = "Échec d'envoi (0x\(String(UInt32(bitPattern: r), radix: 16)))"
                        break
                    }
                    usleep(20_000)
                }
                IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
            }
            DispatchQueue.main.async {
                self.busy = false
                done(error ?? "Programmé ✓ (\(frames.count) trames)")
            }
        }
    }
}
