import Foundation
import IOKit
import IOKit.hid

// Constants matching the Python macimu library
private let IMU_REPORT_LEN = 22
private let IMU_DATA_OFF = 6
private let ACCEL_SCALE = 65536.0
private let REPORT_BUF_SZ = 4096
private let REPORT_INTERVAL_US: Int32 = 1000  // 1ms

private let PAGE_VENDOR = 0xFF00
private let USAGE_ACCEL = 3

struct AccelReading {
    let x: Double
    let y: Double
    let z: Double
    let magnitude: Double
    let delta: Double
    let rawHex: String
    let reportLength: Int
    let reportCount: Int
}

final class KnockDetector {
    var onKnock: (() -> Void)?
    var onReading: ((AccelReading) -> Void)?
    var onStatus: ((String) -> Void)?

    var threshold: Double = 0.15  // g-force magnitude threshold
    var cooldown: TimeInterval = 0.3

    private var device: IOHIDDevice?
    private var reportBuffer: UnsafeMutablePointer<UInt8>?
    private var lastKnockTime: Date = .distantPast
    var knockCount: Int = 0
    private var reportCount: Int = 0

    // High-pass filter state (removes gravity, keeps impacts)
    private let hpAlpha = 0.95
    private var hpPrevRaw = (x: 0.0, y: 0.0, z: 0.0)
    private var hpPrevOut = (x: 0.0, y: 0.0, z: 0.0)
    private var hpInitialized = false

    private var peakMagnitude: Double = 0

    func start() {
        // Step 1: Wake SPU drivers by setting properties on AppleSPUHIDDriver
        wakeDrivers()

        // Step 2: Find and open the accelerometer device (AppleSPUHIDDevice with usage=3)
        guard let device = findAccelerometer() else {
            postStatus("Your Mac does not support Knocking.\nTo initiate a Ring, click the ✊ in the menubar and click \"Trigger Ring\".")
            return
        }
        self.device = device

        // Step 3: Open device
        let kr = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone))
        guard kr == kIOReturnSuccess else {
            postStatus("ERROR: IOHIDDeviceOpen failed (\(kr))")
            return
        }

        // Step 4: Allocate persistent report buffer
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: REPORT_BUF_SZ)
        buf.initialize(repeating: 0, count: REPORT_BUF_SZ)
        self.reportBuffer = buf

        // Step 5: Register callback
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(
            device, buf, REPORT_BUF_SZ, reportCallback, context
        )

        // Step 6: Schedule with run loop
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)

        postStatus("Accelerometer active — knock on your MacBook!")
    }

    func stop() {
        if let dev = device {
            IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
        if let buf = reportBuffer {
            buf.deallocate()
        }
        reportBuffer = nil
    }

    // MARK: - Driver Wake

    private func wakeDrivers() {
        guard let matching = IOServiceMatching("AppleSPUHIDDriver") else {
            postStatus("WARNING: Could not create AppleSPUHIDDriver matching")
            return
        }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else {
            postStatus("WARNING: No AppleSPUHIDDriver services found (\(kr))")
            return
        }
        defer { IOObjectRelease(iterator) }

        var driverCount = 0
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            // Enable sensor reporting and power, set report interval
            setRegistryProperty(service, key: "SensorPropertyReportingState", value: 1)
            setRegistryProperty(service, key: "SensorPropertyPowerState", value: 1)
            setRegistryProperty(service, key: "ReportInterval", value: REPORT_INTERVAL_US)
            driverCount += 1
        }
        postStatus("Woke \(driverCount) SPU driver(s)")
    }

    private func setRegistryProperty(_ service: io_service_t, key: String, value: Int32) {
        let cfKey = key as CFString
        var val = value
        guard let cfVal = CFNumberCreate(kCFAllocatorDefault, .sInt32Type, &val) else { return }
        IORegistryEntrySetCFProperty(service, cfKey, cfVal)
    }

    // MARK: - Device Discovery

    private func findAccelerometer() -> IOHIDDevice? {
        guard let matching = IOServiceMatching("AppleSPUHIDDevice") else { return nil }

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator)
        guard kr == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }

            // Read PrimaryUsagePage and PrimaryUsage
            let usagePage = registryInt(service, key: kIOHIDPrimaryUsagePageKey as String)
            let usage = registryInt(service, key: kIOHIDPrimaryUsageKey as String)

            if usagePage == PAGE_VENDOR && usage == USAGE_ACCEL {
                let device = IOHIDDeviceCreate(kCFAllocatorDefault, service)
                IOObjectRelease(service)
                if let device = device {
                    postStatus("Found accelerometer (usage=\(usage) page=0x\(String(format: "%X", usagePage)))")
                    return device
                }
            }
            IOObjectRelease(service)
        }
        return nil
    }

    private func registryInt(_ service: io_service_t, key: String) -> Int {
        let cfKey = key as CFString
        guard let ref = IORegistryEntryCreateCFProperty(service, cfKey, kCFAllocatorDefault, 0) else {
            return -1
        }
        let val = ref.takeRetainedValue()
        if let num = val as? NSNumber {
            return num.intValue
        }
        return -1
    }

    // MARK: - Report Handling

    fileprivate func handleReport(_ report: UnsafeMutablePointer<UInt8>, length: CFIndex) {
        reportCount += 1

        let len = Int(length)

        // Only process reports of the expected length
        guard len == IMU_REPORT_LEN else { return }

        let rawHex = (0..<len).map { String(format: "%02x", report[$0]) }.joined(separator: " ")

        // Extract x/y/z as int32 LE from bytes 6-17
        let o = IMU_DATA_OFF
        let x = readInt32LE(report, offset: o)
        let y = readInt32LE(report, offset: o + 4)
        let z = readInt32LE(report, offset: o + 8)

        let ax = Double(x) / ACCEL_SCALE
        let ay = Double(y) / ACCEL_SCALE
        let az = Double(z) / ACCEL_SCALE

        // High-pass filter to remove gravity (same as Python macimu)
        let hx: Double, hy: Double, hz: Double
        if !hpInitialized {
            hpPrevRaw = (ax, ay, az)
            hpPrevOut = (0, 0, 0)
            hpInitialized = true
            hx = 0; hy = 0; hz = 0
        } else {
            hx = hpAlpha * (hpPrevOut.x + ax - hpPrevRaw.x)
            hy = hpAlpha * (hpPrevOut.y + ay - hpPrevRaw.y)
            hz = hpAlpha * (hpPrevOut.z + az - hpPrevRaw.z)
            hpPrevRaw = (ax, ay, az)
            hpPrevOut = (hx, hy, hz)
        }

        // Filtered magnitude (gravity removed — should be ~0 when still, spikes on impact)
        let magnitude = sqrt(hx * hx + hy * hy + hz * hz)

        if magnitude > peakMagnitude {
            peakMagnitude = magnitude
        }

        let reading = AccelReading(
            x: hx, y: hy, z: hz,
            magnitude: magnitude, delta: peakMagnitude,
            rawHex: rawHex, reportLength: len, reportCount: reportCount
        )

        DispatchQueue.main.async { [weak self] in
            self?.onReading?(reading)
        }

        if magnitude > threshold {
            let now = Date()
            if now.timeIntervalSince(lastKnockTime) > cooldown {
                lastKnockTime = now
                knockCount += 1
                DispatchQueue.main.async { [weak self] in
                    self?.onKnock?()
                }
            }
        }
    }

    private func readInt32LE(_ ptr: UnsafeMutablePointer<UInt8>, offset: Int) -> Int32 {
        var value: Int32 = 0
        memcpy(&value, ptr + offset, 4)
        return Int32(littleEndian: value)
    }

    private func postStatus(_ msg: String) {
        print("[RingMyMac] \(msg)")
        DispatchQueue.main.async { [weak self] in
            self?.onStatus?(msg)
        }
    }
}

// C callback
private func reportCallback(
    context: UnsafeMutableRawPointer?,
    result: IOReturn,
    sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType,
    reportID: UInt32,
    report: UnsafeMutablePointer<UInt8>,
    reportLength: CFIndex
) {
    guard let context = context else { return }
    let detector = Unmanaged<KnockDetector>.fromOpaque(context).takeUnretainedValue()
    detector.handleReport(report, length: reportLength)
}
