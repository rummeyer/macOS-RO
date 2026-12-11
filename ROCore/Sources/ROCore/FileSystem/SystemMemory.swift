import Darwin
import Foundation

/// The Mac's memory for the status bar – the counterpart of the Workbench
/// memory display that RO showed with SHOWMEMORY.
public enum SystemMemory {
    /// Physical memory in bytes.
    public static var total: Int64 { Int64(ProcessInfo.processInfo.physicalMemory) }

    /// Memory available to apps without swapping, in bytes: free pages plus
    /// pages the system can reclaim at once (inactive, purgeable, speculative).
    /// nil if the kernel does not answer.
    public static func available() -> Int64? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = Int64(stats.free_count) + Int64(stats.inactive_count)
            + Int64(stats.purgeable_count) + Int64(stats.speculative_count)
        return min(total, pages * Int64(sysconf(_SC_PAGESIZE)))
    }
}
