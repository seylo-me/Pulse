import SwiftUI
import AppKit

// MARK: - Nothing / Teenage Engineering Style Industrial Block Meter
struct SegmentedMeterView: View {
    var percent: Double // 0 - 100
    var accentColor: Color
    var segmentCount: Int = 8
    
    var body: some View {
        GeometryReader { geo in
            let totalGap = CGFloat(segmentCount - 1) * 3.5
            let itemWidth = (geo.size.width - totalGap) / CGFloat(segmentCount)
            let filledCount = Int(round((percent / 100.0) * Double(segmentCount)))
            
            HStack(spacing: 3.5) {
                ForEach(0..<segmentCount, id: \.self) { idx in
                    let isFilled = idx < filledCount
                    let isLeadingEdge = (idx == filledCount - 1) && filledCount > 0
                    
                    RoundedRectangle(cornerRadius: 3)
                        .fill(
                            isFilled
                                ? (isLeadingEdge ? AnyShapeStyle(accentColor) : AnyShapeStyle(Color.white))
                                : AnyShapeStyle(Color.white.opacity(0.08))
                        )
                        .frame(width: itemWidth)
                }
            }
        }
        .frame(height: 22)
    }
}

// MARK: - Nothing OS Dot-Matrix Signal Meter
struct DotMatrixSignalMeterView: View {
    let bars: Int // 0..4
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 2.2) {
            ForEach(0..<4, id: \.self) { col in
                let dotCount = col + 1
                let isLit = bars > col
                VStack(spacing: 2) {
                    ForEach(0..<dotCount, id: \.self) { _ in
                        Circle()
                            .fill(isLit ? Color.white : Color.white.opacity(0.18))
                            .frame(width: 2.2, height: 2.2)
                    }
                }
            }
        }
        .frame(height: 15, alignment: .bottom)
    }
}

// MARK: - Outlined Vector Logo
func loadPulseLogo() -> NSImage? {
    if let bundlePath = Bundle.main.path(forResource: "pulse_logo", ofType: "svg"),
       let img = NSImage(contentsOfFile: bundlePath) {
        return img
    }
    if let resURL = Bundle.main.resourceURL?.appendingPathComponent("pulse_logo.svg"),
       let img = NSImage(contentsOf: resURL) {
        return img
    }
    let bundleResources = Bundle.main.bundlePath + "/Contents/Resources/pulse_logo.svg"
    if let img = NSImage(contentsOfFile: bundleResources) {
        return img
    }
    let cwdFallback = FileManager.default.currentDirectoryPath + "/Resources/pulse_logo.svg"
    return NSImage(contentsOfFile: cwdFallback)
}

enum PulseAssets {
    static let logoImage: NSImage? = loadPulseLogo()
}

// MARK: - AppKit Instant MouseDown Target (0ms Immediate Dispatch)
struct InstantPressArea: NSViewRepresentable {
    let action: () -> Void
    
    func makeNSView(context: Context) -> InstantPressNSView {
        let view = InstantPressNSView()
        view.action = action
        return view
    }
    
    func updateNSView(_ nsView: InstantPressNSView, context: Context) {
        nsView.action = action
    }
}

class InstantPressNSView: NSView {
    var action: (() -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? { return self }
    override func mouseDown(with event: NSEvent) { action?() }
}

// MARK: - Clickable Module Card Affordance
struct ClickableModuleModifier: ViewModifier {
    var cornerRadius: CGFloat = 12
    let action: () -> Void
    @State private var isHovered = false
    
    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(isHovered ? Color.white.opacity(0.025) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: cornerRadius))
            .onHover { hovering in isHovered = hovering }
            .onTapGesture { action() }
            .help("点击打开桌面详细窗口")
    }
}

extension View {
    func clickableModule(cornerRadius: CGFloat = 12, action: @escaping () -> Void) -> some View {
        self.modifier(ClickableModuleModifier(cornerRadius: cornerRadius, action: action))
    }
}

// MARK: - Reusable Dual-Color Dot Spectrum (Purple TX Left · Cyan RX Right)
struct PulseDotSpectrumView: View {
    let bars: [SpectrumBar]
    var dotCount: Int = 7
    var barHeight: CGFloat = 34
    
    var body: some View {
        GeometryReader { geo in
            let count = max(1, min(bars.count, 36))
            let slice = Array(bars.suffix(count))
            let mid = count / 2
            let colW = geo.size.width / CGFloat(count)
            let dotSize = max(2.2, min(3.2, colW * 0.44))
            
            HStack(alignment: .bottom, spacing: 0) {
                ForEach(Array(slice.enumerated()), id: \.offset) { idx, bar in
                    let isUploadHalf = idx < mid
                    let val = isUploadHalf ? bar.uploadHeight : bar.downloadHeight
                    let lit = max(1, Int(round(val * CGFloat(dotCount))))
                    
                    VStack(spacing: 2.2) {
                        ForEach((0..<dotCount).reversed(), id: \.self) { row in
                            let isLit = row < lit
                            let color: Color = {
                                if !isLit { return Color.white.opacity(0.06) }
                                if isUploadHalf {
                                    return row >= dotCount - 2 ? ThemeColors.accentPurple : Color.white.opacity(0.88)
                                } else {
                                    return row >= dotCount - 2 ? ThemeColors.accentPurple : ThemeColors.accentCyan
                                }
                            }()
                            Circle()
                                .fill(color)
                                .frame(width: dotSize, height: dotSize)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .frame(height: barHeight)
    }
}

// MARK: - Unified Dashboard V2 Menu Bar Popover (400pt · 系统总览 | 网络详情 | AI 额度)
private struct PanelHeights: PreferenceKey {
    static let defaultValue: [String:CGFloat] = [:]
    static func reduce(value:inout [String:CGFloat], nextValue:()->[String:CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith:{ _,new in new })
    }
}
private extension View {
    func measurePanel(_ key:String) -> some View {
        background(GeometryReader { geo in
            Color.clear.preference(key:PanelHeights.self,value:[key:geo.size.height])
        })
    }
}
struct SystemPopupView: View {
    var onHeight: (CGFloat?) -> Void = { _ in }
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var quotaMgr: QuotaManager
    @ObservedObject private var updateMgr = UpdateManager.shared
    @State private var copiedNotice: String? = nil
    @State private var hideAccountEmail: Bool = true
    
    var onOpenAI: () -> Void = {}
    var onClose: () -> Void = {}
    var onExit: () -> Void = {}
    
    private func copyToClipboard(_ text: String, label: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && clean != "--" && clean != "检测中..." else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(clean, forType: .string)
        withAnimation(.easeInOut(duration: 0.14)) { copiedNotice = "已复制 \(label)" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeInOut(duration: 0.18)) { copiedNotice = nil }
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            headerView.fixedSize(horizontal:false,vertical:true).measurePanel("header")
            
            if monitor.showSettingsInPopover {
                settingsPopoverContent
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
            } else {
                // ── 3-Tab Unified Switcher (系统总览 | 网络详情 | AI 额度)
                unifiedModeSwitcher
                    .padding(.horizontal, 16)
                    .padding(.top, 6)
                    .padding(.bottom, 10)
                    .measurePanel("tabs")
                
                // ── Content Area
                ScrollView(.vertical, showsIndicators: false) {
                    Group {
                        switch monitor.systemTab {
                        case .hardware:
                            overviewTabContent
                        case .traffic:
                            networkTabContent
                        case .ai:
                            aiQuotaTabContent
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)
                    .measurePanel("content")
                }
            }
            
            Spacer(minLength: 4)
            
            footerView.fixedSize(horizontal:false,vertical:true).measurePanel("footer")
        }
        .onPreferenceChange(PanelHeights.self) { parts in
            let measured: CGFloat? = parts.count == 4 ? ceil(parts.values.reduce(4,+)) : nil
            DispatchQueue.main.async { onHeight(measured) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(PulsePopoverBackdrop())
        .preferredColorScheme(.dark)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.14), Color.white.opacity(0.03)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
                .allowsHitTesting(false)
        )
        .overlay(
            Group {
                if let notice = copiedNotice {
                    Text(notice)
                        .font(.pingFangSC(10.5, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.78), in: Capsule())
                        .padding(.bottom, 36)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            },
            alignment: .bottom
        )
    }
    
    // MARK: - Header (Dashboard V2)
    private var headerView: some View {
        HStack(alignment: .center, spacing: 10) {
            PulseBrandBadge()
            
            VStack(alignment: .leading, spacing: 1) {
                Text("Pulse")
                    .font(.sfSans(16, weight: .bold))
                    .foregroundColor(ThemeColors.textPrimary)
                Text("系统与 AI，一眼看清")
                    .font(.pingFangSC(10, weight: .regular))
                    .foregroundColor(ThemeColors.textMuted)
            }
            
            Spacer()
            
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(ThemeColors.accentGreen)
                        .frame(width: 5, height: 5)
                    Text("实时")
                        .font(.pingFangSC(10, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                }
                .padding(.trailing, 4)
                
                // Open Desktop Dashboard Window Button (Borderless Ghost Icon)
                Button(action: {
                    let target: DetailModule
                    switch monitor.systemTab {
                    case .hardware: target = .dashboard
                    case .traffic: target = .network
                    case .ai: target = .aiQuota
                    }
                    monitor.onOpenDetailWindow?(target)
                }) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                        .frame(width: 26, height: 26)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.springPress(scale: 0.94))
                .disableFocusRing()
                .help("打开桌面端仪表盘")
                
                // Settings Button (Borderless Ghost Icon)
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        monitor.showSettingsInPopover.toggle()
                    }
                }) {
                    Image(systemName: monitor.showSettingsInPopover ? "xmark" : "gearshape")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(monitor.showSettingsInPopover ? ThemeColors.accentCyan : ThemeColors.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(monitor.showSettingsInPopover ? ThemeColors.accentCyan.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.springPress(scale: 0.94))
                .disableFocusRing()
                .help("导航栏设置")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 6)
    }
    
    // MARK: - 3-Tab Switcher (系统总览 | 网络详情 | AI 额度)
    private var unifiedModeSwitcher: some View {
        let idx = CGFloat(monitor.systemTab.rawValue)
        return GeometryReader { geo in
            let itemW = (geo.size.width - 6) / 3.0
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color(hex: 0x090A0E, alpha: 0.50))
                
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(0.12))
                    .frame(width: itemW, height: 26)
                    .offset(x: 3 + idx * itemW)
                    .animation(.spring(response: 0.18, dampingFraction: 0.86), value: monitor.systemTab)
                
                HStack(spacing: 0) {
                    ForEach(SystemTab.allCases, id: \.rawValue) { tab in
                        let isSelected = (monitor.systemTab == tab)
                        Text(tab.title)
                            .font(.pingFangSC(11.5, weight: isSelected ? .semibold : .regular))
                            .foregroundColor(isSelected ? .white : Color.white.opacity(0.52))
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .overlay(
                                InstantPressArea {
                                    if monitor.systemTab != tab {
                                        monitor.systemTab = tab
                                        if tab == .ai {
                                            quotaMgr.fetchAntigravityLiveDaemonQuota(force: false)
                                            quotaMgr.fetchCodexLiveQuota(force: false)
                                        }
                                    }
                                }
                            )
                    }
                }
            }
        }
        .frame(height: 32)
    }
    
    // MARK: - TAB 1: 系统总览 (Dashboard V2 · 01)
    private var overviewTabContent: some View {
        VStack(spacing: 10) {
            // Side-by-Side CPU & GPU Hero Cards (Symmetric Height)
            HStack(spacing: 10) {
                // CPU Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "cpu")
                            .font(.system(size: 10.5))
                            .foregroundColor(ThemeColors.accentCyan)
                        Text("CPU 处理器")
                            .font(.pingFangSC(11, weight: .semibold))
                            .foregroundColor(ThemeColors.textSecondary)
                        Spacer()
                    }
                    
                    PanelPercent(value: String(format: "%.1f", monitor.snapshot.cpuUsage), size: 32)
                    
                    GeometryReader { geo in
                        let pct = min(1.0, max(0, monitor.snapshot.cpuUsage / 100.0))
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2).fill(ThemeColors.trackBackground)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(UsageBand(monitor.snapshot.cpuUsage).gradient)
                            .frame(width: geo.size.width * CGFloat(pct))
                        }
                    }
                    .frame(height: 3.5)
                    
                    HStack {
                        Text(monitor.snapshot.cpuFreq)
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.accentCyan)
                        Spacer()
                        Text(monitor.snapshot.cpuTemp == "—" ? "基准频率" : monitor.snapshot.cpuTemp)
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.textSecondary)
                    }
                    
                    Text("\(monitor.snapshot.cpuBrand) · \(monitor.snapshot.cpuCores) 核")
                        .font(.sfMono(9.5, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .industrialCard(cornerRadius: 12)
                .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.hardware) }
                
                // GPU Card
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "display")
                            .font(.system(size: 10.5))
                            .foregroundColor(ThemeColors.accentPurple)
                        Text("GPU 显卡")
                            .font(.pingFangSC(11, weight: .semibold))
                            .foregroundColor(ThemeColors.textSecondary)
                        Spacer()
                        Text(monitor.snapshot.refreshLabel).help("屏幕最高刷新率")
                            .font(.sfMono(8.5, weight: .bold))
                            .foregroundColor(ThemeColors.accentViolet)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(ThemeColors.accentViolet.opacity(0.16), in: RoundedRectangle(cornerRadius: 4))
                    }
                    
                    PanelPercent(value: String(format: "%.0f", monitor.snapshot.gpuUsage), size: 32)
                    
                    GeometryReader { geo in
                        let pct = min(1.0, max(0, monitor.snapshot.gpuUsage / 100.0))
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2).fill(ThemeColors.trackBackground)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(UsageBand(monitor.snapshot.gpuUsage).gradient)
                            .frame(width: geo.size.width * CGFloat(pct))
                        }
                    }
                    .frame(height: 3.5)
                    
                    HStack {
                        Text(monitor.snapshot.memoryLabel).font(.sfMono(10)).foregroundColor(ThemeColors.textSecondary).help(monitor.snapshot.graphicsHint)
                        Spacer()
                        Text(monitor.snapshot.gpuTemp)
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.textSecondary)
                    }
                    
                    Text(monitor.snapshot.gpuBrand)
                        .font(.sfMono(9.5, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                        .lineLimit(1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .industrialCard(cornerRadius: 12)
                .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.hardware) }
            }
            
            // Memory Card
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Image(systemName: "memorychip")
                        .font(.system(size: 11))
                        .foregroundColor(ThemeColors.accentPurple)
                    Text("系统内存")
                        .font(.pingFangSC(12, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    PanelPercent(value: String(format: "%.0f", monitor.snapshot.memUsage), size: 23)
                }
                
                GeometryReader { geo in
                    let pct = min(1.0, max(0, monitor.snapshot.memUsage / 100.0))
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(ThemeColors.trackBackground)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(UsageBand(monitor.snapshot.memUsage).gradient)
                            .frame(width: geo.size.width * CGFloat(pct))
                    }
                }
                .frame(height: 4)
                
                HStack {
                    Text(String(format: "%.1f GB / %.0f GB", monitor.snapshot.memUsedGB, monitor.snapshot.memTotalGB))
                        .font(.sfMono(10.5, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                    Spacer()
                    Text("压力 " + monitor.pressureLevel).font(.sfMono(10.5)).foregroundColor(monitor.pressureColor)
                }
                
                HStack {
                    Text(String(format: "App %.1f GB", monitor.snapshot.memAppGB))
                        .foregroundColor(ThemeColors.accentCyan)
                    Spacer()
                    Text(String(format: "固定 %.1f GB", monitor.snapshot.memWiredGB))
                        .foregroundColor(ThemeColors.accentPurple)
                    Spacer()
                    Text(String(format: "压缩 %.1f GB", monitor.snapshot.memCompressedGB))
                        .foregroundColor(ThemeColors.textSecondary)
                    Spacer()
                    Text(String(format: "可用 %.1f GB", monitor.snapshot.memFreeGB))
                        .foregroundColor(ThemeColors.textMuted)
                }
                .font(.sfMono(9.5, weight: .medium))
            }
            .padding(13)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.hardware) }
            
            // Storage SSD Card
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Image(systemName: "internaldrive")
                        .font(.system(size: 11))
                        .foregroundColor(ThemeColors.accentCyan)
                    Text("内置存储")
                        .font(.pingFangSC(12, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    PanelPercent(value: String(format: "%.0f", monitor.snapshot.diskUsage), size: 23)
                }
                
                GeometryReader { geo in
                    let pct = min(1.0, max(0, monitor.snapshot.diskUsage / 100.0))
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 2).fill(ThemeColors.trackBackground)
                        RoundedRectangle(cornerRadius: 2)
                            .fill(UsageBand(monitor.snapshot.diskUsage).gradient)
                            .frame(width: geo.size.width * CGFloat(pct))
                    }
                }
                .frame(height: 4)
                
                HStack {
                    Text(String(format: "%.0f / %.0f GB", monitor.snapshot.diskUsedGB, monitor.snapshot.diskTotalGB))
                        .font(.sfMono(10.5, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                    Spacer()
                    Text("Macintosh HD · APFS")
                        .font(.sfMono(10, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                }
            }
            .padding(13)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.dashboard) }
            
            // System Runtime Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("系统运行")
                        .font(.pingFangSC(12, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text(monitor.snapshot.isDesktop ? "交流供电 · 稳定直供" : monitor.snapshot.powerSource)
                        .font(.pingFangSC(10, weight: .medium))
                        .foregroundColor(ThemeColors.accentCyan)
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("开机时长")
                            .font(.pingFangSC(9.5))
                            .foregroundColor(ThemeColors.textMuted)
                        Text(monitor.snapshot.uptime)
                            .font(.sfMono(12, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("平均负载 · 1 / 5 / 15 分钟")
                            .font(.pingFangSC(9.5))
                            .foregroundColor(ThemeColors.textMuted)
                        Text(monitor.snapshot.loadAvg)
                            .font(.sfMono(12, weight: .semibold))
                            .foregroundColor(.white)
                    }
                }
            }
            .padding(13)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.dashboard) }
        }
    }
    
    // MARK: - TAB 2: 网络详情 (Dashboard V2 · 02 + Dot-Matrix Polish)
    private var networkTabContent: some View {
        let upParts = formatSpeedParts(monitor.snapshot.uploadSpeed)
        let downParts = formatSpeedParts(monitor.snapshot.downloadSpeed)
        
        return VStack(spacing: 10) {
            // Live Speed + Dot-Matrix + Dual Spectrum
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("TX · 上传")
                            .font(.pingFangSC(10, weight: .semibold))
                            .foregroundColor(ThemeColors.accentPurple)
                        HStack(alignment: .bottom, spacing: 4) {
                            DigitalReading(upParts.num,27)
                            Text(upParts.unit)
                                .font(.sfMono(10, weight: .medium))
                                .foregroundColor(ThemeColors.textMuted)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 5) {
                        Text("RX · 下载")
                            .font(.pingFangSC(10, weight: .semibold))
                            .foregroundColor(ThemeColors.accentCyan)
                        HStack(alignment: .bottom, spacing: 4) {
                            DigitalReading(downParts.num,27)
                            Text(downParts.unit)
                                .font(.sfMono(10, weight: .medium))
                                .foregroundColor(ThemeColors.textMuted)
                        }
                    }
                }
                
                PulseDotSpectrumView(bars: monitor.spectrumBars, dotCount: 7, barHeight: 36)
                
                HStack {
                    Text("累计上传 \(monitor.snapshot.uploadTotal)")
                        .font(.sfMono(10, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                    Spacer()
                    Text("累计下载 \(monitor.snapshot.downloadTotal)")
                        .font(.sfMono(10, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                }
            }
            .padding(14)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.network) }
            
            // Merged Wi-Fi + Proxy IP Card
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Image(systemName: "wifi")
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                        Text(monitor.networkInfo.ssid)
                            .font(.sfMono(12, weight: .bold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("已连接")
                            .font(.pingFangSC(10.5, weight: .semibold))
                            .foregroundColor(ThemeColors.accentCyan)
                    }
                    Text("\(monitor.networkInfo.wifiBand) · \(monitor.networkInfo.wifiRate) · 信道 \(monitor.networkInfo.channelLabel)")
                        .font(.sfMono(10, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                }
                
                Spacer().frame(height: 2)
                
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(monitor.networkInfo.isProxyActive ? "PROXY IP · 代理出口" : "PUBLIC IP · 公网出口")
                            .font(.pingFangSC(10, weight: .semibold))
                            .foregroundColor(ThemeColors.accentPurple)
                        Spacer()
                        let locText = monitor.networkInfo.proxyLocation.isEmpty ? monitor.networkInfo.directLocation : monitor.networkInfo.proxyLocation
                        HStack(spacing: 5) {
                            CircularFlagBadge(flag: monitor.networkInfo.countryFlag, locationHint: locText, size: 13)
                            Text(locText)
                                .font(.sfMono(10, weight: .medium))
                                .foregroundColor(ThemeColors.textSecondary)
                        }
                    }
                    
                    Text(monitor.networkInfo.publicIPv4)
                        .font(.sfMono(18, weight: .bold))
                        .foregroundColor(.white)
                        .onTapGesture {
                            copyToClipboard(monitor.networkInfo.publicIPv4, label: "出口 IP")
                        }
                    
                    HStack {
                        if !monitor.networkInfo.directIPv4.isEmpty {
                            Text("直连 \(monitor.networkInfo.directIPv4)")
                                .font(.sfMono(10, weight: .regular))
                                .foregroundColor(ThemeColors.textMuted)
                                .onTapGesture { copyToClipboard(monitor.networkInfo.directIPv4, label: "直连 IP") }
                        }
                        Spacer()
                        Text("本地 \(monitor.networkInfo.localIPv4)")
                            .font(.sfMono(10, weight: .regular))
                            .foregroundColor(ThemeColors.textMuted)
                            .onTapGesture { copyToClipboard(monitor.networkInfo.localIPv4, label: "本地 IP") }
                    }
                }
            }
            .padding(14)
            .industrialCard(cornerRadius: 12)
            
            // Active Processes Card
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("活跃进程")
                        .font(.pingFangSC(12, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("上传 / 下载")
                        .font(.pingFangSC(10))
                        .foregroundColor(ThemeColors.textMuted)
                }
                
                ForEach(monitor.topProcesses.prefix(5)) { proc in
                    HStack(spacing: 8) {
                        ProcessIcon(traffic:proc).frame(width:15,height:15)
                        Text(proc.name)
                            .font(.sfMono(11.5, weight: .medium))
                            .foregroundColor(.white)
                            .lineLimit(1)
                        Spacer()
                        Text(proc.uploadSpeed)
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.textSecondary)
                            .frame(width: 52, alignment: .trailing)
                        Text(proc.downloadSpeed)
                            .font(.sfMono(11, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
            }
            .padding(14)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.network) }
        }
    }
    
    // MARK: - TAB 3: AI 额度 (Dashboard V2 · 03 & 04, Unified 5h -> 7d)
    private var aiQuotaTabContent: some View {
        let providers: [ActiveAISource] = {
            var list: [ActiveAISource] = [.antigravity, .codex]
            if quotaMgr.claudeProfile.isActive || !quotaMgr.claudeProfile.categories.isEmpty {
                list.append(.claude)
            }
            if quotaMgr.cursorProfile.isActive || !quotaMgr.cursorProfile.categories.isEmpty {
                list.append(.cursor)
            }
            if quotaMgr.copilotProfile.isActive || !quotaMgr.copilotProfile.categories.isEmpty {
                list.append(.copilot)
            }
            return list
        }()
        let activeSource = providers.contains(quotaMgr.selectedAITab) ? quotaMgr.selectedAITab : (quotaMgr.connectedSources.first ?? .antigravity)
        let profile = quotaMgr.profile(for: activeSource)
        
        return Group {
            if !quotaMgr.hasAnyConnectedAI {
                // ── Exact Figma 215:4738 Popover Disconnected Empty State
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("尚未连接 AI 服务")
                            .font(.pingFangSC(13.5, weight: .semibold))
                            .foregroundColor(.white)
                        Text("在本机应用中登录后，Pulse 会自动读取可用额度。")
                            .font(.pingFangSC(10.5, weight: .regular))
                            .foregroundColor(ThemeColors.textMuted)
                    }
                    
                    VStack(spacing: 0) {
                        popoverEmptyProviderRow(source: .antigravity, iconName: "Antigravity", name: "Antigravity")
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        popoverEmptyProviderRow(source: .codex, iconName: "Codex", name: "Codex")
                    }
                    
                    HStack {
                        Button(action: {
                            monitor.onOpenDetailWindow?(.services)
                        }) {
                            Text("管理其他服务 ↗")
                                .font(.pingFangSC(11, weight: .medium))
                                .foregroundColor(ThemeColors.accentPurple)
                        }
                        .buttonStyle(.plain)
                        .disableFocusRing()
                        
                        Spacer()
                        
                        Button(action: {
                            quotaMgr.refreshAllLiveQuotas()
                        }) {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 9.5))
                                Text("重新检测")
                                    .font(.pingFangSC(10.5, weight: .medium))
                            }
                            .foregroundColor(ThemeColors.textSecondary)
                        }
                        .buttonStyle(.plain)
                        .disableFocusRing()
                    }
                    .padding(.top, 2)
                }
                .padding(14)
                .industrialCard(cornerRadius: 12)
            } else {
                VStack(spacing: 10) {
                    // Provider Switcher (Antigravity | Codex [| Claude])
                    HStack(spacing: 8) {
                        ForEach(providers, id: \.rawValue) { src in
                            let isSel = (activeSource == src)
                            Button(action: {
                                withAnimation(.easeInOut(duration: 0.15)) {
                                    quotaMgr.selectedAITab = src
                                }
                                quotaMgr.setStatusAI(src)
                                if src == .codex { quotaMgr.fetchCodexLiveQuota(force: false) }
                                else if src == .claude { quotaMgr.fetchClaudeLiveQuota(force: false) }
                                else if src == .cursor { quotaMgr.fetchCursorLiveQuota(force: false) }
                                else if src == .copilot { quotaMgr.fetchCopilotLiveQuota(force: false) }
                                else { quotaMgr.fetchAntigravityLiveDaemonQuota(force: false) }
                            }) {
                                HStack(spacing: 6) {
                                    let imgName = src == .antigravity ? "Antigravity" : (src == .codex ? "Codex" : (src == .claude ? "Claude" : (src == .cursor ? "Cursor" : "GitHub Copilot")))
                                    if let img = AIStatusBarView.loadResourceImage(named: imgName) {
                                        Image(nsImage: img)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 14, height: 14)
                                            .clipShape(RoundedRectangle(cornerRadius: 3))
                                    } else {
                                        Image(systemName: src.iconSystemName)
                                            .font(.system(size: 11))
                                            .foregroundColor(Color(hex: src.accentHex))
                                    }
                                    Text(src.title)
                                        .font(.sfMono(11.5, weight: isSel ? .bold : .medium))
                                        .foregroundColor(isSel ? .white : ThemeColors.textSecondary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background(isSel ? Color(hex: 0x22242E) : Color(hex: 0x14161B), in: Capsule())
                            }
                            .buttonStyle(.springPress(scale: 0.98))
                            .disableFocusRing()
                        }
                    }
            
            // Account Card (With Eye Toggle)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(hideAccountEmail ? "账号已隐藏" : profile.accountEmail)
                        .font(.pingFangSC(12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Button(action: { hideAccountEmail.toggle() }) {
                        Image(systemName: hideAccountEmail ? "eye.slash" : "eye")
                            .font(.system(size: 10.5))
                            .foregroundColor(ThemeColors.textMuted)
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                    Spacer()
                    Text(profile.state)
                        .font(.sfMono(10.5, weight: .semibold))
                        .foregroundColor(profile.tint)
                }
                Text(profile.accountType)
                    .font(.sfMono(10, weight: .regular))
                    .foregroundColor(ThemeColors.textMuted)
            }
            .padding(13)
            .industrialCard(cornerRadius: 12)
            
            // Model Quota Gauges (Always 5h -> 7d)
            VStack(alignment: .leading, spacing: 14) {
                if profile.categories.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 16))
                            .foregroundColor(ThemeColors.accentPurple)
                        Text("未检测到 \(activeSource.title) 本地额度")
                            .font(.pingFangSC(12, weight: .medium))
                            .foregroundColor(.white)
                        Text("登录后点击下方按钮立即同步")
                            .font(.pingFangSC(10.5))
                            .foregroundColor(ThemeColors.textMuted)
                        Button(action: { quotaMgr.refreshAllLiveQuotas() }) {
                            Text("重新扫描")
                                .font(.pingFangSC(11, weight: .medium))
                                .foregroundColor(.white)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 5)
                                .background(ThemeColors.accentPurple.opacity(0.24), in: Capsule())
                        }
                        .buttonStyle(.springPress(scale: 0.96))
                        .disableFocusRing()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                ForEach(profile.categories) { cat in
                    VStack(alignment: .leading, spacing: 9) {
                        Text(cat.categoryName.quotaLabel)
                            .font(.sfMono(12, weight: .bold))
                            .foregroundColor(.white)
                        
                        ForEach(cat.windows) { win in
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text(win.windowLabel == "5h" ? "5 小时额度" : (win.windowLabel == "30d" ? "月度额度" : "7 天额度"))
                                        .font(.pingFangSC(10.5, weight: .medium))
                                        .foregroundColor(ThemeColors.textSecondary)
                                    HStack(spacing:4) {
                                        Image(systemName:"clock").font(.system(size:9))
                                        Text(win.resetText.quotaLabel).font(.pingFangSC(9.5))
                                            .lineLimit(1).minimumScaleFactor(0.9).help(win.resetText)
                                    }.foregroundColor(ThemeColors.textMuted)
                                    Spacer(minLength:4)
                                    PanelPercent(value: String(Int(win.percent)), size: 26)
                                }
                                
                                GeometryReader { geo in
                                    let pct = min(1.0, max(0, win.percent / 100.0))
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 2.5).fill(ThemeColors.trackBackground)
                                        RoundedRectangle(cornerRadius: 2.5)
                                            .fill(quotaGradient(for: win.percent))
                                            .frame(width: geo.size.width * CGFloat(pct))
                                    }
                                }
                                .frame(height: 5)
                                

                            }
                        }
                    }
                    
                    if cat.id != profile.categories.last?.id {
                        Color.white.opacity(0.09).frame(height: 0.5)
                    }
                }
            }
            .padding(14)
            .industrialCard(cornerRadius: 12)
            .clickableModule(cornerRadius: 12) { monitor.onOpenDetailWindow?(.aiQuota) }
            
            // Secondary Services Row + Config Path
            VStack(spacing: 8) {
                HStack(spacing: 6) {
                    BrandIcon(name: "Claude", size: 13)
                    Text(quotaMgr.claudeProfile.isActive ? "Claude Code · 已连接" : (ActiveAISource.claude.isDetectedOnMachine ? "Claude Code · 待登录" : "Claude Code · 未检测"))
                    Spacer()
                    Button(action: { monitor.onOpenDetailWindow?(.services) }) {
                        Text("管理服务 ↗")
                            .font(.pingFangSC(10, weight: .medium))
                            .foregroundColor(ThemeColors.accentPurple)
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                }
                .lineLimit(1)
                .font(.pingFangSC(10))
                .foregroundColor(ThemeColors.textMuted)
                .padding(.horizontal, 4)
                
                HStack {
                    let pathStr = activeSource == .antigravity ? "~/.gemini/antigravity/usage.json" : (activeSource == .claude ? "~/.claude/.credentials.json" : "~/.codex/auth.json")
                    Text(pathStr)
                        .font(.sfMono(9.5))
                        .foregroundColor(ThemeColors.textMuted)
                    Spacer()
                    Button(action: {
                        let expanded = (pathStr as NSString).expandingTildeInPath
                        let dir = (expanded as NSString).deletingLastPathComponent
                        NSWorkspace.shared.open(URL(fileURLWithPath: dir))
                    }) {
                        Text("打开目录 ↗")
                            .font(.pingFangSC(10, weight: .medium))
                            .foregroundColor(ThemeColors.textSecondary)
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                }
                .padding(.horizontal, 4)
            }
            .padding(.top, 2)
                }
            }
        }
    }
    
    private func popoverEmptyProviderRow(source: ActiveAISource, iconName: String, name: String) -> some View {
        HStack(spacing: 10) {
            if let img = AIStatusBarView.loadResourceImage(named: iconName) {
                Image(nsImage: img)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 18, height: 18)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            Text(name)
                .font(.sfMono(12.5, weight: .semibold))
                .foregroundColor(.white)
            Spacer()
            Button(action: {
                quotaMgr.openOrDownload(source)
            }) {
                Text(quotaMgr.actionLabel(for: source))
                    .font(.pingFangSC(11, weight: .medium))
                    .foregroundColor(ThemeColors.accentPurple)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(ThemeColors.accentPurple.opacity(0.16), in: Capsule())
            }
            .buttonStyle(.springPress(scale: 0.96))
            .disableFocusRing()
        }
        .padding(.vertical, 10)
    }
    
    // MARK: - Inline Settings Panel
    private var settingsPopoverContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuBarSettingsContentView(monitor: monitor, updateMgr: updateMgr)
            
            Button(action: {
                monitor.showSettingsInPopover = false
                monitor.onOpenDetailWindow?(.dashboard)
            }) {
                HStack(spacing: 6) {
                    Image(systemName: "macwindow")
                        .font(.system(size: 11, weight: .semibold))
                    Text("打开 Pulse 桌面端仪表盘")
                        .font(.pingFangSC(11.5, weight: .semibold))
                }
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Color(hex: 0x22242E), in: RoundedRectangle(cornerRadius: 10))
            }
            .buttonStyle(.springPress(scale: 0.98))
            .disableFocusRing()
        }
    }
    
    // MARK: - Footer
    private var footerView: some View {
        HStack {
            Text("Pulse 脉动")
                .font(.pingFangSC(10, weight: .medium))
                .foregroundColor(ThemeColors.textMuted)
            Spacer()
            if updateMgr.hasUpdate {
                Button(action: { updateMgr.startUpdate() }) {
                    Text("更新 v\(updateMgr.latestVersion)")
                        .font(.sfMono(9.5, weight: .bold))
                        .foregroundColor(ThemeColors.accentGreen)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(ThemeColors.accentGreen.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.plain)
                .disableFocusRing()
            } else {
                Text("v\(UpdateManager.currentVersion)")
                    .font(.sfMono(10, weight: .medium))
                    .foregroundColor(ThemeColors.textMuted)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
    
    // MARK: - Helpers
    private func quotaGradient(for pct: Double) -> LinearGradient {
        if pct <= 20 { return ThemeColors.quotaGradientCritical }
        if pct < 50 { return ThemeColors.quotaGradientWarning }
        return ThemeColors.quotaGradientHealthy
    }
    
    private func formatSpeedParts(_ kb: Double) -> (num: String, unit: String) {
        if kb >= 1024.0 * 1024.0 {
            return (String(format: "%.1f", kb / (1024.0 * 1024.0)), "GB/s")
        } else if kb >= 1024.0 {
            return (String(format: "%.1f", kb / 1024.0), "MB/s")
        } else {
            return (String(format: "%.0f", kb), "KB/s")
        }
    }
}

// MARK: - Compatibility Wrapper for AIPopupView (Routes to Unified Dashboard V2)
struct AIPopupView: View {
    @ObservedObject var quotaMgr: QuotaManager
    var monitor: SystemMonitor? = nil
    var onOpenSystem: () -> Void = {}
    var onClose: () -> Void = {}
    var onExit: () -> Void = {}
    
    var body: some View {
        if let mon = monitor {
            SystemPopupView(monitor: mon, quotaMgr: quotaMgr, onOpenAI: {}, onClose: onClose, onExit: onExit)
        } else {
            Color.clear
        }
    }
}
private struct PanelPercent: View {
    let value: String
    let size: CGFloat
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            DigitalReading(value, size)
            Text("%").font(.sfMono(size * 0.46, weight: .medium))
                .foregroundColor(ThemeColors.textSecondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(value + "%")
    }
}
