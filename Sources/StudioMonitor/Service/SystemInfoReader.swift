import Foundation
import IOKit
import StudioCore

/// Đọc thông tin cố định của máy (chip, model, số nhân, macOS).
enum SystemInfoReader {
    static func read() -> SystemInfo {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        return SystemInfo(
            computerName: Host.current().localizedName ?? SystemInfo.unknown.computerName,
            chip: SystemAPI.sysctlString("machdep.cpu.brand_string") ?? SystemInfo.unknown.chip,
            model: SystemAPI.sysctlString("hw.model") ?? SystemInfo.unknown.model,
            osVersion: "macOS \(os.majorVersion).\(os.minorVersion)"
                + (os.patchVersion > 0 ? ".\(os.patchVersion)" : ""),
            performanceCores: SystemAPI.sysctlInt("hw.perflevel0.physicalcpu") ?? 0,
            efficiencyCores: SystemAPI.sysctlInt("hw.perflevel1.physicalcpu") ?? 0,
            gpuCores: gpuCoreCount(),
            memoryBytes: ProcessInfo.processInfo.physicalMemory,
            performanceClusterName: SystemAPI.sysctlString("hw.perflevel0.name") ?? "Performance",
            efficiencyClusterName: SystemAPI.sysctlString("hw.perflevel1.name") ?? "Efficiency")
    }

    private static func gpuCoreCount() -> Int? {
        var cores: Int?
        SystemAPI.forEachService(matching: "IOAccelerator") { service in
            guard cores == nil,
                  let value = IORegistryEntryCreateCFProperty(service, "gpu-core-count" as CFString,
                                                              kCFAllocatorDefault, 0)?.takeRetainedValue(),
                  let n = value as? NSNumber else { return }
            cores = n.intValue
        }
        return cores
    }
}
