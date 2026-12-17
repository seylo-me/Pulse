import Foundation
import SwiftUI

// MARK: - Unified V2 Popover Tabs (系统总览 | 网络详情 | AI 额度)
enum SystemTab: Int, CaseIterable {
    case hardware = 0
    case traffic = 1
    case ai = 2
    
    var title: String {
        switch self {
        case .hardware: return "系统总览"
        case .traffic: return "网络详情"
        case .ai: return "AI 额度"
        }
    }
    
    var icon: String {
        switch self {
        case .hardware: return "cpu"
        case .traffic: return "waveform.path.ecg"
        case .ai: return "sparkles"
        }
    }
}

// MARK: - Independent AI Selection (Multi-AI Provider Rail with Real Dynamic Detection)
enum ActiveAISource: String, CaseIterable, Codable {
    case antigravity = "antigravity"
    case codex = "codex"
    case claude = "claude"
    case cursor = "cursor"
    case copilot = "copilot"
    case deepseek = "deepseek"
    
    var title: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .codex: return "Codex"
        case .claude: return "Claude"
        case .cursor: return "Grok Build"
        case .copilot: return "Copilot"
        case .deepseek: return "DeepSeek"
        }
    }
    
    var providerName: String {
        switch self {
        case .antigravity: return "Google AI"
        case .codex: return "OpenAI"
        case .claude: return "Anthropic"
        case .cursor: return "xAI / SpaceX"
        case .copilot: return "GitHub"
        case .deepseek: return "DeepSeek"
        }
    }
    
    var iconSystemName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .codex: return "bolt.fill"
        case .claude: return "asterisk"
        case .cursor: return "cursorarrow.rays"
        case .copilot: return "airplane"
        case .deepseek: return "circle.hexagongrid.fill"
        }
    }
    
    var accentHex: UInt32 {
        switch self {
        case .antigravity: return 0x9054FF // Updated Purple
        case .codex: return 0x1FE3D2       // Updated Blue
        case .claude: return 0xE46C10      // Updated Orange
        case .cursor: return 0x1FE3D2      // Cyan
        case .copilot: return 0x9054FF     // Purple
        case .deepseek: return 0x1FE3D2    // Updated Cyan / Blue
        }
    }
    
    var isDetectedOnMachine: Bool {
        let home = NSHomeDirectory()
        switch self {
        case .antigravity:
            return FileManager.default.fileExists(atPath: home + "/.gemini/antigravity/usage.json") ||
                   FileManager.default.fileExists(atPath: home + "/Library/Application Support/Antigravity/app_storage.json")
        case .codex:
            return FileManager.default.fileExists(atPath: home + "/.codex/auth.json") ||
                   FileManager.default.fileExists(atPath: home + "/.config/codex/usage.json")
        case .claude:
            return FileManager.default.fileExists(atPath: "/usr/local/bin/claude") ||
                   FileManager.default.fileExists(atPath: "/opt/homebrew/bin/claude") ||
                   FileManager.default.fileExists(atPath: "/Applications/Claude.app") ||
                   FileManager.default.fileExists(atPath: home + "/.claude.json") ||
                   FileManager.default.fileExists(atPath: home + "/.claude") ||
                   FileManager.default.fileExists(atPath: home + "/Library/Application Support/Claude")
        case .cursor:
            return FileManager.default.fileExists(atPath: "/Applications/Grok Build.app") ||
                   FileManager.default.fileExists(atPath: "/Applications/Cursor.app") ||
                   FileManager.default.fileExists(atPath: home + "/Library/Application Support/Grok Build/User/globalStorage/state.vscdb") ||
                   FileManager.default.fileExists(atPath: home + "/Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        case .copilot:
            return FileManager.default.fileExists(atPath: home + "/.config/github-copilot/hosts.json") ||
                   FileManager.default.fileExists(atPath: home + "/.config/github-copilot/apps.json")
        case .deepseek:
            return FileManager.default.fileExists(atPath: home + "/.deepseek") ||
                   FileManager.default.fileExists(atPath: home + "/.config/deepseek")
        }
    }
    
    var isConfigured: Bool {
        let home = NSHomeDirectory()
        switch self {
        case .antigravity:
            return FileManager.default.fileExists(atPath: home + "/.gemini/antigravity/usage.json")
        case .codex:
            return FileManager.default.fileExists(atPath: home + "/.codex/auth.json")
        case .claude:
            if let envKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"], !envKey.isEmpty {
                return true
            }
            let keyFile = home + "/.anthropic/apiKey"
            if FileManager.default.fileExists(atPath: keyFile) {
                return true
            }
            return FileManager.default.fileExists(atPath: home + "/.claude/.credentials.json")
        case .cursor:
            return FileManager.default.fileExists(atPath: home + "/Library/Application Support/Grok Build/User/globalStorage/state.vscdb") ||
                   FileManager.default.fileExists(atPath: home + "/Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        case .copilot:
            return FileManager.default.fileExists(atPath: home + "/.config/github-copilot/hosts.json") ||
                   FileManager.default.fileExists(atPath: home + "/.config/github-copilot/apps.json")
        case .deepseek:
            return FileManager.default.fileExists(atPath: home + "/.deepseek/config.json")
        }
    }
}

// MARK: - Selected Mode Tab (Backward Compatibility)
enum PopupModeTab: Int, CaseIterable {
    case traffic = 0
    case hardware = 1
    case antigravity = 2
    case codex = 3
    
    var title: String {
        switch self {
        case .traffic: return "流量监控"
        case .hardware: return "硬件总览"
        case .antigravity: return "反重力"
        case .codex: return "Codex"
        }
    }
    
    var icon: String {
        switch self {
        case .traffic: return "waveform.path.ecg"
        case .hardware: return "cpu"
        case .antigravity: return "sparkles"
        case .codex: return "bolt.fill"
        }
    }
}

// MARK: - System Snapshot (Intel iMac 2020 Real Hardware Specs)
struct SystemSnapshot {
    // CPU
    var cpuUsage: Double       // 0 - 100
    var cpuBrand: String       // e.g. "10-Core Intel Core i9 @ 3.60 GHz"
    var cpuFreq: String        // e.g. "3.66 GHz"
    var cpuTemp: String        // e.g. "67°C"
    var cpuUser: Double        // e.g. 7%
    var cpuSystem: Double      // e.g. 2%
    var cpuCores: Int          // 10
    var cpuThreads: Int        // 20
    
    // GPU
    var gpuBrand: String       // e.g. "AMD Radeon Pro 5500 XT"
    var gpuArch: String        // e.g. "Unified" or "5500 XT"
    var gpuUsage: Double       // e.g. 6%
    var gpuVRAMUsage: Double   // e.g. 94%
    var gpuTemp: String        // e.g. "66°C"
    var displayHz: Int            // e.g. 60
    
    // Memory (40 GB DDR4)
    var memUsage: Double       // e.g. 77%
    var memUsedGB: Double      // e.g. 30.6 GB
    var memTotalGB: Double     // 40.0 GB
    var memAppGB: Double       // 21.5 GB
    var memWiredGB: Double     // 4.0 GB
    var memCompressedGB: Double // 5.1 GB
    var memFreeGB: Double      // 9.4 GB
    
    // Disk (1863 GB)
    var diskUsage: Double      // e.g. 84%
    var diskUsedGB: Double     // 1562.0 GB
    var diskTotalGB: Double    // 1863.0 GB
    
    // Network Speed
    var uploadSpeed: Double    // KB/s
    var downloadSpeed: Double  // KB/s
    var uploadTotal: String
    var downloadTotal: String
    
    // Power & System State (Intel Desktop - AC Power, No Battery!)
    var isDesktop: Bool        // true
    var powerSource: String    // "交流电源 (AC Power)"
    var uptime: String         // e.g. "14小时 22分钟"
    var loadAvg: String        // e.g. "2.30 3.05 3.41"
    
    var isAppleSilicon: Bool {
        #if arch(arm64)
        return true
        #else
        return cpuBrand.contains("Apple")
        #endif
    }
    
    static let initial = SystemSnapshot(
        cpuUsage: 0,
        cpuBrand: "—",
        cpuFreq: "—",
        cpuTemp: "—",
        cpuUser: 0,
        cpuSystem: 0,
        cpuCores: 0,
        cpuThreads: 0,
        gpuBrand: "—",
        gpuArch: "—",
        gpuUsage: 0,
        gpuVRAMUsage: -1,
        gpuTemp: "—",
        displayHz: 0,
        memUsage: 0,
        memUsedGB: 0,
        memTotalGB: 0,
        memAppGB: 0,
        memWiredGB: 0,
        memCompressedGB: 0,
        memFreeGB: 0,
        diskUsage: 0,
        diskUsedGB: 0,
        diskTotalGB: 0,
        uploadSpeed: 0,
        downloadSpeed: 0,
        uploadTotal: "—",
        downloadTotal: "—",
        isDesktop: true,
        powerSource: "—",
        uptime: "—",
        loadAvg: "—"
    )
}

// MARK: - Spectrum / Waveform Sample
struct SpectrumBar: Identifiable {
    let id: Int
    var uploadHeight: CGFloat   // 0.0 - 1.0 relative
    var downloadHeight: CGFloat // 0.0 - 1.0 relative
}

// MARK: - Process Traffic Item
struct ProcessItem: Identifiable {
    var id: String { processKey ?? name }
    var processKey: String? = nil
    let name: String
    let iconSystemName: String
    let uploadSpeed: String
    let downloadSpeed: String
    let isHighlighted: Bool
    var pids: Set<pid_t> = []
}

// MARK: - Time-Window Rolling Quota Model (7d & 5h, Matching Reference 1)
struct RollingWindowQuota: Identifiable {
    var id: String { windowLabel }
    let windowLabel: String    // "7d" or "5h"
    let percent: Double        // 0 to 100
    let resetText: String      // e.g. "resets 6d 12h · 11-21 09:32" or "resets 20m · 20:55"
    let isExhausted: Bool      // percent >= 100
}

struct ModelCategoryQuota: Identifiable {
    var id: String { categoryName }
    let categoryName: String   // "Gemini Models", "Claude and GPT models", "Gemini 4 Argon"
    let windows: [RollingWindowQuota]
}

struct AIProfileQuota {
    var brandName: String          // "Antigravity (反重力)" or "OpenAI Codex"
    var accountEmail: String       // e.g. "s•••••@g••••••"
    var accountType: String        // "Personal Google account" or "OpenAI Developer Account"
    var isActive: Bool             // true
    var lastRefreshed: String      // "1m ago"
    var categories: [ModelCategoryQuota] {
        didSet {
            categories = categories.compactMap { category in
                let windows = category.windows.filter { (0...100).contains($0.percent) }
                return windows.isEmpty ? nil : ModelCategoryQuota(categoryName:category.categoryName,windows:windows)
            }
        }
    }
}

// MARK: - Network Information
struct NetworkInfo {
    var ssid: String
    var localIPv4: String
    var publicIPv4: String
    var publicIPv6: String
    var countryFlag: String
    var gateway: String
    var isProxyActive: Bool = false
    var directIPv4: String = ""
    var directCountryFlag: String = ""
    var directLocation: String = ""
    var proxyLocation: String = ""
    var wifiRSSI: Int = 0
    var wifiBand: String = "—"
    var wifiRate: String = "—"
    var wifiChannel: Int = 0
    var channelLabel: String { wifiChannel > 0 ? String(wifiChannel) : "—" }
    
    var signalBars: Int {
        if wifiRSSI >= 0 { return 0 }
        if wifiRSSI >= -55 { return 4 }
        if wifiRSSI >= -67 { return 3 }
        if wifiRSSI >= -78 { return 2 }
        if wifiRSSI >= -90 { return 1 }
        return 0
    }
}

// MARK: - Menu Bar Customizable Modules
enum MenuBarModule: String, CaseIterable, Identifiable {
    case net = "net"
    case cpu = "cpu"
    case gpu = "gpu"
    case mem = "mem"
    case ssd = "ssd"
    
    var id: String { rawValue }
    
    var title: String {
        switch self {
        case .net: return "实时网速"
        case .cpu: return "处理器 CPU"
        case .gpu: return "图形显卡 GPU"
        case .mem: return "系统内存 MEM"
        case .ssd: return "内置存储 SSD"
        }
    }
    
    var shortLabel: String {
        switch self {
        case .net: return "NET"
        case .cpu: return "CPU"
        case .gpu: return "GPU"
        case .mem: return "MEM"
        case .ssd: return "SSD"
        }
    }
    
    var icon: String {
        switch self {
        case .net: return "arrow.up.arrow.down"
        case .cpu: return "cpu"
        case .gpu: return "display"
        case .mem: return "memorychip"
        case .ssd: return "internaldrive"
        }
    }
    
    var width: CGFloat {
        switch self {
        case .net: return 46.0
        case .cpu: return 34.0
        case .gpu: return 34.0
        case .mem: return 36.0
        case .ssd: return 36.0
        }
    }
    
    var defaultEnabled: Bool {
        switch self {
        case .net, .cpu, .mem, .ssd: return true
        case .gpu: return false
        }
    }
    
    var defaultsKey: String {
        return "sysbar_menu_show_\(rawValue)"
    }
}

// MARK: - Pulse Desktop Window Pages (Matching Figma 202:16229)
enum DetailModule: String, CaseIterable, Identifiable {
    case dashboard = "dashboard"
    case hardware = "hardware"
    case network = "network"
    case aiQuota = "aiQuota"
    case services = "services"
    case settings = "settings"
    
    var id: String { rawValue }
    
    var title: String {
        switch self {
        case .dashboard: return "仪表盘"
        case .hardware: return "硬件状态"
        case .network: return "网络详情"
        case .aiQuota: return "AI 额度"
        case .services: return "服务管理"
        case .settings: return "偏好设置"
        }
    }
    
    var icon: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .hardware: return "cpu"
        case .network: return "wifi"
        case .aiQuota: return "sparkles"
        case .services: return "square.grid.3x3"
        case .settings: return "gearshape"
        }
    }
}
