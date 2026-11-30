// Timing checks that hold up when the machine is busy: they count the CPU time the work used, not the wall
// time it took, so a test is not failed by waiting for a turn behind other builds.
import Darwin
import Testing

public enum CPUTime {
    /// The CPU time the calling thread has used, in seconds. For work that runs without suspending.
    public static func thread() -> Double { read(CLOCK_THREAD_CPUTIME_ID) }

    /// The CPU seconds `work` used on this thread, run at the highest quality of service so the system keeps it on a
    /// performance core: CPU time on an efficiency core, where a busy Mac puts a thread of lower service, runs two to
    /// three times as long for the same work, and once took a check of 0.2 s past its bound of 0.8 (2026-11-30).
    public static func measureThread<T>(_ work: () throws -> T) rethrows -> (value: T, seconds: Double) {
        var previous = QOS_CLASS_UNSPECIFIED
        var relative: Int32 = 0
        pthread_get_qos_class_np(pthread_self(), &previous, &relative)
        pthread_set_qos_class_self_np(QOS_CLASS_USER_INTERACTIVE, 0)
        defer { if previous != QOS_CLASS_UNSPECIFIED { pthread_set_qos_class_self_np(previous, relative) } }
        let start = thread()
        let value = try work()
        return (value, thread() - start)
    }

    /// A clock that can't be read fails the test, and gives NaN, which no bound is met by: 0 would meet every one.
    private static func read(_ clock: clockid_t) -> Double {
        var spec = timespec()
        guard clock_gettime(clock, &spec) == 0 else {
            Issue.record("the CPU clock \(clock) couldn't be read: errno \(errno)")
            return .nan
        }
        return Double(spec.tv_sec) + Double(spec.tv_nsec) / 1e9
    }
}
