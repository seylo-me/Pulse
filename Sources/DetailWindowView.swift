import SwiftUI
import AppKit

// MARK: - Precision Circular Segmented LED Gauge (Matching Figma 202:16229)
struct CircularSegmentGaugeView: View {
    let title: String
    let delay: Double
    let percent: Double // 0..100
    let footerLeft: String
    let footerRight: String
    var pressure: Color? = nil
    
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var started = false

    var body: some View {
        GaugeFace(title: title, target: percent, sweep: started || reduced ? 1 : 0,
                  footerLeft: footerLeft, footerRight: footerRight, pressure: pressure)
            .animation(reduced ? nil : .easeInOut(duration: 0.32), value: percent)
            .task {
                guard !reduced else { started = true; return }
                try? await Task.sleep(nanoseconds: 45_000_000)
                guard !Task.isCancelled else { return }
                withAnimation(.timingCurve(0.22, 0.65, 0.25, 1, duration: 1.05).delay(delay)) {
                    started = true
                }
            }
    }
}

// Keep the opening sweep independent of incoming samples.
private struct GaugeFace: View, Animatable {
    let title: String
    var target: Double
    var sweep: Double
    let footerLeft: String
    let footerRight: String
    let pressure: Color?
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(target, sweep) }
        set { target = newValue.first; sweep = newValue.second }
    }
    private var percent: Double { min(100, max(0, target * sweep)) }
    private var valueText: String { String(format: title == "CPU" ? "%.1f" : "%.0f", percent) }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Canvas { context, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let outerR = min(size.width, size.height) / 2 - 4
                    let innerR = outerR - 10.5
                    let tickOuterR = innerR - 4
                    let tickInnerR = tickOuterR - 3.5
                    let segments = 30
                    let startDeg = 135.0
                    let sweepDeg = 270.0
                    let segGapDeg = 2.0
                    let segSweep = (sweepDeg - Double(segments - 1) * segGapDeg) / Double(segments)
                    let litCount = percent / 100 * Double(segments)
                    
                    for i in 0..<segments {
                        let a0 = Angle.degrees(startDeg + Double(i) * (segSweep + segGapDeg))
                        let a1 = Angle.degrees(a0.degrees + segSweep)
                        var path = Path()
                        path.addArc(center: center, radius: outerR, startAngle: a0, endAngle: a1, clockwise: false)
                        path.addArc(center: center, radius: innerR, startAngle: a1, endAngle: a0, clockwise: true)
                        path.closeSubpath()
                        
                        let fraction = min(1, max(0, litCount - Double(i)))
                        let isLit = fraction > 0
                        context.fill(path, with: .color(.white.opacity(0.08)))
                        if isLit {
                            var light = context
                            light.opacity = fraction
                            light.fill(path, with: .linearGradient(Gradient(colors: UsageBand(target).colors),
                                startPoint: CGPoint(x: 0,y: size.height), endPoint: CGPoint(x: size.width,y: 0)))
                        }
                        
                        // Delicate inner radial tick
                        let midAngle = Angle.degrees((a0.degrees + a1.degrees) / 2.0)
                        var tick = Path()
                        tick.move(to: CGPoint(x: center.x + CGFloat(cos(midAngle.radians)) * tickInnerR, y: center.y + CGFloat(sin(midAngle.radians)) * tickInnerR))
                        tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(midAngle.radians)) * tickOuterR, y: center.y + CGFloat(sin(midAngle.radians)) * tickOuterR))
                        context.stroke(tick, with: .color(Color.white.opacity(isLit ? 0.28 : 0.10)), lineWidth: 0.9)
                    }
                }
                .frame(width: 152, height: 152)
                
                // Center Label + Dot-Matrix Readout + 0/100 scale
                VStack(spacing: 4) {
                    Text(title)
                        .font(.sfMono(10, weight: .bold))
                        .foregroundColor(ThemeColors.textSecondary)
                    
                        .overlay(alignment:.trailing) {
                            if let pressure { Circle().fill(pressure).frame(width:6,height:6).offset(x:10) }
                        }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        DigitalReading(valueText, valueText.count > 4 ? 23 : 29)
                        Text("%")
                            .font(.sfMono(9.5, weight: .bold))
                            .foregroundColor(ThemeColors.textSecondary)
                            .padding(.bottom, 1)
                    }
                }
                .offset(y: -2)
                
                // 0 and 100 scale markers at bottom arc ends
                HStack {
                    Text("0")
                    Spacer()
                    Text("100")
                }
                .font(.sfMono(8.5, weight: .medium))
                .foregroundColor(ThemeColors.textMuted)
                .frame(width: 68)
                .offset(y: 44)
            }
            
            // Clean unified footer caption (No stray dot!)
            HStack(spacing: 10) {
                Text(footerLeft)
                if !footerRight.isEmpty {
                    Text(footerRight)
                }
            }
            .font(.sfMono(10.5, weight: .medium))
            .foregroundColor(ThemeColors.textSecondary)
            .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Pulse Desktop 5-Page Window (Matching Figma 202:16229)
struct PulseDetailWindowView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var quotaMgr: QuotaManager
    @ObservedObject var updateMgr: UpdateManager
    @State private var hideAccountEmail: Bool = true
    @State private var copiedNotice: String? = nil
    
    private func copyToClipboard(_ text: String, label: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && clean != "--" else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(clean, forType: .string)
        withAnimation(.easeInOut(duration: 0.14)) { copiedNotice = "已复制 \(label)" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            withAnimation(.easeInOut(duration: 0.18)) { copiedNotice = nil }
        }
    }
    
    var body: some View {
        HStack(spacing: 0) {
            // ── Left Sidebar (184pt, Pure Tonal Separation - Zero Divider Line)
            sidebarView
                .frame(width: 184)
            
            if monitor.selectedDetailModule == .network || monitor.selectedDetailModule == .services {
                Group {
                    if monitor.selectedDetailModule == .network { networkPage } else { servicesPage }
                }
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
            } else {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    switch monitor.selectedDetailModule {
                    case .dashboard, .hardware:
                        let dashboard = monitor.selectedDetailModule == .dashboard
                        pageHeader(title: dashboard ? "仪表盘" : "硬件状态",
                                   subtitle: dashboard ? "本机概览 / 已运行 \(monitor.snapshot.uptime)" :
                                    "\(monitor.snapshot.cpuBrand)  /  \(monitor.snapshot.gpuBrand)")
                        fourGaugesCard
                        if dashboard { dashboardPage } else { hardwarePage }
                    case .network:
                        EmptyView()
                    case .aiQuota:
                        aiQuotaPage
                    case .services:
                        EmptyView()
                    case .settings:
                        settingsPage
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .id(monitor.selectedDetailModule == .hardware ? DetailModule.dashboard : monitor.selectedDetailModule)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
        .frame(minWidth: 980, minHeight: 680)
        .background(PulseDesktopCanvasBackdrop())
        .preferredColorScheme(.dark)
        .overlay(
            Group {
                if let notice = copiedNotice {
                    Text(notice)
                        .font(.pingFangSC(11, weight: .medium))
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Color.black.opacity(0.82), in: Capsule())
                        .padding(.bottom, 20)
                        .transition(.opacity)
                }
            },
            alignment: .bottom
        )
    }
    
    // MARK: - Left Sidebar (184pt, Matching Figma 202:16231)
    private var sidebarView: some View {
        VStack(alignment: .leading, spacing: 0) {
            // macOS traffic lights clearance
            Spacer().frame(height: 11)
            
            // Brand Header
            HStack(spacing: 10) {
                PulseBrandBadge()
                Text("Pulse")
                    .font(.sfSans(18, weight: .bold))
                    .foregroundColor(.white)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            
            // Group 1: 这台 Mac
            Text("这台 Mac")
                .font(.pingFangSC(10.5, weight: .medium))
                .foregroundColor(ThemeColors.textMuted)
                .padding(.horizontal, 22)
                .padding(.bottom, 10)
            
            VStack(spacing: 6) {
                sidebarButton(for: .dashboard)
                sidebarButton(for: .hardware)
                sidebarButton(for: .network)
            }
            .padding(.horizontal, 12)
            
            // Group 2: AI 工作区
            Text("AI 工作区")
                .font(.pingFangSC(10.5, weight: .medium))
                .foregroundColor(ThemeColors.textMuted)
                .padding(.horizontal, 22)
                .padding(.top, 26)
                .padding(.bottom, 10)
            
            VStack(spacing: 6) {
                sidebarButton(for: .aiQuota)
                sidebarButton(for: .services)
            }
            .padding(.horizontal, 12)
            
            Spacer()
            
            // Bottom: 偏好设置 + Hardware Spec
            VStack(alignment: .leading, spacing: 14) {
                sidebarButton(for: .settings)
                    .padding(.horizontal, 12)
                
                VStack(alignment: .leading, spacing: 3) {
                    Text(shortCPUName(monitor.snapshot.cpuBrand))
                        .font(.sfMono(12, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text("\(monitor.snapshot.cpuCores) 核 · \(Int(round(monitor.snapshot.memTotalGB))) GB")
                        .font(.sfMono(10.5, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                }
                .padding(.horizontal, 22)
            }
            .padding(.bottom, 22)
        }
        .background(PulseDesktopSidebarBackdrop())
    }
    
    private func sidebarButton(for mod: DetailModule) -> some View {
        let isSelected = (monitor.selectedDetailModule == mod)
        return Button(action: {
            guard !isSelected else { return }
            monitor.selectedDetailModule = mod
            if mod == .aiQuota || mod == .services {
                quotaMgr.fetchAntigravityLiveDaemonQuota(force: false)
                quotaMgr.fetchCodexLiveQuota(force: false)
            }
        }) {
            HStack(spacing: 11) {
                NavigationGlyph(module: mod, hover: hoveredModule == mod)
                    .foregroundColor(isSelected ? ThemeColors.accentPurple : ThemeColors.textSecondary)
                    .frame(width: 18)
                Text(mod.title)
                    .font(.pingFangSC(13, weight: isSelected ? .semibold : .medium))
                    .foregroundColor(isSelected ? .white : ThemeColors.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isSelected ? Color(hex: 0x302841) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
        .disableFocusRing()
        .onHover { inside in
            if inside { hoveredModule = mod } else if hoveredModule == mod { hoveredModule = nil }
        }
    }
    @State private var hoveredModule: DetailModule?
    
    // MARK: - Shared 4-Gauge Hardware Card
    private var fourGaugesCard: some View {
        HStack(spacing: 12) {
            CircularSegmentGaugeView(
                title: "CPU",
                delay: 0,
                percent: monitor.snapshot.cpuUsage,
                footerLeft: monitor.snapshot.cpuFreq,
                footerRight: monitor.snapshot.cpuTemp == "—" ? "" : monitor.snapshot.cpuTemp
            ).help("基准频率 · 没有独立的 CPU 温度读数")
            CircularSegmentGaugeView(
                title: "GPU",
                delay: 0.055,
                percent: monitor.snapshot.gpuUsage,
                footerLeft: monitor.snapshot.refreshLabel,
                footerRight: monitor.snapshot.gpuTemp
            ).help(monitor.snapshot.graphicsHint)
            CircularSegmentGaugeView(
                title: "MEM",
                delay: 0.11,
                percent: monitor.snapshot.memUsage,
                footerLeft: String(format: "%.1f / %.0f GB", monitor.snapshot.memUsedGB, monitor.snapshot.memTotalGB),
                footerRight: "", pressure: monitor.pressureColor
            ).help("系统内存压力 · " + monitor.pressureLevel)
            CircularSegmentGaugeView(
                title: "SSD",
                delay: 0.165,
                percent: monitor.snapshot.diskUsage,
                footerLeft: String(format: "%.0f / %.0f GB", monitor.snapshot.diskUsedGB, monitor.snapshot.diskTotalGB),
                footerRight: ""
            ).help(String(format:"剩余 %.1f GB",monitor.snapshot.diskTotalGB-monitor.snapshot.diskUsedGB) + " · " + monitor.diskRates)
        }
        .id(monitor.gaugeOpening)
        .padding(.vertical, 18)
        .padding(.horizontal, 16)
        .desktopCard()
    }
    
    // MARK: - PAGE 1: 仪表盘 (Dashboard)
    private var dashboardPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Middle Row: 实时流量 | 资源占用排行
            HStack(spacing: 16) {
                // Live Traffic Card
                liveTrafficCard(showLink: true)
                    .frame(maxWidth: .infinity)
                
                // Top Resource Usage Card
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("资源占用排行")
                            .font(.pingFangSC(13, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Button(action: { monitor.selectedDetailModule = .hardware }) {
                            Text("硬件详情 ↗")
                                .font(.pingFangSC(11, weight: .medium))
                                .foregroundColor(ThemeColors.accentPurple)
                        }
                        .buttonStyle(.plain)
                        .disableFocusRing()
                    }
                    
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("内存 TOP 3")
                                .font(.pingFangSC(10.5, weight: .semibold))
                                .foregroundColor(ThemeColors.accentCyan)
                            ForEach(monitor.topMemProcesses.prefix(3)) { item in
                                miniRankRow(item: item, color: ThemeColors.accentCyan)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        
                        VStack(alignment: .leading, spacing: 8) {
                            Text("CPU TOP 3")
                                .font(.pingFangSC(10.5, weight: .semibold))
                                .foregroundColor(ThemeColors.accentPurple)
                            if monitor.topCPUProcesses.isEmpty { Text("正在采样…").font(.caption).foregroundColor(.secondary) }
                            ForEach(monitor.topCPUProcesses.prefix(3)) { item in
                                miniRankRow(item: item, color: ThemeColors.accentPurple)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .desktopCard()
            }
            .frame(height: 184)
            
            // Bottom Card: AI 剩余额度 Summary
            aiSummaryCard
        }
    }
    
    private func miniRankRow(item: ResourceProcessItem, color: Color) -> some View {
        VStack(spacing: 4) {
            HStack {
                ProcessIcon(item:item).frame(width:14,height:14)
                Text(item.name)
                    .font(.sfMono(10.5, weight: .medium))
                    .foregroundColor(.white)
                    .lineLimit(1)
                Spacer()
                Text(item.valueText)
                    .font(.sfMono(10.5, weight: .semibold))
                    .foregroundColor(ThemeColors.textSecondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.08))
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(color)
                        .frame(width: max(4, geo.size.width * CGFloat(item.ratio)))
                }
            }
            .frame(height: 3)
        }
        .contentShape(Rectangle())
        .help(item.name)
        .contextMenu { ProcessMenu.actions(item) }
    }
    
    private enum QuotaColumns {
        static let provider: CGFloat = 300
        static let period: CGFloat = 254
    }

    private var aiSummaryCard: some View {
        let agy = quotaMgr.antigravityProfile
        let cdx = quotaMgr.codexProfile
        let claude = quotaMgr.claudeProfile
        let cursor = quotaMgr.cursorProfile
        let copilot = quotaMgr.copilotProfile
        let hasAnyQuota = !agy.categories.isEmpty || !cdx.categories.isEmpty || !claude.categories.isEmpty || !cursor.categories.isEmpty || !copilot.categories.isEmpty
        
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                Text("AI 剩余额度")
                    .font(.pingFangSC(13, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(width: QuotaColumns.provider, alignment: .leading)
                if hasAnyQuota {
                    Text("5 小时")
                        .font(.pingFangSC(11, weight: .medium))
                        .foregroundColor(ThemeColors.textMuted)
                        .frame(width: QuotaColumns.period, alignment: .leading)
                    Text("7 天")
                        .font(.pingFangSC(11, weight: .medium))
                        .foregroundColor(ThemeColors.textMuted)
                }
                Spacer()
                Button(action: { monitor.selectedDetailModule = hasAnyQuota ? .aiQuota : .services }) {
                    Text(hasAnyQuota ? "查看全部 ↗" : "管理服务 ↗")
                        .font(.pingFangSC(11, weight: .medium))
                        .foregroundColor(ThemeColors.accentPurple)
                }
                .buttonStyle(.plain)
                .disableFocusRing()
            }
            
            if !hasAnyQuota {
                // ── Exact Figma 215:4738 Dashboard Empty State (2 Side-by-Side Provider Launch Tiles)
                Text("登录本机应用后，即可在这里查看剩余额度和重置时间。")
                    .font(.pingFangSC(11.5, weight: .regular))
                    .foregroundColor(ThemeColors.textMuted)
                    .padding(.top, -4)
                
                HStack(spacing: 12) {
                    dashboardEmptyProviderTile(source: .antigravity, iconName: "Antigravity", name: "Antigravity")
                    dashboardEmptyProviderTile(source: .codex, iconName: "Codex", name: "Codex")
                }
                .padding(.top, 4)
            } else {
                Spacer().frame(height: 2)
                
                ForEach(agy.categories) { cat in
                    let w5 = cat.windows.first(where: { $0.windowLabel == "5h" })?.percent ?? -1
                    let w7 = cat.windows.first(where: { $0.windowLabel == "7d" })?.percent ?? -1
                    aiSummaryRow(iconName: "Antigravity", brand: "Antigravity", sub: cat.categoryName.quotaLabel, p5: w5, p7: w7)
                }
                
                if let cdxCat = cdx.categories.first {
                    let w5 = cdxCat.windows.first(where: { $0.windowLabel == "5h" })?.percent ?? -1
                    let w7 = cdxCat.windows.first(where: { $0.windowLabel == "7d" })?.percent ?? -1
                    aiSummaryRow(iconName: "Codex", brand: "Codex", sub: "", p5: w5, p7: w7)
                }
                
                if let claudeCat = claude.categories.first {
                    let w5 = claudeCat.windows.first(where: { $0.windowLabel == "5h" })?.percent ?? -1
                    let w7 = claudeCat.windows.first(where: { $0.windowLabel == "7d" })?.percent ?? -1
                    aiSummaryRow(iconName: "Claude", brand: "Claude Code", sub: "", p5: w5, p7: w7)
                }
                
                if let cursorCat = cursor.categories.first {
                    let w30 = cursorCat.windows.first(where: { $0.windowLabel == "30d" })?.percent ?? -1
                    aiSummaryRow(iconName: "Cursor", brand: "Grok Build", sub: "月度", p5: -1, p7: w30)
                }
                
                if let copilotCat = copilot.categories.first {
                    let w30 = copilotCat.windows.first(where: { $0.windowLabel == "30d" })?.percent ?? -1
                    aiSummaryRow(iconName: "GitHub Copilot", brand: "Copilot", sub: "月度", p5: -1, p7: w30)
                }
            }
        }
        .padding(18)
        .desktopCard()
    }
    
    private func dashboardEmptyProviderTile(source: ActiveAISource, iconName: String, name: String) -> some View {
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
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
    
    private func aiSummaryRow(iconName: String, brand: String, sub: String, p5: Double, p7: Double) -> some View {
        HStack(alignment: .center, spacing: 0) {
            HStack(spacing: 8) {
                if let img = AIStatusBarView.loadResourceImage(named: iconName) {
                    Image(nsImage: img).resizable().scaledToFit().frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Text(brand)
                    .font(.sfMono(12, weight: .semibold))
                    .foregroundColor(.white)
                if !sub.isEmpty {
                    Text(sub)
                        .font(.sfMono(11, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                        .lineLimit(1)
                }
            }
            .frame(width: QuotaColumns.provider, alignment: .leading)
            
            quotaMiniBar(pct: p5)
                .frame(width: QuotaColumns.period, alignment: .leading)
            
            quotaMiniBar(pct: p7)
                .frame(width: 226, alignment: .leading)
        }
        .padding(.vertical, 3)
    }
    
    private func quotaMiniBar(pct: Double) -> some View {
        HStack(spacing: 10) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5).fill(Color.white.opacity(0.08))
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(quotaBarGradient(pct))
                        .frame(width: max(0, geo.size.width * CGFloat(min(1.0, pct / 100.0))))
                }
            }
            .frame(width: 176, height: 5)
            
            Text(pct < 0 ? "—" : "\(Int(pct))%")
                .font(.sfMono(11.5, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 40, alignment: .trailing)
        }
    }
    
    // MARK: - PAGE 2: 硬件状态 (Hardware)
    private var hardwarePage: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Process Usage Card (8 rows dual column + Right-Click Force Quit)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("进程占用")
                        .font(.pingFangSC(14, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("驻留内存 · 整机 CPU · 悬停固定排序，右键查看操作")
                        .font(.pingFangSC(10.5))
                        .foregroundColor(ThemeColors.textMuted)
                }
                
                HStack(alignment: .top, spacing: 28) {
                    // Left: MEM ↓
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("应用与进程")
                                .font(.pingFangSC(10.5))
                                .foregroundColor(ThemeColors.textMuted)
                            Spacer()
                            Text("MEM ↓")
                                .font(.sfMono(10.5, weight: .semibold))
                                .foregroundColor(ThemeColors.accentCyan)
                        }
                        ProcessColumn(items:monitor.topMemProcesses, tint:ThemeColors.accentCyan)
                    }
                    .frame(maxWidth: .infinity)
                    
                    // Right: CPU ↓
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("应用与进程")
                                .font(.pingFangSC(10.5))
                                .foregroundColor(ThemeColors.textMuted)
                            Spacer()
                            Text("CPU ↓")
                                .font(.sfMono(10.5, weight: .semibold))
                                .foregroundColor(ThemeColors.accentPurple)
                        }
                        ProcessColumn(items:monitor.topCPUProcesses, tint:ThemeColors.accentPurple)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(20)
            .desktopCard()
        }
    }
    

    // MARK: - PAGE 3: 网络详情 (Network)
    @State private var networkOrder: [String]?
    private var trafficRows: [ProcessItem] {
        let rows = monitor.networkProcesses
        guard let networkOrder else { return rows }
        let positions = Dictionary(uniqueKeysWithValues:networkOrder.enumerated().map { ($1,$0) })
        return rows.sorted { (positions[$0.id] ?? Int.max) < (positions[$1.id] ?? Int.max) }
    }

    private var networkPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            pageHeader(title: "网络详情", subtitle: "\(monitor.networkInfo.ssid)  /  \(monitor.networkInfo.wifiBand)  /  \(monitor.networkInfo.wifiRate)")
            
            HStack(spacing: 16) {
                liveTrafficCard(showLink: false)
                    .frame(maxWidth: .infinity)
                
                // Network Connection Details Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("网络连接")
                            .font(.pingFangSC(13, weight: .semibold))
                            .foregroundColor(.white)
                        Spacer()
                        Text("信道 \(monitor.networkInfo.channelLabel)")
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.textMuted)
                    }
                    
                    networkInfoRow(
                        label: monitor.networkInfo.isProxyActive ? "代理出口" : "公网出口",
                        value: monitor.networkInfo.publicIPv4,
                        location: monitor.networkInfo.proxyLocation,
                        flag: monitor.networkInfo.countryFlag
                    )
                    Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                    networkInfoRow(label: "直连", value: monitor.networkInfo.directIPv4, location: monitor.networkInfo.directLocation)
                    Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                    networkInfoRow(label: "本地", value: monitor.networkInfo.localIPv4)
                }
                .padding(18)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .desktopCard()
            }
            .frame(height: 184)
            
            // Process Traffic Table (nettop)
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing:8) {
                    Text("进程流量").font(.pingFangSC(14, weight:.semibold))
                    Text(String(monitor.networkProcesses.count))
                        .font(.sfMono(10.5)).foregroundColor(ThemeColors.textSecondary)
                        .padding(.horizontal,7).padding(.vertical,2)
                        .background(Color.white.opacity(0.06), in: Capsule())
                }
                HStack(spacing:10) {
                    Text("应用与进程")
                    Spacer()
                    Text("PID").frame(width:70,alignment:.trailing)
                    Text("↑ 上传").foregroundColor(ThemeColors.accentPurple).frame(width:110,alignment:.trailing)
                    Text("↓ 下载").foregroundColor(ThemeColors.accentCyan).frame(width:110,alignment:.trailing)
                }
                .font(.pingFangSC(10.5, weight:.semibold))
                .foregroundColor(ThemeColors.textMuted)
                .padding(.trailing,14)

                ScrollView(.vertical, showsIndicators:true) {
                    LazyVStack(spacing:0) {
                        if monitor.networkProcesses.isEmpty { Text("暂无进程流量数据").foregroundColor(.secondary) }
                        ForEach(trafficRows) { proc in
                            let owner = monitor.topMemProcesses.first { !proc.pids.isEmpty && proc.pids.isSubset(of:$0.pids) && $0.target != nil }
                            HStack(spacing: 10) {
                                if let owner { ProcessIcon(item:owner).frame(width:22,height:22) }
                                else { ProcessIcon(traffic:proc).frame(width:22,height:22) }
                                Text(proc.name)
                                    .font(.sfMono(12, weight: .medium))
                                    .lineLimit(1).truncationMode(.middle)
                                    .frame(maxWidth:.infinity, alignment:.leading)
                                    .help(proc.name)
                                    .foregroundColor(.white)
                                Text(proc.pids.first.map { String($0) } ?? "—")
                                    .font(.sfMono(10.5)).foregroundColor(ThemeColors.textMuted)
                                    .frame(width:70,alignment:.trailing)
                                Text(proc.uploadSpeed)
                                    .font(.sfMono(11.5, weight: .medium))
                                    .foregroundColor(ThemeColors.textSecondary)
                                    .frame(width: 110, alignment: .trailing)
                                Text(proc.downloadSpeed)
                                    .font(.sfMono(11.5, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 110, alignment: .trailing)
                            }
                            .frame(height:36)
                            .contentShape(Rectangle())
                            .contextMenu {
                                if let item = owner { ProcessMenu.actions(item) }
                                else { Text("无法唯一确认应用") }
                            }
                        }
                    }
                    .padding(.trailing,14)
                }
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .onHover { inside in networkOrder = inside ? monitor.networkProcesses.map(\.id) : nil }
                .onDisappear { networkOrder = nil }
            }
            .padding(20)
            .desktopCard()
        }
    }
    
    private func networkInfoRow(label: String, value: String, location: String = "", flag: String = "") -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.pingFangSC(11.5))
                .foregroundColor(ThemeColors.textMuted)
            Spacer()
            HStack(spacing: 6) {
                Text(value)
                    .font(.sfMono(11.5, weight: .medium))
                    .foregroundColor(.white)
                if !location.isEmpty {
                    if !flag.isEmpty || label.contains("代理") || label.contains("公网") {
                        CircularFlagBadge(flag: flag, locationHint: location, size: 14)
                    }
                    Text(location)
                        .font(.sfMono(11.5, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                }
            }
            .help("点击复制完整 IP")
            .onTapGesture { copyToClipboard(value, label: label) }
        }
    }
    
    private func liveTrafficCard(showLink: Bool) -> some View {
        let up = formatSpeedParts(monitor.snapshot.uploadSpeed)
        let down = formatSpeedParts(monitor.snapshot.downloadSpeed)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("实时流量")
                    .font(.pingFangSC(13, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
                if showLink {
                    Button(action: { monitor.selectedDetailModule = .network }) {
                        Text("网络详情 ↗")
                            .font(.pingFangSC(11, weight: .medium))
                            .foregroundColor(ThemeColors.accentPurple)
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                } else {
                    Text("Wi-Fi")
                        .font(.sfMono(10.5, weight: .semibold))
                        .foregroundColor(ThemeColors.accentCyan)
                }
            }
            
            HStack(spacing: 28) {
                HStack(alignment: .bottom, spacing: 5) {
                    Text("↑")
                        .font(.sfMono(13, weight: .bold))
                        .foregroundColor(ThemeColors.accentPurple)
                    DigitalReading(up.num,26)
                    Text(up.unit)
                        .font(.sfMono(9.5))
                        .foregroundColor(ThemeColors.textMuted)
                }
                HStack(alignment: .bottom, spacing: 5) {
                    Text("↓")
                        .font(.sfMono(13, weight: .bold))
                        .foregroundColor(ThemeColors.accentCyan)
                    DigitalReading(down.num,26)
                    Text(down.unit)
                        .font(.sfMono(9.5))
                        .foregroundColor(ThemeColors.textMuted)
                }
                Spacer()
            }
            
            PulseDotSpectrumView(bars: monitor.spectrumBars, dotCount: 7, barHeight: 38)
            
            HStack {
                Text("累计上传  \(monitor.snapshot.uploadTotal)")
                    .font(.sfMono(10.5))
                    .foregroundColor(ThemeColors.textSecondary)
                Spacer()
                Text("累计下载  \(monitor.snapshot.downloadTotal)")
                    .font(.sfMono(10.5))
                    .foregroundColor(ThemeColors.textSecondary)
            }
        }
        .padding(18)
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .desktopCard()
    }
    
    // MARK: - PAGE 4: AI 额度 (AI Quota)
    private var aiQuotaPage: some View {
        let agy = quotaMgr.antigravityProfile
        let cdx = quotaMgr.codexProfile
        let claude = quotaMgr.claudeProfile
        let cursor = quotaMgr.cursorProfile
        let copilot = quotaMgr.copilotProfile
        let modelCount = agy.categories.count + cdx.categories.count + claude.categories.count + cursor.categories.count + copilot.categories.count
        let hasAnyQuota = modelCount > 0
        
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                pageHeader(
                    title: "AI 额度",
                    subtitle: quotaMgr.hasAnyConnectedAI
                        ? "已连接 \(quotaMgr.connectedSources.count) 个服务  /  \(modelCount) 组模型"
                        : "尚未连接 AI 服务"
                )
                Spacer()
                HStack(spacing: 8) {
                    // Auto-Scan Mode Status Pill
                    HStack(spacing: 6) {
                        Circle()
                            .fill(quotaMgr.autoScanEnabled ? ThemeColors.accentGreen : ThemeColors.textMuted)
                            .frame(width: 6, height: 6)
                        Text(quotaMgr.isScanning ? "扫描中..." : (quotaMgr.autoScanEnabled ? "自动扫描已开启" : "自动扫描已关闭"))
                            .font(.pingFangSC(11, weight: .medium))
                            .foregroundColor(quotaMgr.autoScanEnabled ? ThemeColors.accentGreen : ThemeColors.textMuted)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background((quotaMgr.autoScanEnabled ? ThemeColors.accentGreen.opacity(0.12) : Color.white.opacity(0.05)), in: Capsule())
                    
                    Button(action: {
                        quotaMgr.refreshAllLiveQuotas()
                    }) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5))
                            Text("扫描")
                                .font(.pingFangSC(11, weight: .medium))
                        }
                        .foregroundColor(ThemeColors.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.springPress(scale: 0.96))
                    .disableFocusRing()
                }
            }
            
            // Account Cards (Antigravity + Codex + any other connected services)
            HStack(spacing: 16) {
                aiAccountCard(source: .antigravity, iconName: "Antigravity", name: "Antigravity", plan: agy.plan, email: agy.accountEmail, active: agy.ready)
                aiAccountCard(source: .codex, iconName: "Codex", name: "Codex", plan: cdx.plan, email: cdx.accountEmail, active: cdx.ready)
                if claude.isActive || !claude.categories.isEmpty {
                    aiAccountCard(source: .claude, iconName: "Claude", name: "Claude Code", plan: claude.plan, email: claude.accountEmail, active: claude.ready)
                }
                if cursor.isActive || !cursor.categories.isEmpty {
                    aiAccountCard(source: .cursor, iconName: "Cursor", name: "Grok Build", plan: cursor.plan, email: cursor.accountEmail, active: cursor.ready)
                }
                if copilot.isActive || !copilot.categories.isEmpty {
                    aiAccountCard(source: .copilot, iconName: "GitHub Copilot", name: "Copilot", plan: copilot.plan, email: copilot.accountEmail, active: copilot.ready)
                }
            }
            
            // Model Remaining Quota Card (Dot-Matrix Numbers, 5h | 7d — or Figma 215:4738 Centered Empty State)
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text(hasAnyQuota ? "模型剩余额度" : "模型额度")
                        .font(.pingFangSC(13, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 240, alignment: .leading)
                    if hasAnyQuota {
                        Text("5 小时")
                            .font(.pingFangSC(11))
                            .foregroundColor(ThemeColors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("7 天")
                            .font(.pingFangSC(11))
                            .foregroundColor(ThemeColors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                
                if !hasAnyQuota {
                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            if let agyImg = AIStatusBarView.loadResourceImage(named: "Antigravity") {
                                Image(nsImage: agyImg)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            if let cdxImg = AIStatusBarView.loadResourceImage(named: "Codex") {
                                Image(nsImage: cdxImg)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 32, height: 32)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        
                        Text("登录后即可查看模型额度")
                            .font(.pingFangSC(15, weight: .semibold))
                            .foregroundColor(.white)
                        
                        Text("在 Antigravity 或 Codex 中登录，再回到 Pulse。\n连接成功后，这里会显示各模型的剩余额度和重置时间。")
                            .font(.pingFangSC(11.5, weight: .regular))
                            .foregroundColor(ThemeColors.textMuted)
                            .multilineTextAlignment(.center)
                            .lineSpacing(4)
                        
                        Button(action: { quotaMgr.refreshAllLiveQuotas() }) {
                            Text("重新检测")
                                .font(.pingFangSC(12, weight: .medium))
                                .foregroundColor(ThemeColors.accentPurple)
                                .padding(.horizontal, 22)
                                .padding(.vertical, 8)
                                .background(ThemeColors.accentPurple.opacity(0.18), in: Capsule())
                        }
                        .buttonStyle(.springPress(scale: 0.96))
                        .disableFocusRing()
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 44)
                } else {
                    Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                    
                    ForEach(agy.categories) { cat in
                        aiQuotaDetailRow(title: cat.categoryName.quotaLabel, provider: "Antigravity", windows: cat.windows)
                        Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                    }
                    
                    if let cdxCat = cdx.categories.first {
                        aiQuotaDetailRow(title: cdxCat.categoryName.quotaLabel, provider: "Codex", windows: cdxCat.windows)
                        if !claude.categories.isEmpty {
                            Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                        }
                    }
                    
                    if let claudeCat = claude.categories.first {
                        aiQuotaDetailRow(title: claudeCat.categoryName.quotaLabel, provider: "Claude Code", windows: claudeCat.windows)
                        if !cursor.categories.isEmpty || !copilot.categories.isEmpty {
                            Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                        }
                    }
                    
                    if let cursorCat = cursor.categories.first {
                        aiQuotaDetailRow(title: cursorCat.categoryName.quotaLabel, provider: "Grok Build · 月度", windows: cursorCat.windows)
                        if !copilot.categories.isEmpty {
                            Rectangle().fill(Color.white.opacity(0.04)).frame(height: 0.5)
                        }
                    }
                    
                    if let copilotCat = copilot.categories.first {
                        aiQuotaDetailRow(title: copilotCat.categoryName.quotaLabel, provider: "GitHub Copilot · 月度", windows: copilotCat.windows)
                    }
                }
            }
            .padding(20)
            .desktopCard()
            
            // Other AI Services Footer Card (Live auto-scanned quota coding tools)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("自动扫描覆盖服务")
                        .font(.pingFangSC(13, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Button(action: { monitor.selectedDetailModule = .services }) {
                        Text("管理服务 ↗")
                            .font(.pingFangSC(11, weight: .medium))
                            .foregroundColor(ThemeColors.accentPurple)
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                }
                
                HStack(spacing: 12) {
                    otherServiceChip(name: "Claude Code", status: claudeState)
                    otherServiceChip(name: "Grok Build", status: cursorState)
                    otherServiceChip(name: "GitHub Copilot", status: copilotState)
                    otherServiceChip(name: "Gemini CLI", status: "规划中")
                }
            }
            .padding(18)
            .desktopCard()
        }
    }
    
    private func aiAccountCard(source: ActiveAISource, iconName: String, name: String, plan: String, email: String, active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let img = AIStatusBarView.loadResourceImage(named: iconName) {
                    Image(nsImage: img).resizable().scaledToFit().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Text(name)
                    .font(.sfMono(14, weight: .bold))
                    .foregroundColor(.white)
                Spacer()
                Text(active ? "已连接" : "未连接")
                    .font(.pingFangSC(11, weight: .semibold))
                    .foregroundColor(active ? ThemeColors.accentCyan : ThemeColors.textMuted)
            }
            if active {
                HStack {
                    Text(plan)
                        .font(.sfMono(12, weight: .medium))
                        .foregroundColor(ThemeColors.textSecondary)
                    Spacer()
                    Button(action: { hideAccountEmail.toggle() }) {
                        HStack(spacing: 4) {
                            Text(hideAccountEmail ? "账号已隐藏" : email)
                                .font(.pingFangSC(10.5))
                                .foregroundColor(ThemeColors.textMuted)
                                .lineLimit(1)
                            Image(systemName: hideAccountEmail ? "eye.slash" : "eye")
                                .font(.system(size: 10))
                                .foregroundColor(ThemeColors.textMuted)
                        }
                    }
                    .buttonStyle(.plain)
                    .disableFocusRing()
                }
            } else {
                Button(action: {
                    quotaMgr.openOrDownload(source)
                }) {
                    Text(quotaMgr.isAppInstalled(source) ? "打开应用并登录 ↗" : "下载应用 ↗")
                        .font(.pingFangSC(11.5, weight: .medium))
                        .foregroundColor(ThemeColors.accentPurple)
                }
                .buttonStyle(.plain)
                .disableFocusRing()
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .desktopCard()
    }
    
    private func aiQuotaDetailRow(title: String, provider: String, windows: [RollingWindowQuota]) -> some View {
        let w5 = windows.first(where: { $0.windowLabel == "5h" })
        let w7 = windows.first(where: { $0.windowLabel == "7d" }) ?? windows.first(where: { $0.windowLabel == "30d" })
        
        return HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.sfMono(13, weight: .semibold))
                    .foregroundColor(.white)
                Text(provider)
                    .font(.sfMono(11))
                    .foregroundColor(ThemeColors.textMuted)
            }
            .frame(width: 224, alignment: .leading)
            
            aiDotQuotaBlock(win: w5)
                .frame(maxWidth: .infinity, alignment: .leading)
            
            aiDotQuotaBlock(win: w7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 6)
    }
    
    private func aiDotQuotaBlock(win: RollingWindowQuota?) -> some View {
        let pct = win?.percent ?? -1
        let reset = win?.resetText.quotaLabel ?? "暂无数据"
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .bottom, spacing: 3) {
                if win != nil { DigitalReading(String(Int(pct)),27) } else { Text("—") }
                Text(win == nil ? "" : "%")
                    .font(.sfMono(10, weight: .medium))
                    .foregroundColor(ThemeColors.textMuted)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2.5).fill(Color.white.opacity(0.08))
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(quotaBarGradient(pct))
                        .frame(width: max(0, geo.size.width * CGFloat(min(1.0, pct / 100.0))))
                }
            }
            .frame(height: 5)
            Text(reset)
                .font(.pingFangSC(10))
                .foregroundColor(ThemeColors.textMuted)
                .lineLimit(1)
        }
    }
    
    private func otherServiceChip(name: String, status: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing:4) {
                BrandIcon(name:name,size:14)
                Text(name).font(.sfMono(10.5,weight:.semibold))
                    .foregroundColor(ThemeColors.textSecondary).lineLimit(1).minimumScaleFactor(0.85)
            }
            Text(status)
                .font(.pingFangSC(10))
                .foregroundColor(ThemeColors.textMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: - PAGE 5: 服务管理 (Service Management)
    private var claudeState: String { quotaMgr.claudeProfile.isActive ? "已连接" : (ActiveAISource.claude.isDetectedOnMachine ? "待登录" : "自动扫描") }
    private var cursorState: String { quotaMgr.cursorProfile.isActive ? "已连接" : (ActiveAISource.cursor.isDetectedOnMachine ? "待登录" : "自动扫描") }
    private var copilotState: String { quotaMgr.copilotProfile.isActive ? "已连接" : (ActiveAISource.copilot.isDetectedOnMachine ? "待登录" : "自动扫描") }
    private var deepState: String { quotaMgr.deepseekProfile.accountType.contains("检测到") ? "已检测" : "未检测" }
    private var connected: Int { quotaMgr.connectedSources.count }
    private struct Service: Identifiable {
        let name, source, group, status: String
        let site: String?
        var id: String { name }

        init(_ name:String, _ source:String, _ group:String, _ site:String? = nil, status:String = "未接入") {
            self.name = name
            self.source = source
            self.group = group
            self.site = site
            self.status = status
        }

    }

    @State private var serviceGroup = "全部"
    private static let directory: [Service] = [
        Service("Gemini CLI", "Google", "编程", "geminicli.com", status: "规划中"),
        Service("Windsurf", "Windsurf", "编程", "windsurf.com", status: "规划中"),
    ]

    private var servicesPage: some View {
        let agy = quotaMgr.antigravityProfile, cdx = quotaMgr.codexProfile, claude = quotaMgr.claudeProfile
        let cursor = quotaMgr.cursorProfile, copilot = quotaMgr.copilotProfile
        let local = [
            Service("Antigravity", agy.plan, "编程", "antigravity.google", status: agy.ready ? "已连接" : "自动扫描"),
            Service("Codex", cdx.plan, "编程", "openai.com/codex", status: cdx.ready ? "已连接" : "自动扫描"),
            Service("Claude Code", claude.ready ? claude.plan : "Anthropic", "编程", "claude.ai/code", status: claudeState),
            Service("Grok Build", cursor.ready ? cursor.plan : "xAI / SpaceX", "编程", "cursor.com", status: cursorState),
            Service("GitHub Copilot", copilot.ready ? copilot.plan : "GitHub", "编程", "github.com/settings/copilot", status: copilotState)
        ].sorted { $0.status == "已连接" && $1.status != "已连接" }
        let services = local + Self.directory
        let rows = services
        return VStack(alignment: .leading, spacing: 16) {
            HStack {
                pageHeader(title: "服务管理", subtitle: "\(services.count) 个支持滚动配额的编程服务  /  \(quotaMgr.connectedSources.count) 个已连接")
                Spacer()
                Button(action: { quotaMgr.refreshAllLiveQuotas() }) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10.5))
                        Text("重新检测").font(.pingFangSC(11.5, weight: .medium))
                    }
                    .foregroundColor(ThemeColors.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.springPress(scale: 0.96))
                .disableFocusRing()
            }
            VStack(spacing:0) {
                HStack(spacing:8) {
                    Text("服务").frame(width:240,alignment:.leading)
                    Text("提供方 / 套餐").frame(width:220,alignment:.leading)
                    Text("连接状态")
                    Spacer()
                    Text("操作")
                }
                .font(.pingFangSC(11)).foregroundColor(ThemeColors.textMuted)
                .padding(.bottom,10).padding(.trailing,14)
                ScrollView(.vertical,showsIndicators:true) {
                    LazyVStack(spacing:0) {
                        ForEach(rows) { service in
                            serviceRow(service)
                            if service.id != rows.last?.id { Color.white.opacity(0.045).frame(height:0.5) }
                        }
                    }.padding(.trailing,14)
                }.id(serviceGroup)
            }.padding(22).desktopCard()
        }
    }

    private func serviceRow(_ service:Service) -> some View {
        HStack(spacing:8) {
            HStack(spacing:10) {
                BrandIcon(name:service.name,size:19)
                Text(service.name).font(.sfMono(12.5,weight:.semibold)).foregroundColor(.white)
            }.frame(width:240,alignment:.leading)
            Text(service.source).font(.sfMono(12)).foregroundColor(ThemeColors.textSecondary)
                .lineLimit(1).frame(width:220,alignment:.leading).help(service.source)
            Text(service.status).font(.pingFangSC(11.5,weight:.medium))
                .foregroundColor(service.status == "已连接" ? ThemeColors.accentCyan : ThemeColors.textMuted)
                .help(service.site == nil ? service.status : "Pulse 暂未读取此服务的额度")
            Spacer()
            Button {
                if let site = service.site {
                    if let url = URL(string:"https://" + site) { NSWorkspace.shared.open(url) }
                } else { monitor.selectedDetailModule = .aiQuota }
            } label: {
                Text(service.site == nil ? "查看额度 ↗" : "官网 ↗")
                    .font(.pingFangSC(11.5,weight:.medium))
                    .foregroundColor(service.site == nil ? ThemeColors.accentPurple : ThemeColors.textSecondary)
            }.buttonStyle(.plain).disableFocusRing().help(service.site ?? "查看额度")
        }.frame(height:41)
    }

    // MARK: - PAGE 6: 偏好设置 (Full-Width Pro Settings Dashboard)
    private var settingsPage: some View {
        DesktopSettingsPageView(monitor: monitor, quotaMgr: quotaMgr, updateMgr: updateMgr)
    }
    
    // MARK: - Helpers
    private func pageHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.pingFangSC(22, weight: .semibold))
                .foregroundColor(.white)
            Text(subtitle)
                .font(.sfMono(11.5, weight: .regular))
                .foregroundColor(ThemeColors.textMuted)
        }
    }
    
    private func quotaBarGradient(_ pct: Double) -> LinearGradient {
        if pct <= 20 { return ThemeColors.quotaGradientCritical }
        if pct < 50 { return ThemeColors.quotaGradientWarning }
        return ThemeColors.quotaGradientHealthy
    }
    
    private func shortCPUName(_ full: String) -> String {
        if full.contains("i9") { return "Intel Core i9" }
        if full.contains("i7") { return "Intel Core i7" }
        if full.contains("i5") { return "Intel Core i5" }
        return full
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

private extension View {
    func desktopCard() -> some View {
        self.background(Color(hex:0x15161C),in:RoundedRectangle(cornerRadius:16,style:.continuous))
    }
}

// MARK: - Shared Menu Bar Customization Settings View
struct MenuBarSettingsContentView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var updateMgr: UpdateManager
    @State private var launchAtLogin: Bool = LaunchAtLoginManager.shared.isEnabled
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("导航栏显示模块")
                    .font(.pingFangSC(12, weight: .semibold))
                    .foregroundColor(ThemeColors.textPrimary)
                Spacer()
                Button(action: { monitor.resetDefaultMenuModules() }) {
                    Text("恢复默认")
                        .font(.pingFangSC(10.5, weight: .medium))
                        .foregroundColor(ThemeColors.accentCyan)
                }
                .buttonStyle(.plain)
                .disableFocusRing()
            }
            
            VStack(spacing: 6) {
                ForEach(MenuBarModule.allCases) { mod in
                    let isOn = monitor.isMenuModuleEnabled(mod)
                    HStack(spacing: 10) {
                        Image(systemName: mod.icon)
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundColor(isOn ? ThemeColors.accentCyan : ThemeColors.textMuted)
                            .frame(width: 18)
                        Text(mod.title)
                            .font(.pingFangSC(11.5, weight: .medium))
                            .foregroundColor(ThemeColors.textPrimary)
                        Spacer()
                        Toggle("", isOn: Binding(
                            get: { monitor.isMenuModuleEnabled(mod) },
                            set: { _ in monitor.toggleMenuModule(mod) }
                        ))
                        .toggleStyle(.switch)
                        .tint(ThemeColors.accentPurple)
                        .labelsHidden()
                        .controlSize(.mini)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            
            HStack(spacing: 10) {
                Image(systemName: "power")
                    .font(.system(size: 11))
                    .foregroundColor(ThemeColors.accentGreen)
                    .frame(width: 18)
                Text("开机自动启动 Pulse")
                    .font(.pingFangSC(11.5, weight: .medium))
                    .foregroundColor(ThemeColors.textPrimary)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newVal in
                        launchAtLogin = newVal
                        LaunchAtLoginManager.shared.setLaunchAtLogin(newVal)
                    }
                ))
                .toggleStyle(.switch)
                .tint(ThemeColors.accentPurple)
                .labelsHidden()
                .controlSize(.mini)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

// MARK: - Desktop Full-Width Settings Page (Live Menu Bar Preview + 2-Column Layout)
struct DesktopSettingsPageView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var quotaMgr: QuotaManager
    @ObservedObject var updateMgr: UpdateManager
    @State private var launchAtLogin: Bool = LaunchAtLoginManager.shared.isEnabled
    @State private var refreshedNotice: Bool = false
    
    private var archLabel: String {
        #if arch(arm64)
        return "Apple Silicon · arm64"
        #else
        return "Intel · x86_64"
        #endif
    }
    
    private func moduleSubtitle(_ mod: MenuBarModule) -> String {
        switch mod {
        case .net: return "实时上传 / 下载速率双行指示"
        case .cpu: return "处理器综合占用百分比"
        case .gpu: return "显卡实时核心负载占比"
        case .mem: return "物理内存已用空间占比"
        case .ssd: return "内置系统盘已用容量占比"
        }
    }
    
    private func moduleAccent(_ mod: MenuBarModule) -> Color {
        switch mod {
        case .net: return ThemeColors.accentCyan
        case .cpu: return ThemeColors.accentCyan
        case .gpu: return ThemeColors.accentPurple
        case .mem: return ThemeColors.accentPurple
        case .ssd: return ThemeColors.accentCyan
        }
    }
    
    private func formatCompactRate(_ kb: Double) -> String {
        if kb >= 1024.0 {
            return String(format: "%.1f M", kb / 1024.0)
        }
        return String(format: "%.0f K", kb)
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            // ── Header Row
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("偏好设置")
                        .font(.pingFangSC(22, weight: .semibold))
                        .foregroundColor(.white)
                    Text("自定义顶部菜单栏模块、常规行为与应用维护")
                        .font(.pingFangSC(12, weight: .regular))
                        .foregroundColor(ThemeColors.textMuted)
                }
                Spacer()
                Button(action: {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        monitor.resetDefaultMenuModules()
                    }
                }) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 11, weight: .medium))
                        Text("恢复默认")
                            .font(.pingFangSC(12, weight: .medium))
                    }
                    .foregroundColor(ThemeColors.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.springPress(scale: 0.96))
                .disableFocusRing()
            }
            
            HStack(spacing: 12) {
                Text("桌面窗口缩放").font(.pingFangSC(13, weight: .semibold))
                Text("⌘ − / +    ⌘ 0 自动").font(.pingFangSC(11)).foregroundColor(ThemeColors.textMuted)
                Spacer()
                Text("当前 \(monitor.desktopZoom)%").font(.pingFangSC(11)).foregroundColor(ThemeColors.textSecondary)
                Picker("桌面窗口缩放", selection: Binding(get: { monitor.desktopZoomChoice },
                    set: { monitor.setDesktopZoom?($0) })) {
                    Text("自动").tag(0)
                    ForEach(DesktopLayout.levels, id: \.self) { level in
                        Text("\(level)%").tag(level)
                    }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 330).disableFocusRing()
            }
            .padding(.horizontal, 18).padding(.vertical, 12).desktopCard()

            // ── Live Menu Bar Preview Banner (Full Width)
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("顶部菜单栏实时预览")
                        .font(.pingFangSC(13, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Text("已启用 \(monitor.visibleMenuModules.count) / \(MenuBarModule.allCases.count)")
                        .font(.sfMono(11, weight: .medium))
                        .foregroundColor(ThemeColors.accentCyan)
                }
                
                // Simulated macOS Menu Bar Strip
                HStack(spacing: 14) {
                    HStack(spacing: 6) {
                        Circle().fill(Color.white.opacity(0.18)).frame(width: 7, height: 7)
                        Text("macOS Menu Bar")
                            .font(.sfMono(10.5, weight: .medium))
                            .foregroundColor(ThemeColors.textMuted)
                    }
                    
                    Spacer()
                    
                    HStack(spacing: 14) {
                        if monitor.isMenuModuleEnabled(.net) {
                            VStack(alignment: .trailing, spacing: 1) {
                                HStack(spacing: 2) {
                                    Text(formatCompactRate(monitor.snapshot.uploadSpeed))
                                        .font(.sfMono(9.5, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text("▲")
                                        .font(.system(size: 6.5))
                                        .foregroundColor(ThemeColors.accentPurple)
                                }
                                HStack(spacing: 2) {
                                    Text(formatCompactRate(monitor.snapshot.downloadSpeed))
                                        .font(.sfMono(9.5, weight: .semibold))
                                        .foregroundColor(.white)
                                    Text("▼")
                                        .font(.system(size: 6.5))
                                        .foregroundColor(ThemeColors.accentCyan)
                                }
                            }
                            .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        }
                        if monitor.isMenuModuleEnabled(.cpu) {
                            previewMetricItem(label: "CPU", value: String(format: "%.0f%%", monitor.snapshot.cpuUsage))
                        }
                        if monitor.isMenuModuleEnabled(.gpu) {
                            previewMetricItem(label: "GPU", value: String(format: "%.0f%%", monitor.snapshot.gpuUsage))
                        }
                        if monitor.isMenuModuleEnabled(.mem) {
                            previewMetricItem(label: "MEM", value: String(format: "%.0f%%", monitor.snapshot.memUsage))
                        }
                        if monitor.isMenuModuleEnabled(.ssd) {
                            previewMetricItem(label: "SSD", value: String(format: "%.0f%%", monitor.snapshot.diskUsage))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .animation(.easeInOut(duration: 0.16), value: monitor.visibleMenuModules)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .padding(20)
            .desktopCard()
            
            // ── 2-Column Balanced Grid
            HStack(alignment: .top, spacing: 16) {
                // LEFT COLUMN: Menu Bar Modules
                VStack(alignment: .leading, spacing: 0) {
                    Text("导航栏显示模块")
                        .font(.pingFangSC(13.5, weight: .semibold))
                        .foregroundColor(.white)
                        .padding(.bottom, 12)
                    
                    ForEach(Array(MenuBarModule.allCases.enumerated()), id: \.element.id) { idx, mod in
                        let isOn = monitor.isMenuModuleEnabled(mod)
                        let accent = moduleAccent(mod)
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(isOn ? accent.opacity(0.14) : Color.white.opacity(0.05))
                                    .frame(width: 30, height: 30)
                                Image(systemName: mod.icon)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(isOn ? accent : ThemeColors.textMuted)
                            }
                            
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mod.title)
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(isOn ? .white : ThemeColors.textSecondary)
                                Text(moduleSubtitle(mod))
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            
                            Spacer()
                            
                            Toggle("", isOn: Binding(
                                get: { monitor.isMenuModuleEnabled(mod) },
                                set: { _ in
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        monitor.toggleMenuModule(mod)
                                    }
                                }
                            ))
                            .toggleStyle(.switch)
                            .tint(ThemeColors.accentPurple)
                            .labelsHidden()
                            .controlSize(.small)
                        }
                        .padding(.vertical, 11)
                        
                        if idx < MenuBarModule.allCases.count - 1 {
                            Rectangle()
                                .fill(Color.white.opacity(0.05))
                                .frame(height: 0.5)
                        }
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .desktopCard()
                
                // RIGHT COLUMN: General Behavior + About Pulse
                VStack(spacing: 16) {
                    // Card 1: General & Behavior
                    VStack(alignment: .leading, spacing: 0) {
                        Text("通用与行为")
                            .font(.pingFangSC(13.5, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.bottom, 12)
                        
                        // Row 1: Launch at Login
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ThemeColors.accentGreen.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "power")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(ThemeColors.accentGreen)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("开机自动启动")
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(.white)
                                Text("登录 macOS 时自动在菜单栏运行")
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { launchAtLogin },
                                set: { newVal in
                                    launchAtLogin = newVal
                                    LaunchAtLoginManager.shared.setLaunchAtLogin(newVal)
                                }
                            ))
                            .toggleStyle(.switch)
                            .tint(ThemeColors.accentPurple)
                            .labelsHidden()
                            .controlSize(.small)
                        }
                        .padding(.vertical, 11)
                        
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        
                        // Row 2: Auto-Scan Mode for Quota-Limited AI Tools
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ThemeColors.accentCyan.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(ThemeColors.accentCyan)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("自动扫描本机 AI 额度")
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(.white)
                                Text("自动发现 Antigravity、Codex、Claude Code、Grok Build 与 Copilot")
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            Spacer()
                            Toggle("", isOn: $quotaMgr.autoScanEnabled)
                                .toggleStyle(.switch)
                                .tint(ThemeColors.accentPurple)
                                .labelsHidden()
                                .controlSize(.small)
                        }
                        .padding(.vertical, 11)
                        
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        
                        // Row 3: AI Menu Bar Capsule Auto-Visibility
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ThemeColors.accentPurple.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "sparkles")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(ThemeColors.accentPurple)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("顶部显示 AI 额度胶囊")
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(.white)
                                Text("未登录任何智能体时自动隐藏，不占用菜单栏")
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            Spacer()
                            Toggle("", isOn: $quotaMgr.showAIMenuCapsulePreference)
                                .toggleStyle(.switch)
                                .tint(ThemeColors.accentPurple)
                                .labelsHidden()
                                .controlSize(.small)
                        }
                        .padding(.vertical, 11)
                        
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        
                        // Row 3: Pin Popover
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ThemeColors.accentPurple.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundColor(ThemeColors.accentPurple)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("菜单栏弹窗置顶")
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(.white)
                                Text("点击外部区域时保持弹窗常驻显示")
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            Spacer()
                            Toggle("", isOn: $monitor.isPinned)
                                .toggleStyle(.switch)
                                .tint(ThemeColors.accentPurple)
                                .labelsHidden()
                                .controlSize(.small)
                        }
                        .padding(.vertical, 11)
                        
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        
                        // Row 4: Manual Sync
                        HStack(spacing: 12) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(ThemeColors.accentCyan.opacity(0.14))
                                    .frame(width: 30, height: 30)
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundColor(ThemeColors.accentCyan)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("刷新监控与配额")
                                    .font(.pingFangSC(13, weight: .medium))
                                    .foregroundColor(.white)
                                Text(refreshedNotice ? "已同步最新系统指标与 AI 额度" : "立即拉取硬件数据与 AI 账户额度")
                                    .font(.pingFangSC(11, weight: .regular))
                                    .foregroundColor(refreshedNotice ? ThemeColors.accentCyan : ThemeColors.textMuted)
                            }
                            Spacer()
                            Button(action: {
                                monitor.refreshSnapshot()
                                quotaMgr.refreshAllLiveQuotas()
                                withAnimation(.easeInOut(duration: 0.16)) { refreshedNotice = true }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                                    withAnimation(.easeInOut(duration: 0.2)) { refreshedNotice = false }
                                }
                            }) {
                                Text("立即刷新")
                                    .font(.pingFangSC(11.5, weight: .medium))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                            .buttonStyle(.springPress(scale: 0.96))
                            .disableFocusRing()
                        }
                        .padding(.vertical, 11)
                    }
                    .padding(20)
                    .desktopCard()
                    
                    // Card 2: About & Maintenance
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            PulseBrandBadge()
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 8) {
                                    Text("Pulse")
                                        .font(.sfSans(15, weight: .bold))
                                        .foregroundColor(.white)
                                    Text("v\(UpdateManager.currentVersion)")
                                        .font(.sfMono(11, weight: .semibold))
                                        .foregroundColor(ThemeColors.accentCyan)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(ThemeColors.accentCyan.opacity(0.14), in: Capsule())
                                }
                                Text(archLabel)
                                    .font(.sfMono(11, weight: .regular))
                                    .foregroundColor(ThemeColors.textMuted)
                            }
                            Spacer()
                        }
                        
                        Rectangle().fill(Color.white.opacity(0.05)).frame(height: 0.5)
                        
                        HStack(spacing: 10) {
                            Button(action: {
                                if updateMgr.hasUpdate {
                                    updateMgr.promptAndUpdate()
                                } else {
                                    updateMgr.checkForUpdates(manual: true)
                                }
                            }) {
                                HStack(spacing: 6) {
                                    if updateMgr.isChecking {
                                        ProgressView()
                                            .scaleEffect(0.55)
                                            .frame(width: 12, height: 12)
                                    } else {
                                        Image(systemName: updateMgr.hasUpdate ? "arrow.down.circle.fill" : "sparkles")
                                            .font(.system(size: 11.5))
                                    }
                                    Text(updateMgr.hasUpdate ? "更新至 v\(updateMgr.latestVersion)" : (updateMgr.isChecking ? "检查中..." : "检查更新"))
                                        .font(.pingFangSC(12, weight: .medium))
                                }
                                .foregroundColor(updateMgr.hasUpdate ? .white : ThemeColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(
                                    (updateMgr.hasUpdate ? ThemeColors.accentPurple : Color.white.opacity(0.08)),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                            }
                            .buttonStyle(.springPress(scale: 0.97))
                            .disableFocusRing()
                            
                            Button(action: {
                                NSApplication.shared.terminate(nil)
                            }) {
                                HStack(spacing: 6) {
                                    Image(systemName: "power")
                                        .font(.system(size: 11))
                                    Text("退出 Pulse")
                                        .font(.pingFangSC(12, weight: .medium))
                                }
                                .foregroundColor(ThemeColors.accentRed)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(ThemeColors.accentRed.opacity(0.12), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.springPress(scale: 0.97))
                            .disableFocusRing()
                        }
                    }
                    .padding(20)
                    .desktopCard()
                }
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }
    
    private func previewMetricItem(label: String, value: String) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.sfMono(8.5, weight: .semibold))
                .foregroundColor(ThemeColors.textMuted)
            Text(value)
                .font(.sfMono(10, weight: .bold))
                .foregroundColor(.white)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.92)))
    }
}
