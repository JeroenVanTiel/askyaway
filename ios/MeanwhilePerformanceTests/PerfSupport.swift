import Darwin
import Foundation
import XCTest
import MeanwhileKit

/// Shared helpers for the device performance tests (MeanwhilePerformance scheme). Thresholds are
/// asserted only on a real device (`PerfSupport.isDevice`); the simulator just reports numbers.
enum PerfSupport {
    static var isDevice: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return true
        #endif
    }

    /// Fixture place file copied into this test bundle (devices cannot read the repository).
    static func placeFile(_ name: String) throws -> PlaceFile {
        let url = try XCTUnwrap(Bundle(for: BundleToken.self).url(forResource: name, withExtension: "json"), name)
        return try JSONDecoder().decode(PlaceFile.self, from: Data(contentsOf: url))
    }

    /// Current physical memory footprint of this process in bytes (what the OS counts against
    /// app and extension memory limits).
    static func footprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    static func milliseconds(_ work: () -> Void) -> Double {
        let start = DispatchTime.now().uptimeNanoseconds
        work()
        return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
    }
}

private final class BundleToken {}

/// Median and worst of a set of samples, printed with a "PERF" prefix and attached to the result.
struct PerfReport {
    var name: String
    var unit: String
    var samples: [Double]

    var sorted: [Double] { samples.sorted() }
    var median: Double { sorted.isEmpty ? .nan : sorted[sorted.count / 2] }
    var worst: Double { sorted.last ?? .nan }

    var summary: String {
        let list = samples.map { String(format: "%.1f", $0) }.joined(separator: ", ")
        return String(format: "PERF %@: median %.1f %@, worst %.1f %@ (n=%d: %@)", name, median, unit, worst, unit, samples.count, list)
    }

    func attach(to test: XCTestCase) {
        print(summary)
        let attachment = XCTAttachment(string: summary)
        attachment.name = name
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }
}
