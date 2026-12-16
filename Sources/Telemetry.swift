import SwiftUI
import IOKit

enum UsageBand {
    case normal, warning, critical
    init(_ percent: Double) {
        self = percent >= 80 ? .critical : percent > 50 ? .warning : .normal
    }
    var colors: [Color] {
        switch self {
        case .normal: return [Color(hex:0x1FE3D2),Color(hex:0x57BF79)]
        case .warning: return [Color(hex:0xDEB546),Color(hex:0xD3722F)]
        case .critical: return [Color(hex:0xE61717),Color(hex:0xD3422F)]
        }
    }
    var gradient: LinearGradient { LinearGradient(colors:colors,startPoint:.leading,endPoint:.trailing) }
}

struct DriveRates {
    private var previous: (Double,Double,TimeInterval)?
    mutating func read() -> String {
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iter) == KERN_SUCCESS else { return "读写不可用" }
        defer { IOObjectRelease(iter) }
        var r = 0.0, w = 0.0, available = false
        while case let obj = IOIteratorNext(iter), obj != 0 {
            defer { IOObjectRelease(obj) }
            guard let stats = IORegistryEntryCreateCFProperty(obj,"Statistics" as CFString,kCFAllocatorDefault,0)?.takeRetainedValue() as? [String:NSNumber],
                  let read = stats["Bytes (Read)"], let written = stats["Bytes (Write)"] else { continue }
            r += read.doubleValue; w += written.doubleValue; available = true
        }
        guard available else { return "读写不可用" }
        let now = ProcessInfo.processInfo.systemUptime
        defer { previous = (r,w,now) }
        guard let last = previous, now-last.2 > 0, now-last.2 < 6, r >= last.0, w >= last.1 else { return "正在采样…" }
        func rate(_ delta:Double)->String { ByteCountFormatter.string(fromByteCount:Int64(delta/(now-last.2)),countStyle:.file)+"/s" }
        return "全机读取 " + rate(r-last.0) + "  ·  写入 " + rate(w-last.1)
    }
}

extension String {
    var maskedIP: String {
        let parts = split(separator:".")
        if parts.count == 4, parts.allSatisfy({UInt8($0) != nil}) { return "\(parts[0]).***.***.\(parts[3])" }
        return contains(":") ? "••••:••••" : "—"
    }
    var quotaLabel: String {
        if contains("Claude") && contains("GPT") { return "Claude & GPT" }
        if hasPrefix("Codex 全模型") { return "Codex" }
        if contains("充足") { return "额度充足" }
        guard contains("后完全刷新") else { return self }
        return replacingOccurrences(of:"将于 ",with:"").replacingOccurrences(of:" 天",with:"d").replacingOccurrences(of:" 小时",with:"h").replacingOccurrences(of:" 分钟",with:"m").replacingOccurrences(of:"后完全刷新",with:" 后重置")
    }
}

struct DigitalReading: View {
    let text:String
    let size:CGFloat
    init(_ text:String,_ size:CGFloat){self.text=text; self.size=size}
    var body: some View {
        Group {
            if NSFont(name:"PulseDotMatrix-Regular",size:size) != nil {
                Text(text).font(.custom("PulseDotMatrix-Regular",fixedSize:size)).tracking(0.45)
            } else {
                DotMatrixTextView(text:text,dotSize:size*0.083,dotSpacing:size*0.039,charSpacing:size*0.11,activeColor:.white,showGrid:false)
            }
        }.foregroundColor(.white).fixedSize().accessibilityLabel(text)
    }
}

extension SystemMonitor {
    var pressureColor: Color {
        switch pressureLevel {
        case "正常": return .green
        case "偏高": return .orange
        case "紧张": return .red
        default: return .secondary
        }
    }
}
extension SystemSnapshot {
    var refreshLabel: String { displayHz > 0 ? "\(displayHz) Hz" : "—" }
    var memoryLabel: String { gpuArch == "Unified" ? "统一内存" : gpuVRAMUsage < 0 ? "显存 —" : String(format:"工作集 %.0f%%",gpuVRAMUsage) }
    var graphicsHint: String { "屏幕最高刷新率 " + refreshLabel + " · " + memoryLabel + (gpuVRAMUsage >= 0 ? "（相对 Metal 建议工作集估算）" : "") }
}
extension AIProfileQuota {
    var ready: Bool { isActive && !categories.isEmpty }
    var state: String { ready ? "已连接" : isActive ? "暂无数据" : "未连接" }
    var tint: Color { ready ? ThemeColors.accentCyan : ThemeColors.textMuted }
    var plan: String { String(accountType.prefix { $0 != "·" }).trimmingCharacters(in: .whitespaces) }
}

extension UsageBand {
    var statusColor: NSColor {
        switch self {
        case .normal: return .systemGreen
        case .warning: return .systemOrange
        case .critical: return .systemRed
        }
    }
}
