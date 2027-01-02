import UIKit
import Darwin

final class Meter: NSObject {
    private var link: CADisplayLink?
    private var previous: Double?
    private var origin: Double?
    private var cold: Double?
    private var ready = false
    private var plant = false
    private var planted = false
    private var samples = [[Double]](repeating: [], count: 4)
    private var late = [Int](repeating: 0, count: 4)
    private var hz: Double = 0
    private var peak: Double = 0
    private var nextMemory: Double = 0

    private func launchTime() -> Double? {
        var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        var proc = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        guard sysctl(&query, 4, &proc, &size, nil, 0) == 0 else { return nil }
        let start = proc.kp_proc.p_starttime
        return Double(start.tv_sec) + Double(start.tv_usec) / 1e6
    }

    func firstScreen() {
        ready = true
        observeFrames()
    }

    private func observeFrames() {
        if link != nil { return }
        let display = CADisplayLink(target: self, selector: #selector(sampleFrame(_:)))
        // MeasureModule runs both entry points on the main queue.
        let rate = MainActor.assumeIsolated { Float(UIScreen.main.maximumFramesPerSecond) }
        display.preferredFrameRateRange = CAFrameRateRange(minimum: min(60, rate), maximum: rate, preferred: rate)
        display.add(to: .main, forMode: .common)
        link = display
    }

    func startSampling(_ pause: Bool) {
        stopSampling()
        samples = [[Double]](repeating: [], count: 4)
        late = [Int](repeating: 0, count: 4)
        peak = 0
        plant = pause
        planted = false
        origin = CACurrentMediaTime()
        nextMemory = 0
        observeFrames()
    }

    @objc private func sampleFrame(_ display: CADisplayLink) {
        let stamp = display.timestamp
        if ready && cold == nil {
            ready = false
            if let start = launchTime() { cold = (Date().timeIntervalSince1970 - start) * 1000 }
            if origin == nil { stopSampling(); return }
        }
        guard let start = origin else { return }
        defer { previous = stamp }
        let interval = display.targetTimestamp - stamp
        guard let last = previous, interval > 0 else { return }
        let elapsed = last - start
        guard elapsed >= 0 && elapsed < 60 else { return }
        let part = elapsed < 24 ? 0 : elapsed < 32 ? 1 : elapsed < 40 ? 2 : 3
        let ms = (stamp - last) * 1000
        hz = 1 / interval
        samples[part].append(ms)
        if ms > interval * 1000 + 0.1 { late[part] += 1 }
        if elapsed >= nextMemory {
            nextMemory = elapsed + 1
            var info = task_vm_info_data_t()
            var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                    task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
                }
            }
            if status == KERN_SUCCESS { peak = max(peak, Double(info.phys_footprint) / 1048576) }
        }
        if plant && !planted && elapsed >= 26 {
            planted = true
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    func finishReport() -> String {
        stopSampling()
        var lines = [String(format: "iOS CADisplayLink · %.1f Hz", hz)]
        lines.append("First Today frame: " + (cold.map { String(format: "%.0f ms", $0) } ?? "unavailable"))
        lines.append(String(format: "Peak sampled footprint: %.1f MiB", peak))
        if planted { lines.append("200 ms test pause in Scroll") }
        let total = samples.reduce(0) { $0 + $1.count }
        if let worst = samples.compactMap({ $0.max() }).max() {
            let count = late.reduce(0, +)
            lines.append("Overall · \(total) frames")
            lines.append(String(format: "Late %.1f%% (%d) · worst %.2f ms", 100 * Double(count) / Double(total), count, worst))
        } else {
            lines.append("Overall: no frames")
        }
        for (i, name) in ["Wisp", "Scroll", "Pencil", "Sheet"].enumerated() {
            let values = samples[i].sorted()
            let n = values.count
            if n == 0 { lines.append("\(name): no frames"); continue }
            let median = (values[(n-1)/2] + values[n/2]) / 2
            lines.append("\(name) · \(n) frames")
            lines.append(String(format: "Median %.2f · p95 %.2f · worst %.2f ms", median, values[Int(ceil(Double(n) * 0.95))-1], values[n-1]))
            lines.append(String(format: "Late %.1f%% (%d)", 100 * Double(late[i]) / Double(n), late[i]))
        }
        return lines.joined(separator: "\n")
    }

    func stopSampling() {
        link?.invalidate()
        link = nil
        previous = nil
        origin = nil
    }
}
