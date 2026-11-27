import Foundation
import os.proc

/// Monitors live iOS process memory headroom so 4GB RAM devices (iPhone 11/12 and older)
/// can safely run local GGUF models without unexpected Jetsam termination.
struct MemorySnapshot: Equatable {
    let availableBytes: UInt64
    let physicalBytes: UInt64

    var availableMB: Double {
        Double(availableBytes) / (1024 * 1024)
    }

    var physicalGB: Double {
        Double(physicalBytes) / (1024 * 1024 * 1024)
    }

    var formattedAvailable: String {
        if availableMB >= 1024 {
            return String(format: "%.2f GB", availableMB / 1024.0)
        }
        return "\(Int(availableMB.rounded())) MB"
    }

    var isLowMemoryDevice: Bool {
        physicalBytes <= 4_500_000_000 // <= ~4.2 GB (iPhone 11, 12, XS, XR, SE, etc.)
    }

    var healthLevel: MemoryHealth {
        if availableMB < 350 { return .critical }
        if availableMB < 700 { return .caution }
        return .comfortable
    }
}

enum MemoryHealth {
    case comfortable
    case caution
    case critical
}

enum MemoryMonitor {
    static func currentSnapshot() -> MemorySnapshot {
        let available = UInt64(os_proc_available_memory())
        let physical = ProcessInfo.processInfo.physicalMemory
        return MemorySnapshot(availableBytes: available, physicalBytes: physical)
    }

    /// Recommends whether a model file of `fileSizeBytes` is safe to load with current headroom.
    static func safetyAdvice(forFileBytes fileSizeBytes: Int64) -> String? {
        let snap = currentSnapshot()
        let fileMB = Double(fileSizeBytes) / (1024 * 1024)
        // With mmap=true, resident memory is lower than raw file size initially,
        // but KV cache + active layers still require headroom.
        if fileMB > 1800 && snap.isLowMemoryDevice {
            return "Model này (\(Int(fileMB)) MB) khá nặng với iPhone RAM 4GB và có thể bị iOS tự đóng app. Nên dùng model Q4_K_M ≤ 1.2 GB."
        }
        if snap.availableMB < 400 {
            return "RAM khả dụng hiện rất thấp (\(snap.formattedAvailable)). Hãy đóng bớt app chạy nền trước khi tải model."
        }
        return nil
    }
}
