#if DEBUG || PERF_SEED
import Darwin
import Foundation
import SwiftUI

/// Cold-start measurement for NFR-001 (T067): milliseconds from process start (kernel start time)
/// to the first frame of the main screen showing a place with cached data. Exposed to UI tests as
/// the label of an invisible accessibility element, `perf.launchMs`. Not in Release builds.
enum LaunchClock {
    static let processStart: Date? = {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, u_int(mib.count), &info, &size, nil, 0) == 0 else { return nil }
        let tv = info.kp_proc.p_un.__p_starttime
        return Date(timeIntervalSince1970: Double(tv.tv_sec) + Double(tv.tv_usec) / 1_000_000)
    }()

    static func millisecondsSinceStart(at date: Date = Date()) -> Int? {
        processStart.map { Int((date.timeIntervalSince($0) * 1000).rounded()) }
    }
}

/// Records the launch time once, when the main screen first shows a place with cached data.
struct LaunchProbe: View {
    var ready: Bool
    @State private var milliseconds: Int?

    var body: some View {
        Text(verbatim: milliseconds.map(String.init) ?? "")
            .font(.system(size: 1))
            .opacity(0.01)
            .frame(width: 1, height: 1)
            .accessibilityIdentifier("perf.launchMs")
            .accessibilityLabel(Text(verbatim: milliseconds.map(String.init) ?? "pending"))
            .onAppear { record() }
            .onChange(of: ready) { _, _ in record() }
    }

    private func record() {
        guard ready, milliseconds == nil else { return }
        // Measure at the next main-queue turn, after this frame is committed.
        DispatchQueue.main.async { milliseconds = LaunchClock.millisecondsSinceStart() }
    }
}
#endif
