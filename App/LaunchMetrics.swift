import Foundation
import QuartzCore
import os

/// Launch timing, logged only with the `-measureLaunch` launch argument (performance checks; costs
/// nothing otherwise). Read with:
/// `xcrun simctl spawn <sim> log show --last 2m --style compact --predicate 'subsystem == "com.laflabs.cal"'`
///
/// Always on (cheap): one signpost interval per launch phase (`launch` › `dataOpen`, Instruments ›
/// os_signpost) and one log line with the time to the first frame with data (diagnostics export).
enum LaunchMetrics {
    static let enabled = ProcessInfo.processInfo.arguments.contains("-measureLaunch")
    /// `-launchRun <token>` (tools/perf/measure-launch.sh): echoed in the launch-ms line, so the
    /// script never takes an earlier launch's line for this one (RL-7).
    private static let run = enabled ? UserDefaults.standard.string(forKey: "launchRun") ?? "-" : "-"
    /// "live" or "sample": logged so CI can check that Release ignores `-useSampleData` (RL-12).
    static var store = "live"
    private static let log = Diagnostics.logger(.launch)
    static let signposter = Diagnostics.signposter(.launch)
    private static var launchInterval: OSSignpostIntervalState?

    /// From `CalApp.init` to the first frame with data.
    static func beginLaunch() {
        launchInterval = signposter.beginInterval("launch")
    }
    private static var marks: [(String, Double)] = []
    private static var framed: Set<String> = []

    /// Milliseconds since the process started (kernel start time, so it includes dyld and static init).
    static func sinceProcessStart() -> Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0 else { return 0 }
        let start = info.kp_proc.p_starttime
        var now = timeval()
        gettimeofday(&now, nil)
        return Double(now.tv_sec - start.tv_sec) * 1000 + Double(now.tv_usec - start.tv_usec) / 1000
    }

    static func mark(_ name: String) {
        guard enabled else { return }
        marks.append((name, sinceProcessStart()))
    }

    /// The window's first committed frame (the launch background while the store opens).
    static func firstFrame() { frame("firstFrame", report: false) }

    /// The first committed frame that shows a page with data: logs every mark, once.
    static func contentFrame() { frame("contentFrame", report: true) }

    private static func frame(_ name: String, report: Bool) {
        if report, let interval = launchInterval {
            launchInterval = nil
            DispatchQueue.main.async {
                signposter.endInterval("launch", interval)
                log.notice("launch: content on screen \(sinceProcessStart(), format: .fixed(precision: 0), privacy: .public) ms after process start")
            }
        }
        guard enabled, framed.insert(name).inserted else { return }
        DispatchQueue.main.async {
            CATransaction.begin()
            CATransaction.setCompletionBlock {
                mark(name)
                guard report else { return }
                let line = marks.map { "\($0.0)=\(String(format: "%.1f", $0.1))" }.joined(separator: " ")
                log.notice("launch-ms run=\(run, privacy: .public) store=\(store, privacy: .public) \(line, privacy: .public)")
            }
            CATransaction.commit()
        }
    }
}
