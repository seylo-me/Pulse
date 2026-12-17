import AppKit
import SwiftUI

// MARK: - Custom Floating Frosted Glass Panel
class PulsePanel: NSPanel {
    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        self.isFloatingPanel = true
        self.level = .floating
        self.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        self.isOpaque = false
        self.backgroundColor = .clear
        self.hasShadow = true
        self.isMovableByWindowBackground = false
        self.appearance = NSAppearance(named: .darkAqua)
        self.sharingType = .readOnly
        self.initialFirstResponder = nil
        self.animationBehavior = .none
    }
    
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    
    // Prevent AppKit from auto-assigning key responder focus ring to any button
    override func becomeKey() {
        super.becomeKey()
        self.makeFirstResponder(nil)
    }
}

// MARK: - Flipped Container to Lock Panel Coordinates to Top-Left
class FlippedContainerView: NSView {
    override var isFlipped: Bool { true }
}

// MARK: - Responsive Screen Profile for Multi-Display Adaptation (方案 A 自适应屏幕)
struct ScreenAdaptiveProfile {
    let panelWidth: CGFloat
    let systemPanelHeight: CGFloat
    let isCompact: Bool
    
    static var isLaptopDevice: Bool {
        let snapshot = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let list = IOPSCopyPowerSourcesList(snapshot).takeRetainedValue() as NSArray
        return list.count > 0 // MacBook 笔记本有电池 (list > 0)；iMac/Mac mini/Mac Pro 等台式机无电池 (list == 0)
    }
    
    static func current(for screen: NSScreen?) -> ScreenAdaptiveProfile {
        let scr = screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let s = scr else {
            return ScreenAdaptiveProfile.standard
        }
        
        let visibleH = s.visibleFrame.height
        let isLaptop = isLaptopDevice
        
        // 笔记本紧凑模式仅在满足以下条件时生效：
        // 1. 真实运行于 MacBook 笔记本硬件 (拥有内置电池检测源)
        // 2. 且当前屏幕可视高度 <= 1000 pt (13/14/16寸笔记本内置小屏)
        // 台式机 (iMac 27", Mac mini, Mac Studio, Mac Pro) 或外接 4K/5K 大显示器一律使用宽幅标准尺寸！
        if isLaptop && visibleH <= 1000 {
            return ScreenAdaptiveProfile.compact
        } else {
            return ScreenAdaptiveProfile.standard
        }
    }
    
    // 💻 笔记本专属紧凑模式 (Compact Profile) - 用于 MacBook 小屏
    // 宽度 330 pt，高度 500 pt（严丝合缝紧凑贴合，无底部多余空隙）
    static let compact = ScreenAdaptiveProfile(
        panelWidth: 380,
        systemPanelHeight: 560,
        isCompact: true
    )
    
    // 🖥️ 台式机与大屏专属标准模式 (Dashboard V2 规范: 400pt 宽度)
    static let standard = ScreenAdaptiveProfile(
        panelWidth: 400,
        systemPanelHeight: 590,
        isCompact: false
    )
}

// MARK: - Status Bar Controller (Shared item with two independent click targets)
enum DesktopLayout {
    static let size = CGSize(width: 1056, height: 746)
    static let levels = [85, 90, 95, 100, 105]
    static let key = "PulseDesktopZoom"

    static func automatic(inches: CGFloat, logicalWidth: CGFloat) -> Int {
        // Separate the 13.6-inch Air and 14.2-inch Pro even at the same scaled resolution.
        if inches.isFinite && (8...100).contains(inches) {
            switch inches {
            case ..<13.9: return 85
            case ..<14.9: return 90
            case ..<15.9: return 95
            case ..<31.5: return 100
            default: return 105
            }
        }
        switch logicalWidth {
        case ..<1450: return 85
        case ..<1600: return 90
        case ..<1700: return 95
        case ..<3000: return 100
        default: return 105
        }
    }

    static func automatic(for screen: NSScreen) -> Int {
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber
        let mm = id.map { CGDisplayScreenSize($0.uint32Value) } ?? .zero
        let inches = mm.width > 0 && mm.height > 0 ? hypot(mm.width, mm.height) / 25.4 : 0
        return automatic(inches: inches, logicalWidth: max(screen.frame.width, screen.frame.height))
    }
}

class StatusBarController: NSObject, NSWindowDelegate {
    
    private lazy var menuItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var systemStatusItem: NSStatusItem? { systemItemView == nil ? nil : menuItem }
    private var systemItemView: SystemStatusBarView?
    
    private var aiStatusItem: NSStatusItem? { aiItemView == nil ? nil : menuItem }
    private var aiItemView: AIStatusBarView?
    
    // Independent Floating Panels & Detail Window
    private var systemPanel: PulsePanel!
    private var aiPanel: PulsePanel!
    private var detailWindow: NSWindow?
    private var aiHosting: NSHostingView<AIPopupView>?
    private var targetAIPanelHeight: CGFloat = 0.0
    private var aiPanelTopEdge: CGFloat = 0.0
    
    private let monitor = SystemMonitor()
    private let quotaMgr = QuotaManager()
    private var updateTimer: Timer?
    private var eventMonitor: Any?
    private var keyMonitor: Any?
    
    override init() {
        super.init()
        setupStatusItems()
        setupPanels()
        startTimer()
        setupKeyboardShortcuts()
        NotificationCenter.default.addObserver(self, selector: #selector(refreshDesktopZoom),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        setupCallbacks()
        syncStatusItemFlags()
        checkInitialArguments()
    }
    
    deinit {
        stop()
    }
    
    func stop() {
        NotificationCenter.default.removeObserver(self, name: NSApplication.didChangeScreenParametersNotification, object: nil)
        if let monitor = eventMonitor {
            NSEvent.removeMonitor(monitor)
            eventMonitor = nil
        }
        if let kMonitor = keyMonitor {
            NSEvent.removeMonitor(kMonitor)
            keyMonitor = nil
        }
        updateTimer?.invalidate()
        updateTimer = nil
    }
    
    private func syncStatusItemFlags() {
        let sysActive = (systemStatusItem != nil)
        let aiActive = (aiStatusItem != nil)
        monitor.isSystemStatusItemActive = sysActive
        monitor.isAIStatusItemActive = aiActive
        quotaMgr.isSystemStatusItemActive = sysActive
        quotaMgr.isAIStatusItemActive = aiActive
    }
    
    // UserDefaults Keys for Persistent Status Bar Visibility Across Restarts
    private let userDefaultsKeyShowSystem = "sysbar_show_system_item"
    private let userDefaultsKeyShowAI = "sysbar_show_ai_item"
    
    private func setupStatusItems() {
        let showSys = UserDefaults.standard.object(forKey: userDefaultsKeyShowSystem) as? Bool ?? true
        let showAI = UserDefaults.standard.object(forKey: userDefaultsKeyShowAI) as? Bool ?? true
        
        // Failsafe: If both were previously closed, default to showing both so the app is accessible
        if !showSys && !showAI {
            setupSystemStatusItem()
            setupAIStatusItem()
            UserDefaults.standard.set(true, forKey: userDefaultsKeyShowSystem)
            UserDefaults.standard.set(true, forKey: userDefaultsKeyShowAI)
        } else {
            if showSys {
                setupSystemStatusItem()
            }
            if showAI && (quotaMgr.hasAnyConnectedAI || !showSys) {
                setupAIStatusItem()
            }
        }
    }
    
    /// Smart Menu Bar AI Capsule Visibility:
    /// Automatically hides the AI capsule when 0 AI agents are connected (if system hardware bar is visible),
    /// and automatically shows it once any AI agent connects (unless user disabled it in Preferences).
    private func reconcileAIStatusItemVisibility() {
        let userWantsAI = UserDefaults.standard.object(forKey: userDefaultsKeyShowAI) as? Bool ?? true
        let shouldShowAI = userWantsAI && (quotaMgr.hasAnyConnectedAI || systemStatusItem == nil)
        if shouldShowAI {
            if aiStatusItem == nil {
                setupAIStatusItem()
            } else {
                updateAISize()
            }
        } else {
            if aiStatusItem != nil && systemStatusItem != nil {
                aiItemView?.removeFromSuperview()
                aiItemView = nil
                layoutMenuItem()
                syncStatusItemFlags()
            }
        }
    }
    
    private func setupSystemStatusItem() {
        guard systemStatusItem == nil else { return }
        if let button = menuItem.button {
            let view = SystemStatusBarView(frame: NSRect(x: 0, y: 0, width: 152.0, height: 22))
            systemItemView = view
            view.onSectionClicked = { [weak self] tab in
                self?.handleSystemClick(tab: tab)
            }
            view.onRightClicked = { [weak self, weak view] in
                guard let self = self, let v = view else { return }
                self.showContextMenu(for: v)
            }
            button.addSubview(view)
            updateSystemSize()
        }
        syncStatusItemFlags()
    }
    
    private func setupAIStatusItem() {
        guard aiStatusItem == nil else { return }
        if let button = menuItem.button {
            let view = AIStatusBarView(frame: NSRect(x: 0, y: 0, width: 170, height: 22))
            aiItemView = view
            view.onClick = { [weak self] in
                self?.handleAIClick()
            }
            view.onRightClicked = { [weak self, weak view] in
                guard let self = self, let v = view else { return }
                self.showContextMenu(for: v)
            }
            button.addSubview(view)
            updateAISize()
        }
        syncStatusItemFlags()
    }
    
    private func updateSystemSize() {
        guard let view = systemItemView else { return }
        view.update(snapshot: monitor.snapshot, visibleModules: monitor.visibleMenuModules)
        layoutMenuItem()
    }
    
    private func updateAISize() {
        guard let view = aiItemView else { return }
        let exhausted: Bool = {
            switch quotaMgr.activeStatusAI {
            case .codex: return quotaMgr.isCodexExhausted
            case .claude: return quotaMgr.isClaudeExhausted
            case .cursor: return quotaMgr.isCursorExhausted
            case .copilot: return quotaMgr.isCopilotExhausted
            default: return false
            }
        }()
        view.update(
            activeSource: quotaMgr.activeStatusAI,
            text: quotaMgr.activeCapsuleText,
            isExhausted: exhausted
        )
        layoutMenuItem()
    }
    
    private func layoutMenuItem() {
        let hardware = systemItemView?.totalWidth ?? 0
        let quota = aiItemView?.currentCapsuleWidth ?? 0
        let gap: CGFloat = hardware > 0 && quota > 0 ? 4 : 0
        let width = hardware + gap + quota
        if menuItem.length != width { menuItem.length = width }
        systemItemView?.frame = NSRect(x: 0, y: 0, width: hardware, height: 22)
        aiItemView?.frame = NSRect(x: hardware + gap, y: 0, width: quota, height: 22)
    }

    private func setupCallbacks() {
        quotaMgr.onActiveAIChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.reconcileAIStatusItemVisibility()
                self?.updateAISize()
            }
        }
        
        quotaMgr.onConnectionStateChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.reconcileAIStatusItemVisibility()
            }
        }
        
        quotaMgr.onToggleAIMenuCapsule = { [weak self] _ in
            DispatchQueue.main.async {
                self?.reconcileAIStatusItemVisibility()
            }
        }
        
        monitor.onPinChanged = { [weak self] isPinned in
            DispatchQueue.main.async {
                self?.systemPanel?.level = isPinned ? .statusBar : .floating
            }
        }
        
        quotaMgr.onPinChanged = { [weak self] isPinned in
            DispatchQueue.main.async {
                self?.aiPanel?.level = isPinned ? .statusBar : .floating
            }
        }
        
        quotaMgr.onAITabChanged = { [weak self] in
            self?.updateAIPanelHeight(animated: true)
        }
        
        monitor.onMenuModulesChanged = { [weak self] in
            DispatchQueue.main.async {
                self?.updateSystemSize()
            }
        }
        
        monitor.onOpenDetailWindow = { [weak self] mod in
            DispatchQueue.main.async {
                self?.openDetailWindow(module: mod)
            }
        }
    }
    
    func openDetailWindow(module: DetailModule) {
        closeSystemPanel()
        closeAIPanel()
        monitor.selectedDetailModule = module
        
        if let existing = detailWindow {
            monitor.isDetailWindowVisible = true
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: DesktopLayout.size.width, height: DesktopLayout.size.height),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Pulse"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isOpaque = false
        win.backgroundColor = .clear
        win.isMovableByWindowBackground = true
        win.appearance = NSAppearance(named: .darkAqua)
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.collectionBehavior.insert(.fullScreenNone)
        win.standardWindowButton(.zoomButton)?.isEnabled = false
        
        let rootView = PulseDetailWindowView(monitor: monitor, quotaMgr: quotaMgr, updateMgr: UpdateManager.shared)
        let host = NSHostingView(rootView: GeometryReader { area in
            // The title bar keeps its native height at every scale.
            let width = DesktopLayout.size.width
            let scale = max(1, area.size.width) / width
            rootView.frame(width: width, height: area.size.height / scale)
                .scaleEffect(scale, anchor: .topLeading)
        })
        host.sizingOptions = []
        win.contentView = host
        monitor.setDesktopZoom = { [weak self] in self?.applyZoom($0, remember: true) }
        self.detailWindow = win
        applyZoom(UserDefaults.standard.integer(forKey: DesktopLayout.key))
        win.center()
        monitor.isDetailWindowVisible = true
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
    
    private func applyZoom(_ requested: Int, remember: Bool = false) {
        guard let win = detailWindow, let screen = win.screen ?? NSScreen.main else { return }
        let visible = screen.visibleFrame
        let base = DesktopLayout.size
        let choice = DesktopLayout.levels.contains(requested) ? requested : 0
        let preferred = choice == 0 ? DesktopLayout.automatic(for: screen) : choice
        let limit = Int(floor(100 * min(visible.width / base.width, visible.height / base.height)))
        let zoom = DesktopLayout.levels.last(where: { $0 <= min(preferred, limit) }) ?? max(1, limit)
        if remember { UserDefaults.standard.set(choice, forKey: DesktopLayout.key) }
        if monitor.desktopZoomChoice != choice { monitor.desktopZoomChoice = choice }
        if monitor.desktopZoom != zoom { monitor.desktopZoom = zoom }
        let factor = CGFloat(zoom) / 100
        let w = ceil(base.width * factor), h = ceil(base.height * factor)
        let x = max(visible.minX, min(visible.maxX - w, round(win.frame.midX - w/2)))
        let y = max(visible.minY, min(visible.maxY - h, round(win.frame.midY - h/2)))
        win.setFrame(NSRect(x: x, y: y, width: w, height: h), display: true)
    }

    @objc private func refreshDesktopZoom() {
        applyZoom(UserDefaults.standard.integer(forKey: DesktopLayout.key))
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard let win = notification.object as? NSWindow, win == detailWindow else { return }
        applyZoom(UserDefaults.standard.integer(forKey: DesktopLayout.key))
    }

    func windowWillClose(_ notification: Notification) {
        if let win = notification.object as? NSWindow, win == detailWindow {
            monitor.isDetailWindowVisible = false
        }
    }
    
    private func setupPanels() {
        let initialProfile = ScreenAdaptiveProfile.current(for: NSScreen.main)
        
        // 1. System Panel (Traffic & Hardware only - 100% Fit in One Screen)
        let sysRect = NSRect(x: 0, y: 0, width: initialProfile.panelWidth, height: initialProfile.systemPanelHeight)
        systemPanel = PulsePanel(contentRect: sysRect)
        let sysRoot = SystemPopupView(
            onHeight: { [weak self] in self?.fitPanel($0) },
            monitor: monitor,
            quotaMgr: quotaMgr,
            onOpenAI: { [weak self] in self?.openAIPanelFromSystem() },
            onClose: { [weak self] in self?.closeSystemPanel() },
            onExit: { [weak self] in self?.exitSystem() }
        )
        let sysContainer = FlippedContainerView(frame: sysRect)
        sysContainer.wantsLayer = true
        sysContainer.layer?.cornerRadius = 20
        sysContainer.layer?.masksToBounds = true
        sysContainer.autoresizingMask = [.width, .height]
        
        let sysHosting = NSHostingView(rootView: sysRoot)
        sysHosting.frame = sysRect
        sysHosting.focusRingType = .none
        sysHosting.autoresizingMask = [.width, .height]
        sysHosting.wantsLayer = true
        sysContainer.addSubview(sysHosting)
        systemPanel.contentView = sysContainer
        
        // 2. AI Panel (Independent Quota Center with Selector)
        let aiHeight = currentAIPanelHeight(profile: initialProfile)
        let aiRect = NSRect(x: 0, y: 0, width: initialProfile.panelWidth, height: aiHeight)
        aiPanel = PulsePanel(contentRect: aiRect)
        let aiRoot = AIPopupView(
            quotaMgr: quotaMgr,
            onOpenSystem: { [weak self] in self?.openSystemPanelFromAI() },
            onClose: { [weak self] in self?.closeAIPanel() },
            onExit: { [weak self] in self?.exitAI() }
        )
        let container = FlippedContainerView(frame: aiRect)
        container.wantsLayer = true
        container.layer?.cornerRadius = 16
        container.layer?.masksToBounds = true
        container.autoresizingMask = [.width, .height]
        
        let aiHosting = NSHostingView(rootView: aiRoot)
        self.aiHosting = aiHosting
        aiHosting.frame = aiRect
        aiHosting.focusRingType = .none
        aiHosting.autoresizingMask = [.width, .height]
        aiHosting.wantsLayer = true
        container.addSubview(aiHosting)
        aiPanel.contentView = container
    }
    
    // MARK: - Independent Component Exits & Restorations (Mutual Independence - 互不影响 & 记住用户选择)
    func exitAI() {
        guard systemStatusItem != nil else { return } // 至少保留一个状态栏项目，防止完全无入口退出
        closeAIPanel()
        aiItemView?.removeFromSuperview()
        aiItemView = nil
        layoutMenuItem()
        UserDefaults.standard.set(false, forKey: userDefaultsKeyShowAI)
        syncStatusItemFlags()
    }
    
    func exitSystem() {
        guard aiStatusItem != nil else { return } // 至少保留一个状态栏项目，防止完全无入口退出
        closeSystemPanel()
        systemItemView?.removeFromSuperview()
        systemItemView = nil
        layoutMenuItem()
        UserDefaults.standard.set(false, forKey: userDefaultsKeyShowSystem)
        syncStatusItemFlags()
    }
    
    func restoreAI() {
        guard aiStatusItem == nil else { return }
        UserDefaults.standard.set(true, forKey: userDefaultsKeyShowAI)
        setupAIStatusItem()
        updateAISize()
        syncStatusItemFlags()
    }
    
    func restoreSystem() {
        guard systemStatusItem == nil else { return }
        UserDefaults.standard.set(true, forKey: userDefaultsKeyShowSystem)
        setupSystemStatusItem()
        systemItemView?.update(snapshot: monitor.snapshot)
        syncStatusItemFlags()
    }
    
    func openAIPanelFromSystem() {
        closeSystemPanel()
        if aiStatusItem == nil {
            restoreAI()
        }
        handleAIClick()
    }
    
    func openSystemPanelFromAI() {
        closeAIPanel()
        if systemStatusItem == nil {
            restoreSystem()
        }
        handleSystemClick(tab: .traffic)
    }
    
    func closeSystemPanel() {
        systemPanel?.orderOut(nil)
        monitor.isPanelVisible = false
        updateEventMonitorState()
    }
    
    func closeAIPanel() {
        aiPanel?.orderOut(nil)
        quotaMgr.isAIPanelVisible = false
        targetAIPanelHeight = 0.0
        updateEventMonitorState()
    }
    
    // Toggle System Panel
    func handleSystemClick(tab: SystemTab) {
        if systemStatusItem == nil {
            restoreSystem()
        }
        guard let item = systemStatusItem else { return }
        
        if systemPanel.isVisible && monitor.systemTab == tab {
            closeSystemPanel()
        } else {
            closeAIPanel() // Close AI panel if open
            monitor.systemTab = tab
            monitor.isPanelVisible = true
            monitor.refreshSnapshot()
            
            if let button = item.button {
                let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
                let profile = ScreenAdaptiveProfile.current(for: screen)
                positionPanel(systemPanel, near: button, panelWidth: profile.panelWidth, panelHeight: profile.systemPanelHeight)
            }
            systemPanel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            updateEventMonitorState()
        }
    }
    
    private func currentAIPanelHeight(profile: ScreenAdaptiveProfile? = nil) -> CGFloat {
        let source = quotaMgr.selectedAITab
        let aiProfile = quotaMgr.profile(for: source)
        
        // 精确匹配各个 AI Tab 内容视图高度（基于实机渲染尺寸测量）：
        // - 未配置/无分类引导状态（Claude / DeepSeek 等）：329.0 pt
        // - 1 组活跃配额分类（如 Codex 单模型通用配额）：329.0 pt
        // - 每增加 1 组多模型配额分类（如 Antigravity 双模型组）：+107.0 pt，即 436.0 pt
        // - 每个分类下的配额时间窗口（基准 2 个窗口）：超出或少于 2 个窗口每项差值 40.0 pt
        if aiProfile.categories.isEmpty {
            return 329.0
        } else {
            var calculated: CGFloat = 329.0 + CGFloat(max(0, aiProfile.categories.count - 1)) * 107.0
            for cat in aiProfile.categories {
                let winDiff = cat.windows.count - 2
                calculated += CGFloat(winDiff) * 40.0
            }
            return calculated
        }
    }

    func updateAIPanelHeight(animated: Bool = true) {
        guard aiPanel.isVisible else { return }
        let screen = aiPanel.screen ?? NSScreen.main ?? NSScreen.screens.first
        let profile = ScreenAdaptiveProfile.current(for: screen)
        let height = currentAIPanelHeight(profile: profile)
        let width = profile.panelWidth
        
        // 如果目标高度相同且已经在此高度，直接返回，避免重复打断产生弹跳
        if abs(aiPanel.frame.height - height) < 0.5 { return }
        targetAIPanelHeight = height
        
        // 彻底锁定 X 坐标与顶边 Y 坐标，使用绝对稳定的顶边锚点，只从底部扩展或收回高度，绝不产生整体上下弹跳
        let x = aiPanel.frame.origin.x
        let topEdge = (aiPanelTopEdge > 0) ? aiPanelTopEdge : aiPanel.frame.maxY
        let y = topEdge - height
        let targetRect = NSRect(x: x, y: y, width: width, height: height)
        
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        aiPanel.setFrame(targetRect, display: true)
        CATransaction.commit()
    }

    // Toggle Unified Panel anchored under AI Status Bar Item (Dashboard V2)
    func handleAIClick() {
        if aiStatusItem == nil {
            restoreAI()
        }
        guard let item = aiStatusItem else { return }
        
        if systemPanel.isVisible && monitor.systemTab == .ai {
            closeSystemPanel()
        } else {
            closeAIPanel()
            monitor.showSettingsInPopover = false
            monitor.systemTab = .ai
            monitor.isPanelVisible = true
            quotaMgr.refreshLocalQuota()
            quotaMgr.fetchAntigravityLiveDaemonQuota(force: true)
            quotaMgr.fetchCodexLiveQuota(force: true)
            
            if let button = item.button {
                let screen = button.window?.screen ?? NSScreen.main ?? NSScreen.screens.first
                let profile = ScreenAdaptiveProfile.current(for: screen)
                positionPanel(systemPanel, near: button, panelWidth: profile.panelWidth, panelHeight: profile.systemPanelHeight)
            }
            systemPanel.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            updateEventMonitorState()
        }
    }
    
    private var measuredHeight: CGFloat?
    private func fitPanel(_ measured: CGFloat?) {
        measuredHeight = measured
        guard let panel = systemPanel, panel.isVisible, let screen = panel.screen ?? NSScreen.main else { return }
        let frame = panel.frame
        let desired = measured ?? ScreenAdaptiveProfile.current(for:screen).systemPanelHeight
        let height = min(desired, max(200, frame.maxY - screen.visibleFrame.minY - 10))
        guard abs(frame.height - height) > 0.5 else { return }
        panel.setFrame(NSRect(x:frame.minX,y:frame.maxY-height,width:frame.width,height:height),display:true)
    }

    private func positionPanel(_ p: PulsePanel, near button: NSStatusBarButton, panelWidth: CGFloat, panelHeight: CGFloat) {
        guard let buttonWindow = button.window else { return }
        let buttonFrame = buttonWindow.frame
        let screen = buttonWindow.screen ?? NSScreen.main ?? NSScreen.screens[0]
        
        let section: NSView? = monitor.systemTab == .ai ? aiItemView : systemItemView
        let centerX = section.map { buttonWindow.convertToScreen($0.convert($0.bounds, to: nil)).midX }
        var x = (centerX ?? buttonFrame.midX) - (panelWidth / 2.0)
        let screenVisible = screen.visibleFrame
        x = max(screenVisible.minX + 8, min(x, screenVisible.maxX - panelWidth - 8))
        
        // Guarantee that the top of the panel is always safely 6pt below the menu bar
        let maxAvailableHeight = max(200.0, buttonFrame.minY - screenVisible.minY - 16.0)
        let actualHeight = min(p == systemPanel ? (measuredHeight ?? panelHeight) : panelHeight, maxAvailableHeight)
        let topY = buttonFrame.minY - 6.0
        let y = topY - actualHeight
        
        if p == aiPanel {
            aiPanelTopEdge = topY
            targetAIPanelHeight = actualHeight
        }
        
        p.setFrame(NSRect(x: x, y: y, width: panelWidth, height: actualHeight), display: true)
    }
    
    // MARK: - Right-Click Context Menu (Instant Restoration & Control Center)
    func showContextMenu(for view: NSView) {
        let menu = NSMenu(title: "Pulse")
        menu.appearance = NSAppearance(named: .darkAqua)
        menu.font = NSFont.systemFont(ofSize: 11.5, weight: .regular)
        
        // 0. Header (Brand title & Version)
        let headerItem = NSMenuItem()
        headerItem.isEnabled = false
        headerItem.attributedTitle = NSAttributedString(
            string: "Pulse  v\(UpdateManager.currentVersion)",
            attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .semibold),
                .foregroundColor: NSColor.tertiaryLabelColor
            ]
        )
        menu.addItem(headerItem)
        menu.addItem(NSMenuItem.separator())
        
        // 1. Toggle System Status Bar
        let sysItem = createMenuItem(
            title: "系统监控状态栏",
            icon: "waveform.path.ecg",
            action: #selector(toggleSystemStatusItem),
            state: (systemStatusItem != nil) ? .on : .off
        )
        // 至少保留一个状态栏项目，若仅剩系统监控则不可取消勾选
        if systemStatusItem != nil && aiStatusItem == nil {
            sysItem.isEnabled = false
        }
        menu.addItem(sysItem)
        
        // 2. Toggle AI Status Bar
        let aiItem = createMenuItem(
            title: "AI 额度状态栏",
            icon: "sparkles",
            action: #selector(toggleAIStatusItem),
            state: (aiStatusItem != nil) ? .on : .off
        )
        // 至少保留一个状态栏项目，若仅剩 AI 额度则不可取消勾选
        if aiStatusItem != nil && systemStatusItem == nil {
            aiItem.isEnabled = false
        }
        menu.addItem(aiItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // 3. Detail Window & Settings
        menu.addItem(createMenuItem(
            title: "打开详细监控窗口...",
            icon: "macwindow",
            action: #selector(openDetailWindowFromMenu)
        ))
        menu.addItem(createMenuItem(
            title: "导航栏模块设置...",
            icon: "gearshape",
            action: #selector(openSettingsFromMenu)
        ))
        
        menu.addItem(NSMenuItem.separator())
        
        // 4. Launch At Login (开机自启)
        let loginItem = createMenuItem(
            title: "开机自动启动",
            icon: "arrow.clockwise",
            action: #selector(toggleLaunchAtLogin),
            state: LaunchAtLoginManager.shared.isEnabled ? .on : .off
        )
        menu.addItem(loginItem)
        
        menu.addItem(NSMenuItem.separator())
        
        // 4. Update Check
        if UpdateManager.shared.hasUpdate {
            let updateItem = createMenuItem(
                title: "🚀 立即更新到 v\(UpdateManager.shared.latestVersion)...",
                icon: "arrow.triangle.2.circlepath.circle.fill",
                action: #selector(performUpdate)
            )
            menu.addItem(updateItem)
        } else {
            let updateItem = createMenuItem(
                title: "检查更新...",
                icon: "arrow.triangle.2.circlepath",
                action: #selector(checkUpdatesManual)
            )
            menu.addItem(updateItem)
        }
        
        menu.addItem(NSMenuItem.separator())
        
        // 5. Quit App
        let quit = createMenuItem(
            title: "退出 Pulse",
            icon: "power",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        menu.addItem(quit)
        
        // Position menu safely below the status bar (y = 0 is the bottom edge in unflipped AppKit coords)
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: view)
    }
    
    private func createMenuItem(
        title: String,
        icon: String? = nil,
        action: Selector? = nil,
        keyEquivalent: String = "",
        state: NSControl.StateValue = .off
    ) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: keyEquivalent)
        item.target = self
        item.state = state
        
        // Refined 11.5pt font (clean, compact, anti-bloat)
        let attr = NSAttributedString(
            string: title,
            attributes: [
                .font: NSFont.systemFont(ofSize: 11.5, weight: .regular)
            ]
        )
        item.attributedTitle = attr
        
        // Crisp SF Symbol (scaled to 11pt)
        if let icon = icon {
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
            if let img = NSImage(systemSymbolName: icon, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
                img.isTemplate = true
                item.image = img
            }
        }
        return item
    }
    
    @objc func openDetailWindowFromMenu() {
        openDetailWindow(module: .dashboard)
    }
    
    @objc func openSettingsFromMenu() {
        openDetailWindow(module: .settings)
    }
    
    @objc func toggleLaunchAtLogin() {
        LaunchAtLoginManager.shared.toggle()
    }
    
    @objc func toggleSystemStatusItem() {
        if systemStatusItem != nil {
            guard aiStatusItem != nil else { return } // 保护：不能两个都取消勾选
            exitSystem()
        } else {
            restoreSystem()
        }
    }
    
    @objc func toggleAIStatusItem() {
        if aiStatusItem != nil {
            guard systemStatusItem != nil else { return } // 保护：不能两个都取消勾选
            exitAI()
        } else {
            restoreAI()
        }
    }
    
    @objc func checkUpdatesManual() {
        UpdateManager.shared.checkForUpdates(manual: true)
    }
    
    @objc func performUpdate() {
        UpdateManager.shared.promptAndUpdate()
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(nil)
    }
    
    // MARK: - Dynamic Global Outside-Click Monitor (Active ONLY when a panel is open)
    private func updateEventMonitorState() {
        let shouldMonitor = (systemPanel?.isVisible == true) || (aiPanel?.isVisible == true)
        
        if shouldMonitor {
            if eventMonitor == nil {
                eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
                    guard let self = self else { return }
                    let mouseLoc = NSEvent.mouseLocation
                    
                    if self.systemPanel.isVisible {
                        let pFrame = self.systemPanel.frame
                        let bFrame = self.systemStatusItem?.button?.window?.frame ?? .zero
                        if !pFrame.contains(mouseLoc) && !bFrame.contains(mouseLoc) {
                            if !self.monitor.isPinned {
                                DispatchQueue.main.async { self.closeSystemPanel() }
                            }
                        }
                    }
                    
                    if self.aiPanel.isVisible {
                        let pFrame = self.aiPanel.frame
                        let bFrame = self.aiStatusItem?.button?.window?.frame ?? .zero
                        if !pFrame.contains(mouseLoc) && !bFrame.contains(mouseLoc) {
                            if !self.quotaMgr.isPinned {
                                DispatchQueue.main.async { self.closeAIPanel() }
                            }
                        }
                    }
                }
            }
        } else {
            // Panels are closed: completely tear down the global monitor to achieve 0% CPU and zero system interference
            if let em = eventMonitor {
                NSEvent.removeMonitor(em)
                eventMonitor = nil
            }
        }
    }
    
    private func setupKeyboardShortcuts() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if let self, self.detailWindow?.isKeyWindow == true,
               event.modifierFlags.intersection([.command, .control, .option]) == .command {
                let current = self.monitor.desktopZoom
                switch event.charactersIgnoringModifiers {
                case "+", "=": self.applyZoom(DesktopLayout.levels.first { $0 > current } ?? 105, remember: true)
                case "-": self.applyZoom(DesktopLayout.levels.last { $0 < current } ?? 85, remember: true)
                case "0": self.applyZoom(0, remember: true)
                default: return event
                }
                return nil
            }
            if event.keyCode == 53 { // ESC key
                if self?.systemPanel?.isVisible == true {
                    self?.closeSystemPanel()
                    return nil
                }
                if self?.aiPanel?.isVisible == true {
                    self?.closeAIPanel()
                    return nil
                }
            }
            return event
        }
    }
    
    private func startTimer() {
        systemItemView?.update(snapshot: monitor.snapshot)
        updateAISize()
        
        // Responsive status bar refresh timer (1.5s)
        updateTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.systemItemView?.update(snapshot: self.monitor.snapshot)
            self.updateAISize()
            if self.quotaMgr.isAIPanelVisible {
                self.quotaMgr.fetchAntigravityLiveDaemonQuota(force: false)
                self.quotaMgr.fetchCodexLiveQuota(force: false)
            }
        }
        RunLoop.main.add(updateTimer!, forMode: .common)
    }
    
    private func checkInitialArguments() {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--snapshot"), idx + 1 < args.count {
            let dir = args[idx + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
                self?.snapshotAll(toDir: dir)
            }
        }
    }
    
    func snapshotAll(toDir: String) {
        try? FileManager.default.createDirectory(atPath: toDir, withIntermediateDirectories: true)
        
        // 1. Snapshot system status bar item
        if let sView = systemItemView, let rep = sView.bitmapImageRepForCachingDisplay(in: sView.bounds) {
            sView.cacheDisplay(in: sView.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: "\(toDir)/sysbar_system_item.png"))
            }
        }
        
        // 2. Snapshot AI status item (Antigravity active)
        quotaMgr.setStatusAI(.antigravity)
        updateAISize()
        if let aView = aiItemView, let rep = aView.bitmapImageRepForCachingDisplay(in: aView.bounds) {
            aView.cacheDisplay(in: aView.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: "\(toDir)/sysbar_item_7d_5h.png"))
                try? data.write(to: URL(fileURLWithPath: "\(toDir)/sysbar_ai_item_antigravity.png"))
            }
        }
        
        // 3. Snapshot AI status item (Codex active)
        quotaMgr.setStatusAI(.codex)
        updateAISize()
        if let aView = aiItemView, let rep = aView.bitmapImageRepForCachingDisplay(in: aView.bounds) {
            aView.cacheDisplay(in: aView.bounds, to: rep)
            if let data = rep.representation(using: .png, properties: [:]) {
                try? data.write(to: URL(fileURLWithPath: "\(toDir)/sysbar_ai_item_codex.png"))
            }
        }
        quotaMgr.setStatusAI(.antigravity) // revert
        updateAISize()
        
        // 4. Snapshot System Tabs (Traffic & Hardware)
        let sysTabs: [(SystemTab, String, Double, Double)] = [
            (.traffic, "tab_traffic_nothing.png", 0.1, 0.6),
            (.hardware, "tab_hardware_accents.png", 0.9, 1.4)
        ]
        for (tab, filename, triggerDelay, captureDelay) in sysTabs {
            DispatchQueue.main.asyncAfter(deadline: .now() + triggerDelay) { [weak self] in
                guard let self = self else { return }
                self.monitor.systemTab = tab
                self.monitor.isPanelVisible = true
                self.systemPanel.makeKeyAndOrderFront(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + (captureDelay - triggerDelay)) { [weak self] in
                    guard let self = self, let view = self.systemPanel.contentView else { return }
                    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: rep)
                        if let data = rep.representation(using: .png, properties: [:]) {
                            try? data.write(to: URL(fileURLWithPath: "\(toDir)/\(filename)"))
                        }
                    }
                }
            }
        }
        
        // 5. Snapshot AI Tabs (All Multi-AI Providers)
        let aiTabs: [(ActiveAISource, String, Double, Double)] = [
            (.antigravity, "tab_antigravity_7d_5h.png", 1.8, 2.3),
            (.codex, "tab_codex_7d_5h.png", 2.6, 3.1),
            (.claude, "tab_claude_reserved.png", 3.4, 3.9),
            (.deepseek, "tab_deepseek_reserved.png", 4.2, 4.7)
        ]
        for (source, filename, triggerDelay, captureDelay) in aiTabs {
            DispatchQueue.main.asyncAfter(deadline: .now() + triggerDelay) { [weak self] in
                guard let self = self else { return }
                self.systemPanel.orderOut(nil)
                self.monitor.isPanelVisible = false
                self.quotaMgr.selectedAITab = source
                self.quotaMgr.setStatusAI(source)
                self.quotaMgr.isAIPanelVisible = true
                let h = self.currentAIPanelHeight()
                self.aiPanel.setFrame(NSRect(x: 100, y: 200, width: 360, height: h), display: true)
                self.aiPanel.contentView?.frame = NSRect(x: 0, y: 0, width: 360, height: h)
                self.aiPanel.makeKeyAndOrderFront(nil)
                DispatchQueue.main.asyncAfter(deadline: .now() + (captureDelay - triggerDelay)) { [weak self] in
                    guard let self = self, let view = self.aiPanel.contentView else { return }
                    if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                        view.cacheDisplay(in: view.bounds, to: rep)
                        if let data = rep.representation(using: .png, properties: [:]) {
                            try? data.write(to: URL(fileURLWithPath: "\(toDir)/\(filename)"))
                        }
                    }
                }
            }
        }
        
        if CommandLine.arguments.contains("--exit-after-snapshot") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.2) {
                exit(0)
            }
        }
    }
}
