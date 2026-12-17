import Foundation
import SwiftUI
import Security
import SQLite3

class QuotaManager: ObservableObject {
    @Published var antigravityProfile: AIProfileQuota
    @Published var codexProfile: AIProfileQuota
    @Published var claudeProfile: AIProfileQuota
    @Published var cursorProfile: AIProfileQuota
    @Published var copilotProfile: AIProfileQuota
    @Published var deepseekProfile: AIProfileQuota
    
    private var rawAccountName: String = ""
    private var rawAccountEmail: String = ""
    private var rawAccountPlan: String = "Google AI"
    
    // Independent AI Selection: which one to view in AI Window, and which ONE to display in Status Bar!
    @Published var selectedAITab: ActiveAISource = .antigravity {
        didSet {
            onAITabChanged?()
        }
    }
    @Published var activeStatusAI: ActiveAISource = .antigravity
    var onActiveAIChanged: (() -> Void)?
    var onAITabChanged: (() -> Void)?
    
    // Status Bar Values for the active AI capsule
    @Published var antigravityModelName: String = "Antigravity"
    @Published var antigravity7dStr: String = "—"
    @Published var antigravity5hStr: String = "—"
    @Published var antigravityCapsuleText: String = "Antigravity · 5h: — · 7d: —"
    
    // Codex Quota (Live ChatGPT / Wham Rate Limits)
    @Published var isCodexExhausted: Bool = false
    @Published var codex7dStr: String = "—"
    @Published var codex5hStr: String = "—"
    @Published var codexCapsuleText: String = "Codex · 5h: — · 7d: —"
    
    // Claude Code Quota (Live Anthropic OAuth Usage API)
    @Published var isClaudeExhausted: Bool = false
    @Published var claude7dStr: String = "—"
    @Published var claude5hStr: String = "—"
    @Published var claudeCapsuleText: String = "Claude · 5h: — · 7d: —"
    private var lastClaudeFetchAt: Date = .distantPast
    
    // Grok Build (formerly Cursor) Quota (Live Monthly Request Usage from state.vscdb)
    @Published var isCursorExhausted: Bool = false
    @Published var cursor30dStr: String = "—"
    @Published var cursorCapsuleText: String = "Grok Build · 月度: —"
    private var lastCursorFetchAt: Date = .distantPast
    
    // GitHub Copilot Quota (Live Monthly Premium Requests from ~/.config/github-copilot)
    @Published var isCopilotExhausted: Bool = false
    @Published var copilot30dStr: String = "—"
    @Published var copilotCapsuleText: String = "Copilot · 月度: —"
    private var lastCopilotFetchAt: Date = .distantPast
    
    // Auto-Scan Mode (Enabled by default: continuously scans all quota-limited AI coding tools)
    @Published var autoScanEnabled: Bool = UserDefaults.standard.object(forKey: "sysbar_ai_auto_scan") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(autoScanEnabled, forKey: "sysbar_ai_auto_scan")
            if autoScanEnabled {
                refreshAllLiveQuotas()
            }
        }
    }
    @Published var isScanning: Bool = false
    
    // Connection state observer (auto-show/hide top menu bar AI capsule)
    var onConnectionStateChanged: (() -> Void)?
    var onToggleAIMenuCapsule: ((Bool) -> Void)?
    @Published var showAIMenuCapsulePreference: Bool = UserDefaults.standard.object(forKey: "sysbar_show_ai_item") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showAIMenuCapsulePreference, forKey: "sysbar_show_ai_item")
            onToggleAIMenuCapsule?(showAIMenuCapsulePreference)
        }
    }
    
    var connectedSources: [ActiveAISource] {
        ActiveAISource.allCases.filter { isSourceConnected($0) }
    }
    
    var hasAnyConnectedAI: Bool {
        !connectedSources.isEmpty
    }
    
    func isSourceConnected(_ source: ActiveAISource) -> Bool {
        let p = profile(for: source)
        return p.isActive || !p.categories.isEmpty
    }
    
    func syncActiveStatusSourceIfNeeded() {
        if !isSourceConnected(activeStatusAI), let firstConnected = connectedSources.first {
            activeStatusAI = firstConnected
            UserDefaults.standard.set(firstConnected.rawValue, forKey: "sysbar_active_status_ai")
            onActiveAIChanged?()
        }
        onConnectionStateChanged?()
    }
    
    func refreshAllLiveQuotas() {
        DispatchQueue.main.async {
            self.isScanning = true
        }
        refreshLocalQuota()
        fetchAntigravityLiveDaemonQuota(force: true)
        fetchCodexLiveQuota(force: true)
        fetchClaudeLiveQuota(force: true)
        fetchCursorLiveQuota(force: true)
        fetchCopilotLiveQuota(force: true)
        syncActiveStatusSourceIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [weak self] in
            self?.isScanning = false
        }
    }
    
    func isAppInstalled(_ source: ActiveAISource) -> Bool {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        switch source {
        case .antigravity:
            return fm.fileExists(atPath: "/Applications/Antigravity.app")
                || fm.fileExists(atPath: home + "/Applications/Antigravity.app")
                || fm.fileExists(atPath: home + "/.gemini/antigravity")
        case .codex:
            return fm.fileExists(atPath: "/Applications/Codex.app")
                || fm.fileExists(atPath: "/usr/local/bin/codex")
                || fm.fileExists(atPath: "/opt/homebrew/bin/codex")
                || fm.fileExists(atPath: home + "/.codex")
        case .claude:
            return fm.fileExists(atPath: "/usr/local/bin/claude")
                || fm.fileExists(atPath: "/opt/homebrew/bin/claude")
                || fm.fileExists(atPath: "/Applications/Claude.app")
        case .cursor:
            return fm.fileExists(atPath: "/Applications/Grok Build.app")
                || fm.fileExists(atPath: "/Applications/Cursor.app")
                || fm.fileExists(atPath: home + "/Library/Application Support/Grok Build/User/globalStorage/state.vscdb")
                || fm.fileExists(atPath: home + "/Library/Application Support/Cursor/User/globalStorage/state.vscdb")
        case .copilot:
            return fm.fileExists(atPath: home + "/.config/github-copilot/hosts.json")
                || fm.fileExists(atPath: home + "/.config/github-copilot/apps.json")
        case .deepseek:
            return fm.fileExists(atPath: home + "/.deepseek/config.json")
                || fm.fileExists(atPath: home + "/.config/deepseek/config.json")
        }
    }
    
    func actionLabel(for source: ActiveAISource) -> String {
        return isAppInstalled(source) ? "打开 ↗" : "下载 ↗"
    }
    
    func openOrDownload(_ source: ActiveAISource) {
        let fm = FileManager.default
        let home = NSHomeDirectory()
        switch source {
        case .antigravity:
            if fm.fileExists(atPath: "/Applications/Antigravity.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Antigravity.app"))
            } else if fm.fileExists(atPath: home + "/Applications/Antigravity.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: home + "/Applications/Antigravity.app"))
            } else if let url = URL(string: "https://antigravity.google") {
                NSWorkspace.shared.open(url)
            }
        case .codex:
            if fm.fileExists(atPath: "/Applications/Codex.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Codex.app"))
            } else if isAppInstalled(.codex) {
                if let url = URL(string: "https://chatgpt.com/codex/settings/usage") {
                    NSWorkspace.shared.open(url)
                }
            } else if let url = URL(string: "https://openai.com/codex") {
                NSWorkspace.shared.open(url)
            }
        case .claude:
            if fm.fileExists(atPath: "/Applications/Claude.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Claude.app"))
            } else if let url = URL(string: "https://claude.ai/code") {
                NSWorkspace.shared.open(url)
            }
        case .cursor:
            if fm.fileExists(atPath: "/Applications/Grok Build.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Grok Build.app"))
            } else if fm.fileExists(atPath: "/Applications/Cursor.app") {
                NSWorkspace.shared.open(URL(fileURLWithPath: "/Applications/Cursor.app"))
            } else if let url = URL(string: "https://cursor.com") {
                NSWorkspace.shared.open(url)
            }
        case .copilot:
            if let url = URL(string: "https://github.com/settings/copilot") {
                NSWorkspace.shared.open(url)
            }
        case .deepseek:
            if let url = URL(string: "https://platform.deepseek.com") {
                NSWorkspace.shared.open(url)
            }
        }
    }
    
    @Published var lastUpdated: String = "刚刚"
    
    // Status Bar Items Active Flags (Mutual Observation)
    @Published var isSystemStatusItemActive: Bool = true
    @Published var isAIStatusItemActive: Bool = true
    
    // Window Pin / Always On Top (置顶 / 固定浮窗)
    @Published var isPinned: Bool = false {
        didSet {
            onPinChanged?(isPinned)
        }
    }
    var onPinChanged: ((Bool) -> Void)?
    
    var isAIPanelVisible: Bool = false
    private var isWritingUsageCache: Bool = false
    
    private var agyFileWatcher: DispatchSourceFileSystemObject?
    private var agyDaemonWatcher: DispatchSourceFileSystemObject?
    private var agyConvWatcher: DispatchSourceFileSystemObject?
    private var cdxFileWatcher: DispatchSourceFileSystemObject?
    private var daemonPollingTimer: Timer?
    @Published var isRefreshing: Bool = false
    
    var activeCapsuleText: String {
        return capsuleText(for: activeStatusAI)
    }
    
    func profile(for source: ActiveAISource) -> AIProfileQuota {
        switch source {
        case .antigravity: return antigravityProfile
        case .codex: return codexProfile
        case .claude: return claudeProfile
        case .cursor: return cursorProfile
        case .copilot: return copilotProfile
        case .deepseek: return deepseekProfile
        }
    }
    
    func capsuleText(for source: ActiveAISource) -> String {
        switch source {
        case .antigravity:
            return antigravityCapsuleText
        case .codex:
            return codexCapsuleText
        case .claude:
            if !claudeProfile.categories.isEmpty {
                return claudeCapsuleText
            }
            return claudeProfile.isActive ? "Claude · 已配置" : (ActiveAISource.claude.isDetectedOnMachine ? "Claude · 待登录" : "Claude · 未连接")
        case .cursor:
            if !cursorProfile.categories.isEmpty {
                return cursorCapsuleText
            }
            return cursorProfile.isActive ? "Grok Build · 已连接" : (ActiveAISource.cursor.isDetectedOnMachine ? "Grok Build · 待登录" : "Grok Build · 未连接")
        case .copilot:
            if !copilotProfile.categories.isEmpty {
                return copilotCapsuleText
            }
            return copilotProfile.isActive ? "Copilot · 已连接" : "Copilot · 未连接"
        case .deepseek:
            return deepseekProfile.accountType.contains("检测到") ? "DeepSeek · 已检测" : "DeepSeek · 待连接"
        }
    }
    
    func setStatusAI(_ ai: ActiveAISource) {
        self.activeStatusAI = ai
        UserDefaults.standard.set(ai.rawValue, forKey: "sysbar_active_status_ai")
        onActiveAIChanged?()
    }
    
    private func getCodexModelDisplayName() -> String {
        return "Codex 全模型通用配额"
    }

    init() {
        self.antigravityProfile = AIProfileQuota(
            brandName: "Antigravity",
            accountEmail: "检测中...",
            accountType: "Google AI · 本机实时配额",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        self.codexProfile = AIProfileQuota(
            brandName: "OpenAI Codex",
            accountEmail: "检测中...",
            accountType: "ChatGPT · 本机实时配额",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        self.claudeProfile = AIProfileQuota(
            brandName: "Anthropic Claude",
            accountEmail: "未检测到本地凭据",
            accountType: "支持 ~/.claude.json 或 API Key",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        self.cursorProfile = AIProfileQuota(
            brandName: "Grok Build",
            accountEmail: "未登录 Grok Build 账户",
            accountType: "xAI / SpaceX · 自动扫描 state.vscdb",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        self.copilotProfile = AIProfileQuota(
            brandName: "GitHub Copilot",
            accountEmail: "未检测到 Copilot 凭据",
            accountType: "GitHub · 自动扫描 hosts.json",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        self.deepseekProfile = AIProfileQuota(
            brandName: "DeepSeek",
            accountEmail: "未检测到本地凭据",
            accountType: "支持 ~/.deepseek/config.json",
            isActive: false,
            lastRefreshed: "刚刚",
            categories: []
        )
        
        if let saved = UserDefaults.standard.string(forKey: "sysbar_active_status_ai"),
           let src = ActiveAISource(rawValue: saved) {
            self.activeStatusAI = src
            self.selectedAITab = src
        }
        
        refreshLocalQuota()
        if autoScanEnabled {
            fetchAntigravityLiveDaemonQuota(force: true)
            fetchCodexLiveQuota(force: true)
            fetchClaudeLiveQuota(force: true)
            fetchCursorLiveQuota(force: true)
            fetchCopilotLiveQuota(force: true)
        }
        setupFileWatchers()
        
        // High-responsiveness auto-scan polling timer (5.0s for fast local daemons, 60s throttled for cloud OAuth APIs)
        daemonPollingTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self = self, self.autoScanEnabled else { return }
            self.fetchAntigravityLiveDaemonQuota(force: false)
            self.fetchCodexLiveQuota(force: false)
            self.fetchClaudeLiveQuota(force: false)
            self.fetchCursorLiveQuota(force: false)
            self.fetchCopilotLiveQuota(force: false)
        }
        if let t = daemonPollingTimer {
            RunLoop.main.add(t, forMode: .common)
        }
    }
    
    deinit {
        daemonPollingTimer?.invalidate()
        agyFileWatcher?.cancel()
        agyDaemonWatcher?.cancel()
        agyConvWatcher?.cancel()
        cdxFileWatcher?.cancel()
    }
    
    private func setupFileWatchers() {
        // 1. Watch daemon directory for restarts or new hub files
        let daemonDir = NSHomeDirectory() + "/.gemini/antigravity/daemon"
        let daemonFd = open(daemonDir, O_EVTONLY)
        if daemonFd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: daemonFd, eventMask: [.write, .extend, .attrib], queue: .main)
            src.setEventHandler { [weak self] in
                self?.fetchAntigravityLiveDaemonQuota(force: true)
            }
            src.setCancelHandler { close(daemonFd) }
            src.resume()
            self.agyDaemonWatcher = src
        }
        
        // 2. Watch conversations directory for real-time turn activity
        let convDir = NSHomeDirectory() + "/.gemini/antigravity/conversations"
        let convFd = open(convDir, O_EVTONLY)
        if convFd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: convFd, eventMask: [.write, .extend, .attrib], queue: .main)
            src.setEventHandler { [weak self] in
                self?.fetchAntigravityLiveDaemonQuota(force: true)
            }
            src.setCancelHandler { close(convFd) }
            src.resume()
            self.agyConvWatcher = src
        }

        // 3. Watch usage.json if edited externally
        let agyPath = NSHomeDirectory() + "/.gemini/antigravity/usage.json"
        let agyFd = open(agyPath, O_EVTONLY)
        if agyFd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: agyFd, eventMask: [.write, .extend, .attrib], queue: .main)
            src.setEventHandler { [weak self] in
                guard let self = self, !self.isWritingUsageCache else { return }
                self.refreshLocalQuota()
                self.onActiveAIChanged?()
            }
            src.setCancelHandler { close(agyFd) }
            src.resume()
            self.agyFileWatcher = src
        }
        
        // 4. Watch codex usage.json
        let cdxPath = NSHomeDirectory() + "/.config/codex/usage.json"
        let cdxFd = open(cdxPath, O_EVTONLY)
        if cdxFd >= 0 {
            let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: cdxFd, eventMask: [.write, .extend, .attrib], queue: .main)
            src.setEventHandler { [weak self] in
                guard let self = self, !self.isWritingUsageCache else { return }
                self.refreshLocalQuota()
                self.onActiveAIChanged?()
            }
            src.setCancelHandler { close(cdxFd) }
            src.resume()
            self.cdxFileWatcher = src
        }
    }
    
    func refreshLocalQuota() {
        // 1. Read Antigravity local user config if available
        let appStoragePath = NSHomeDirectory() + "/Library/Application Support/Antigravity/app_storage.json"
        if let data = FileManager.default.contents(atPath: appStoragePath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let userEmail = (json["agy.onboarding.lastLoginUsername"] as? String) ?? (json["jetski.onboarding.lastLoginUsername"] as? String), !userEmail.isEmpty {
            self.rawAccountEmail = userEmail
            self.antigravityProfile.accountEmail = userEmail
            self.antigravityProfile.isActive = true
        }
        
        // 2. Read ~/.gemini/antigravity/usage.json if available
        let agyUsagePath = NSHomeDirectory() + "/.gemini/antigravity/usage.json"
        if let data = FileManager.default.contents(atPath: agyUsagePath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let email = (json["account_email"] as? String) ?? self.rawAccountEmail
            let name = (json["account_name"] as? String) ?? self.rawAccountName
            if !email.isEmpty {
                self.rawAccountEmail = email
                self.rawAccountName = name
                self.antigravityProfile.accountEmail = name.isEmpty ? email : "\(name) (\(email))"
                self.antigravityProfile.isActive = true
            }
            if let plan = json["plan"] as? String, !plan.isEmpty {
                self.rawAccountPlan = plan
                self.antigravityProfile.accountType = "\(plan) · Personal Google account"
            }
            if let model = json["model"] as? String {
                self.antigravityModelName = model
            }
            let g7d = (json["gemini_7d_percent"] as? Double) ?? (json["7d_percent"] as? Double) ?? -1.0
            let g7dReset = (json["gemini_7d_reset"] as? String) ?? (json["7d_reset"] as? String) ?? "重置时间未知"
            let g5h = (json["gemini_5h_percent"] as? Double) ?? (json["5h_percent"] as? Double) ?? -1.0
            let g5hReset = (json["gemini_5h_reset"] as? String) ?? (json["5h_reset"] as? String) ?? "重置时间未知"
            
            let cg7d = (json["claude_gpt_7d_percent"] as? Double) ?? (json["claude_gpt_7d"] as? Double) ?? -1.0
            let cg7dReset = (json["claude_gpt_7d_reset"] as? String) ?? "重置时间未知"
            let cg5h = (json["claude_gpt_5h_percent"] as? Double) ?? (json["claude_gpt_5h"] as? Double) ?? -1.0
            let cg5hReset = (json["claude_gpt_5h_reset"] as? String) ?? "重置时间未知"
            
            self.antigravity7dStr = quotaString(g7d)
            self.antigravity5hStr = quotaString(g5h)
            
            self.antigravityProfile.categories = [
                ModelCategoryQuota(
                    categoryName: "Gemini Models",
                    windows: [
                        RollingWindowQuota(
                            windowLabel: "5h",
                            percent: g5h,
                            resetText: g5hReset,
                            isExhausted: false
                        ),
                        RollingWindowQuota(
                            windowLabel: "7d",
                            percent: g7d,
                            resetText: g7dReset,
                            isExhausted: false
                        )
                    ]
                ),
                ModelCategoryQuota(
                    categoryName: "Claude and GPT models",
                    windows: [
                        RollingWindowQuota(
                            windowLabel: "5h",
                            percent: cg5h,
                            resetText: cg5hReset,
                            isExhausted: false
                        ),
                        RollingWindowQuota(
                            windowLabel: "7d",
                            percent: cg7d,
                            resetText: cg7dReset,
                            isExhausted: false
                        )
                    ]
                )
            ]
        }
        
        if self.antigravityProfile.accountEmail == "检测中..." {
            self.antigravityProfile.accountEmail = "未登录 Google 账户"
            self.antigravityProfile.accountType = "请在 Antigravity 中登录"
            self.antigravityProfile.isActive = false
        }
        self.antigravityCapsuleText = "Antigravity · 5h: \(antigravity5hStr) · 7d: \(antigravity7dStr)"
        
        codexProfile.isActive = false
        codexProfile.accountEmail = "检测中..."
        // 3. Read real Codex account from ~/.codex/auth.json if available
        let codexAuthPath = NSHomeDirectory() + "/.codex/auth.json"
        if let data = FileManager.default.contents(atPath: codexAuthPath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let tokens = json["tokens"] as? [String: Any],
           let idToken = tokens["id_token"] as? String {
            let parts = idToken.split(separator: ".")
            if parts.count >= 2 {
                var b64 = String(parts[1])
                while b64.count % 4 != 0 { b64.append("=") }
                b64 = b64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                if let payloadData = Data(base64Encoded: b64),
                   let claims = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] {
                    let email = claims["email"] as? String
                    let name = claims["name"] as? String
                    if let em = email, !em.isEmpty {
                        let displayName = (name != nil && !name!.isEmpty) ? name! : em.components(separatedBy: "@").first ?? "User"
                        self.codexProfile.accountEmail = "\(displayName) (\(em))"
                        self.codexProfile.isActive = true
                    }
                    if let authInfo = claims["https://api.openai.com/auth"] as? [String: Any],
                       let plan = authInfo["chatgpt_plan_type"] as? String {
                        self.codexProfile.accountType = "ChatGPT \(plan.capitalized) · Personal account"
                    }
                }
            }
        }
        
        if self.codexProfile.accountEmail == "检测中..." {
            self.codexProfile.accountEmail = "未登录 OpenAI 账户"
            self.codexProfile.accountType = "请在终端执行 codex 登录"
            self.codexProfile.isActive = false
        }
        
        // 4. Read ~/.config/codex/usage.json if available
        let cdxUsagePath = NSHomeDirectory() + "/.config/codex/usage.json"
        let initialCodexModel = self.getCodexModelDisplayName()
        if codexProfile.isActive, let data = FileManager.default.contents(atPath: cdxUsagePath),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let ex = (json["is_exhausted"] as? Bool) ?? false
            self.isCodexExhausted = ex
            let p7d = (json["7d_percent"] as? Double) ?? -1.0
            let p5h = (json["5h_percent"] as? Double) ?? -1.0
            self.codex7dStr = quotaString(p7d)
            self.codex5hStr = quotaString(p5h)
            let r7d = (json["7d_reset"] as? String) ?? "重置时间未知"
            let r5h = (json["5h_reset"] as? String) ?? "重置时间未知"
            self.codexProfile.categories = [
                ModelCategoryQuota(
                    categoryName: initialCodexModel,
                    windows: [
                        RollingWindowQuota(windowLabel: "5h", percent: p5h, resetText: r5h, isExhausted: ex),
                        RollingWindowQuota(windowLabel: "7d", percent: p7d, resetText: r7d, isExhausted: ex)
                    ]
                )
            ]
        } else {
            self.isCodexExhausted = false
            self.codex7dStr = "—"
            self.codex5hStr = "—"
            self.codexProfile.categories = []
        }
        
        if self.isCodexExhausted {
            self.codexCapsuleText = "Codex · 额度已用尽"
        } else {
            self.codexCapsuleText = "Codex · 5h: \(codex5hStr) · 7d: \(codex7dStr)"
        }
        
        // 5. Dynamic Claude Detection (Checks ~/.claude.json, CLI, Claude.app, or API Key)
        let hasClaudeCLI = FileManager.default.fileExists(atPath: "/usr/local/bin/claude")
        let hasClaudeApp = FileManager.default.fileExists(atPath: "/Applications/Claude.app")
        let claudeJsonPath = NSHomeDirectory() + "/.claude.json"
        let claudeDirPath = NSHomeDirectory() + "/.claude"
        let hasClaudeFiles = FileManager.default.fileExists(atPath: claudeJsonPath) || FileManager.default.fileExists(atPath: claudeDirPath)
        
        let envKey = ProcessInfo.processInfo.environment["ANTHROPIC_API_KEY"] ?? ""
        if !envKey.isEmpty {
            self.claudeProfile.accountEmail = "ANTHROPIC_API_KEY 已配置"
            self.claudeProfile.accountType = "Anthropic Claude · API 已配置 · 未验证额度"
            self.claudeProfile.isActive = true
            self.claudeProfile.categories = []
        } else if hasClaudeCLI || hasClaudeApp || hasClaudeFiles {
            // Claude runtime/app exists on machine, but not yet authenticated/logged in
            self.claudeProfile.accountEmail = "未登录 Anthropic 账户"
            if hasClaudeCLI {
                self.claudeProfile.accountType = "检测到 Claude Code · 终端待登录"
            } else {
                self.claudeProfile.accountType = "检测到 Claude 客户端 · 待登录"
            }
            self.claudeProfile.isActive = false
            self.claudeProfile.categories = []
        } else {
            self.claudeProfile.accountEmail = "未检测到本地凭证"
            self.claudeProfile.accountType = "支持 ~/.claude.json 或 API Key"
            self.claudeProfile.isActive = false
            self.claudeProfile.categories = []
        }
        
        let detected = ["~/.deepseek/config.json","~/.config/deepseek/config.json"].contains {
            FileManager.default.fileExists(atPath: ($0 as NSString).expandingTildeInPath)
        }
        deepseekProfile.accountType = detected ? "检测到配置文件 · 未验证额度" : "未检测到配置"
        deepseekProfile.accountEmail = "暂无账号信息"
        deepseekProfile.isActive = false
        deepseekProfile.categories = []

        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        self.lastUpdated = formatter.string(from: Date())
    }
    
    private var lastDaemonFetchTime: Date = .distantPast
    
    // MARK: - Native Direct Antigravity Quota Fetcher via LanguageServerService
    func fetchAntigravityLiveDaemonQuota(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastDaemonFetchTime) < 3.0 {
            return
        }
        lastDaemonFetchTime = Date()
        
        let daemonDir = NSHomeDirectory() + "/.gemini/antigravity/daemon"
        guard let files = try? FileManager.default.contentsOfDirectory(atPath: daemonDir) else { return }
        let hubFiles = files.filter { $0.hasPrefix("hub_") && $0.hasSuffix(".json") }
        guard !hubFiles.isEmpty else { return }
        
        // Sort newest first by modification date
        let sortedHubs = hubFiles.sorted { f1, f2 in
            let p1 = "\(daemonDir)/\(f1)"
            let p2 = "\(daemonDir)/\(f2)"
            let d1 = (try? FileManager.default.attributesOfItem(atPath: p1)[.modificationDate] as? Date) ?? .distantPast
            let d2 = (try? FileManager.default.attributesOfItem(atPath: p2)[.modificationDate] as? Date) ?? .distantPast
            return d1 > d2
        }
        
        // Find alive daemon
        var activePort: Int?
        var activeToken: String?
        for hubFile in sortedHubs {
            let fullPath = "\(daemonDir)/\(hubFile)"
            guard let data = FileManager.default.contents(atPath: fullPath),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let httpPort = json["httpPort"] as? Int,
                  let csrfToken = json["csrfToken"] as? String else { continue }
            
            if let pid = json["pid"] as? Int32 {
                if kill(pid, 0) == 0 {
                    activePort = httpPort
                    activeToken = csrfToken
                    break
                }
            } else {
                activePort = httpPort
                activeToken = csrfToken
                break
            }
        }
        
        guard let httpPort = activePort, let csrfToken = activeToken else { return }
        
        // 1. Fetch live user profile status (captures account switching, email, name, and plan dynamically)
        if let userStatusUrl = URL(string: "http://127.0.0.1:\(httpPort)/exa.language_server_pb.LanguageServerService/GetUserStatus") {
            var uReq = URLRequest(url: userStatusUrl)
            uReq.httpMethod = "POST"
            uReq.timeoutInterval = 3.5
            uReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            uReq.setValue(csrfToken, forHTTPHeaderField: "x-codeium-csrf-token")
            uReq.httpBody = "{}".data(using: .utf8)
            URLSession.shared.dataTask(with: uReq) { [weak self] uData, _, _ in
                guard let self = self, let uData = uData,
                      let uJson = try? JSONSerialization.jsonObject(with: uData) as? [String: Any],
                      let status = uJson["userStatus"] as? [String: Any] else { return }
                
                let email = status["email"] as? String ?? ""
                let name = status["name"] as? String ?? ""
                let planInfo = (status["planStatus"] as? [String: Any])?["planInfo"] as? [String: Any]
                let planName = planInfo?["planName"] as? String ?? ""
                
                DispatchQueue.main.async {
                    if !email.isEmpty {
                        self.rawAccountEmail = email
                        self.rawAccountName = name
                        self.rawAccountPlan = "Google AI \(planName)"
                        self.antigravityProfile.accountEmail = name.isEmpty ? email : "\(name) (\(email))"
                        self.antigravityProfile.accountType = "\(self.rawAccountPlan) · Personal Google account"
                        self.antigravityProfile.isActive = true
                    }
                }
            }.resume()
        }
        
        // 2. Fetch live model quotas
        guard let url = URL(string: "http://127.0.0.1:\(httpPort)/exa.language_server_pb.LanguageServerService/RetrieveUserQuotaSummary") else { return }
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 3.5
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(csrfToken, forHTTPHeaderField: "x-codeium-csrf-token")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["forceRefresh": true])
        
        DispatchQueue.main.async {
            self.isRefreshing = true
        }
        
        let task = URLSession.shared.dataTask(with: request) { [weak self] respData, _, err in
            guard let self = self else { return }
            defer {
                DispatchQueue.main.async {
                    self.isRefreshing = false
                }
            }
            guard let respData = respData, err == nil else { return }
            guard let respJson = try? JSONSerialization.jsonObject(with: respData) as? [String: Any],
                  let response = respJson["response"] as? [String: Any],
                  let groups = response["groups"] as? [[String: Any]] else { return }
            
            var g7d = -1.0
            var g5h = -1.0
            var g7dReset = "重置时间未知"
            var g5hReset = "重置时间未知"
            var cg7d = -1.0
            var cg5h = -1.0
            var cg7dReset = "重置时间未知"
            var cg5hReset = "重置时间未知"
            
            for group in groups {
                let dname = group["displayName"] as? String ?? ""
                let buckets = group["buckets"] as? [[String: Any]] ?? []
                if dname.contains("Gemini") {
                    for b in buckets {
                        let bid = b["bucketId"] as? String ?? ""
                        guard let frac = b["remainingFraction"] as? Double, (0...1).contains(frac) else { continue }
                        let desc = b["description"] as? String ?? ""
                        let rt = b["resetTime"] as? String
                        let resetText = self.formatResetCountdown(resetTime: rt, fallbackDesc: desc)
                        
                        let percentValue = frac * 100.0
                        if bid.contains("weekly") {
                            g7d = percentValue
                            g7dReset = resetText
                        } else if bid.contains("5h") {
                            g5h = percentValue
                            g5hReset = resetText
                        }
                    }
                } else if dname.contains("Claude") {
                    for b in buckets {
                        let bid = b["bucketId"] as? String ?? ""
                        guard let frac = b["remainingFraction"] as? Double, (0...1).contains(frac) else { continue }
                        let desc = b["description"] as? String ?? ""
                        let rt = b["resetTime"] as? String
                        let resetText = self.formatResetCountdown(resetTime: rt, fallbackDesc: desc)
                        
                        let percentValue = frac * 100.0
                        if bid.contains("weekly") {
                            cg7d = percentValue
                            cg7dReset = resetText
                        } else if bid.contains("5h") {
                            cg5h = percentValue
                            cg5hReset = resetText
                        }
                    }
                }
            }
            
            DispatchQueue.main.async {
                guard [g7d,g5h,cg7d,cg5h].contains(where: { $0 >= 0 }) else { return }
                // If any quota was used (< 99.99), never display false 100%
                let g7dDisplayInt: Int = (g7d < 99.99 && g7d >= 99.0) ? 99 : (g7d >= 99.99 ? 100 : Int(g7d))
                let g5hDisplayInt: Int = (g5h < 99.99 && g5h >= 99.0) ? 99 : (g5h >= 99.99 ? 100 : Int(g5h))
                
                self.antigravity7dStr = quotaString(g7d)
                self.antigravity5hStr = quotaString(g5h)
                self.antigravityCapsuleText = "Antigravity · 5h: \(self.antigravity5hStr) · 7d: \(self.antigravity7dStr)"
                
                self.antigravityProfile.categories = [
                    ModelCategoryQuota(
                        categoryName: "Gemini Models",
                        windows: [
                            RollingWindowQuota(windowLabel: "5h", percent: g5h, resetText: g5hReset, isExhausted: false),
                            RollingWindowQuota(windowLabel: "7d", percent: g7d, resetText: g7dReset, isExhausted: false)
                        ]
                    ),
                    ModelCategoryQuota(
                        categoryName: "Claude and GPT models",
                        windows: [
                            RollingWindowQuota(windowLabel: "5h", percent: cg5h, resetText: cg5hReset, isExhausted: false),
                            RollingWindowQuota(windowLabel: "7d", percent: cg7d, resetText: cg7dReset, isExhausted: false)
                        ]
                    )
                ]
                
                let formatter = DateFormatter()
                formatter.dateFormat = "HH:mm:ss"
                self.lastUpdated = formatter.string(from: Date())
                self.onActiveAIChanged?()
                self.syncActiveStatusSourceIfNeeded()
                var usageDict: [String: Any] = [
                    "plan": self.rawAccountPlan,
                    "model": self.antigravityModelName,
                    "gemini_7d_percent": g7dDisplayInt,
                    "gemini_7d_reset": g7dReset,
                    "gemini_5h_percent": g5hDisplayInt,
                    "gemini_5h_reset": g5hReset,
                    "claude_gpt_7d_percent": Int(cg7d),
                    "claude_gpt_7d_reset": cg7dReset,
                    "claude_gpt_5h_percent": Int(cg5h),
                    "claude_gpt_5h_reset": cg5hReset
                ]
                for key in ["gemini_7d","gemini_5h","claude_gpt_7d","claude_gpt_5h"] where (usageDict[key+"_percent"] as? Int) == -1 {
                    usageDict[key+"_percent"] = nil
                    usageDict[key+"_reset"] = nil
                }
                if !self.rawAccountName.isEmpty {
                    usageDict["account_name"] = self.rawAccountName
                }
                if !self.rawAccountEmail.isEmpty {
                    usageDict["account_email"] = self.rawAccountEmail
                }
                if let uData = try? JSONSerialization.data(withJSONObject: usageDict, options: [.prettyPrinted]) {
                    self.isWritingUsageCache = true
                    let uPath = NSHomeDirectory() + "/.gemini/antigravity/usage.json"
                    try? uData.write(to: URL(fileURLWithPath: uPath))
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        self?.isWritingUsageCache = false
                    }
                }
            }
        }
        task.resume()
    }
    
    private func formatResetCountdown(resetTime: String?, fallbackDesc: String) -> String {
        if let rt = resetTime {
            let isoFormatter = ISO8601DateFormatter()
            isoFormatter.formatOptions = [.withInternetDateTime]
            if let date = isoFormatter.date(from: rt) {
                let diff = date.timeIntervalSince(Date())
                if diff > 0 {
                    let totalMinutes = Int(diff / 60)
                    let days = totalMinutes / (24 * 60)
                    let hours = (totalMinutes % (24 * 60)) / 60
                    let minutes = totalMinutes % 60
                    if days > 0 {
                        return "将于 \(days) 天 \(hours) 小时后完全刷新"
                    } else if hours > 0 {
                        return "将于 \(hours) 小时 \(minutes) 分钟后完全刷新"
                    } else {
                        return "将于 \(max(1, minutes)) 分钟后完全刷新"
                    }
                } else {
                    return "重置时间未知"
                }
            }
        }
        return translateResetText(fallbackDesc)
    }
    
    private func translateResetText(_ desc: String) -> String {
        guard !desc.isEmpty else { return "重置时间未知" }
        if let range = desc.range(of: "fully refresh in ") {
            var rem = String(desc[range.upperBound...])
            if rem.hasSuffix(".") { rem.removeLast() }
            let translated = rem
                .replacingOccurrences(of: "less than a minute", with: "不到 1 分钟")
                .replacingOccurrences(of: "less than a", with: "不到 1")
                .replacingOccurrences(of: "days", with: "天")
                .replacingOccurrences(of: "day", with: "天")
                .replacingOccurrences(of: "hours", with: "小时")
                .replacingOccurrences(of: "hour", with: "小时")
                .replacingOccurrences(of: "minutes", with: "分钟")
                .replacingOccurrences(of: "minute", with: "分钟")
                .replacingOccurrences(of: ", ", with: " ")
                .trimmingCharacters(in: .whitespaces)
            return "将于 \(translated)后完全刷新"
        }
        return desc
    }

    private var lastCodexFetchTime: Date = .distantPast

    // MARK: - Native Direct Codex Quota Fetcher via ChatGPT WHAM Usage Endpoint
    func fetchCodexLiveQuota(force: Bool = false) {
        if !force && Date().timeIntervalSince(lastCodexFetchTime) < 5.0 {
            return
        }
        lastCodexFetchTime = Date()
        
        let authPath = NSHomeDirectory() + "/.codex/auth.json"
        guard let data = FileManager.default.contents(atPath: authPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = json["tokens"] as? [String: Any],
              let accessToken = tokens["access_token"] as? String else { return }
        
        let accountId = tokens["account_id"] as? String
        
        guard let url = URL(string: "https://chatgpt.com/backend-api/wham/usage") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 4.0
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        if let accId = accountId {
            request.setValue(accId, forHTTPHeaderField: "chatgpt-account-id")
        }
        
        let task = URLSession.shared.dataTask(with: request) { [weak self] respData, _, err in
            guard let self = self, let respData = respData, err == nil else { return }
            guard let respJson = try? JSONSerialization.jsonObject(with: respData) as? [String: Any] else { return }
            
            let rateLimit = respJson["rate_limit"] as? [String: Any]
            let allowed = (rateLimit?["allowed"] as? Bool) ?? true
            let limitReached = (rateLimit?["limit_reached"] as? Bool) ?? false
            
            let primary = rateLimit?["primary_window"] as? [String: Any]
            let primaryUsed = (primary?["used_percent"] as? Double) ?? -1.0
            let primaryRem = primaryUsed < 0 ? -1.0 : max(0.0, min(100.0, 100.0 - primaryUsed))
            
            let secondary = rateLimit?["secondary_window"] as? [String: Any]
            let secondaryUsed = (secondary?["used_percent"] as? Double) ?? -1.0
            let secondaryRem = secondaryUsed < 0 ? -1.0 : max(0.0, min(100.0, 100.0 - secondaryUsed))
            
            guard primaryRem >= 0 || secondaryRem >= 0 else { return }
            let isExhausted = limitReached || !allowed || primaryRem == 0 || secondaryRem == 0
            
            DispatchQueue.main.async {
                self.isCodexExhausted = isExhausted
                self.codex7dStr = quotaString(secondaryRem)
                self.codex5hStr = quotaString(primaryRem)
                
                if isExhausted {
                    self.codexCapsuleText = "Codex · 额度已用尽"
                } else {
                    self.codexCapsuleText = "Codex · 5h: \(self.codex5hStr) · 7d: \(self.codex7dStr)"
                }
                
                self.codexProfile.isActive = true
                if let plan = respJson["plan_type"] as? String {
                    self.codexProfile.accountType = "ChatGPT " + plan.capitalized
                }
                
                let secResetSec = (secondary?["reset_after_seconds"] as? Int) ?? 0
                let priResetSec = (primary?["reset_after_seconds"] as? Int) ?? 0
                
                let p7dReset: String
                if secondaryUsed <= 0.0 {
                    p7dReset = "配额充足 · 100% 剩余未消耗"
                } else if secResetSec > 0 {
                    let days = secResetSec / 86400
                    let hours = (secResetSec % 86400) / 3600
                    let mins = (secResetSec % 3600) / 60
                    if days > 0 {
                        p7dReset = "将于 \(days) 天 \(hours) 小时后完全刷新"
                    } else if hours > 0 {
                        p7dReset = "将于 \(hours) 小时 \(mins) 分钟后完全刷新"
                    } else {
                        p7dReset = "将于 \(max(1, mins)) 分钟后完全刷新"
                    }
                } else {
                    p7dReset = "周期配额已使用 \(Int(secondaryUsed))%"
                }
                
                let p5hReset: String
                if primaryUsed <= 0.0 {
                    p5hReset = "配额充足 · 100% 剩余未消耗"
                } else if priResetSec > 0 {
                    let hours = priResetSec / 3600
                    let mins = (priResetSec % 3600) / 60
                    if hours > 0 {
                        p5hReset = "将于 \(hours) 小时 \(mins) 分钟后完全刷新"
                    } else {
                        p5hReset = "将于 \(max(1, mins)) 分钟后完全刷新"
                    }
                } else {
                    p5hReset = "周期配额已使用 \(Int(primaryUsed))%"
                }
                
                let codexModelName = self.getCodexModelDisplayName()
                self.codexProfile.categories = [
                    ModelCategoryQuota(
                        categoryName: codexModelName,
                        windows: [
                            RollingWindowQuota(windowLabel: "5h", percent: primaryRem, resetText: p5hReset, isExhausted: isExhausted),
                            RollingWindowQuota(windowLabel: "7d", percent: secondaryRem, resetText: p7dReset, isExhausted: isExhausted)
                        ]
                    )
                ]
                self.onActiveAIChanged?()
                self.syncActiveStatusSourceIfNeeded()
                
                // Write back fresh cache to ~/.config/codex/usage.json
                var cacheDict: [String: Any] = [
                    "model": codexModelName,
                    "status": isExhausted ? "已无额度" : "Active",
                    "is_exhausted": isExhausted,
                    "7d_percent": secondaryRem,
                    "7d_reset": p7dReset,
                    "5h_percent": primaryRem,
                    "5h_reset": p5hReset
                ]
                if primaryRem < 0 { cacheDict["5h_percent"] = nil; cacheDict["5h_reset"] = nil }
                if secondaryRem < 0 { cacheDict["7d_percent"] = nil; cacheDict["7d_reset"] = nil }
                if let cData = try? JSONSerialization.data(withJSONObject: cacheDict, options: [.prettyPrinted]) {
                    let cPath = NSHomeDirectory() + "/.config/codex/usage.json"
                    try? cData.write(to: URL(fileURLWithPath: cPath))
                }
            }
        }
        task.resume()
    }
    
    // MARK: - Live Anthropic Claude Code OAuth Usage Quota
    func fetchClaudeLiveQuota(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastClaudeFetchAt) < 60.0 {
            return
        }
        lastClaudeFetchAt = now
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            guard let creds = self.readClaudeOAuthCredentials() else {
                DispatchQueue.main.async {
                    self.syncActiveStatusSourceIfNeeded()
                }
                return
            }
            
            let emailHint = self.readClaudeAccountEmail()
            
            guard let url = URL(string: "https://api.anthropic.com/api/oauth/usage") else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8.0
            req.setValue("Bearer \(creds.accessToken)", forHTTPHeaderField: "Authorization")
            req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("Pulse/1.5", forHTTPHeaderField: "User-Agent")
            
            let task = URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
                guard let self = self,
                      error == nil,
                      let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode),
                      let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return
                }
                
                let fiveHour = json["five_hour"] as? [String: Any]
                let sevenDay = json["seven_day"] as? [String: Any]
                
                let u5 = (fiveHour?["utilization"] as? Double) ?? -1.0
                let u7 = (sevenDay?["utilization"] as? Double) ?? -1.0
                
                let rem5 = u5 >= 0 ? max(0.0, min(100.0, round(100.0 - u5))) : -1.0
                let rem7 = u7 >= 0 ? max(0.0, min(100.0, round(100.0 - u7))) : -1.0
                
                let r5Text = self.formatISOResetCountdown(fiveHour?["resets_at"] as? String, usedPct: u5)
                let r7Text = self.formatISOResetCountdown(sevenDay?["resets_at"] as? String, usedPct: u7)
                let exhausted = (rem5 >= 0 && rem5 <= 0) || (rem7 >= 0 && rem7 <= 0)
                
                DispatchQueue.main.async {
                    self.isClaudeExhausted = exhausted
                    self.claude5hStr = quotaString(rem5)
                    self.claude7dStr = quotaString(rem7)
                    self.claudeCapsuleText = exhausted
                        ? "Claude · 额度已用尽"
                        : "Claude · 5h: \(self.claude5hStr) · 7d: \(self.claude7dStr)"
                    
                    self.claudeProfile.isActive = true
                    if let em = emailHint, !em.isEmpty {
                        self.claudeProfile.accountEmail = em
                    } else if self.claudeProfile.accountEmail.contains("未") {
                        self.claudeProfile.accountEmail = "Claude Code OAuth"
                    }
                    let planLabel = creds.subscriptionType?.capitalized ?? "Pro / Max"
                    self.claudeProfile.accountType = "Claude \(planLabel) · 本机实时配额"
                    self.claudeProfile.categories = [
                        ModelCategoryQuota(
                            categoryName: "Claude Code 全模型配额",
                            windows: [
                                RollingWindowQuota(windowLabel: "5h", percent: rem5, resetText: r5Text, isExhausted: rem5 >= 0 && rem5 <= 0),
                                RollingWindowQuota(windowLabel: "7d", percent: rem7, resetText: r7Text, isExhausted: rem7 >= 0 && rem7 <= 0)
                            ]
                        )
                    ]
                    let fmt = DateFormatter()
                    fmt.dateFormat = "HH:mm"
                    self.claudeProfile.lastRefreshed = fmt.string(from: Date())
                    self.onActiveAIChanged?()
                    self.syncActiveStatusSourceIfNeeded()
                }
            }
            task.resume()
        }
    }
    
    private func readClaudeOAuthCredentials() -> (accessToken: String, subscriptionType: String?)? {
        // 1. Try ~/.claude/.credentials.json first (no Keychain prompt)
        let filePath = NSHomeDirectory() + "/.claude/.credentials.json"
        if let data = FileManager.default.contents(atPath: filePath),
           let parsed = parseClaudeOAuthJSON(data) {
            return parsed
        }
        // 2. Fallback to macOS Keychain ("Claude Code-credentials")
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data {
            return parseClaudeOAuthJSON(data)
        }
        return nil
    }
    
    private func parseClaudeOAuthJSON(_ data: Data) -> (accessToken: String, subscriptionType: String?)? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = json["claudeAiOauth"] as? [String: Any],
              let token = oauth["accessToken"] as? String, !token.isEmpty else {
            return nil
        }
        return (token, oauth["subscriptionType"] as? String)
    }
    
    private func readClaudeAccountEmail() -> String? {
        let path = NSHomeDirectory() + "/.claude.json"
        guard let data = FileManager.default.contents(atPath: path),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let acct = json["oauthAccount"] as? [String: Any] else {
            return nil
        }
        let email = acct["emailAddress"] as? String ?? ""
        let name = acct["displayName"] as? String ?? ""
        if !name.isEmpty && !email.isEmpty { return "\(name) (\(email))" }
        return email.isEmpty ? nil : email
    }
    
    private func formatISOResetCountdown(_ iso: String?, usedPct: Double) -> String {
        if usedPct >= 0 && usedPct <= 0.1 {
            return "配额充足 · 100% 剩余未消耗"
        }
        guard let iso = iso, !iso.isEmpty else {
            return usedPct >= 0 ? "周期配额已使用 \(Int(usedPct))%" : "重置时间未知"
        }
        let isoFmt = ISO8601DateFormatter()
        isoFmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = isoFmt.date(from: iso)
        if date == nil {
            isoFmt.formatOptions = [.withInternetDateTime]
            date = isoFmt.date(from: iso)
        }
        guard let target = date else { return "重置时间未知" }
        let sec = Int(target.timeIntervalSinceNow)
        if sec <= 0 { return "即将刷新" }
        let days = sec / 86400
        let hours = (sec % 86400) / 3600
        let mins = (sec % 3600) / 60
        if days > 0 { return "将于 \(days) 天 \(hours) 小时后完全刷新" }
        if hours > 0 { return "将于 \(hours) 小时 \(mins) 分钟后完全刷新" }
        return "将于 \(max(1, mins)) 分钟后完全刷新"
    }
    
    // MARK: - Live Cursor Monthly Quota (Auto-Scan state.vscdb -> api2.cursor.sh / cursor.com)
    func fetchCursorLiveQuota(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastCursorFetchAt) < 60.0 {
            return
        }
        lastCursorFetchAt = now
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let home = NSHomeDirectory()
            let candidatePaths = [
                home + "/Library/Application Support/Grok Build/User/globalStorage/state.vscdb",
                home + "/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
            ]
            guard let dbPath = candidatePaths.first(where: { FileManager.default.fileExists(atPath: $0) }) else { return }
            
            var db: OpaquePointer?
            guard sqlite3_open_v2(dbPath, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK, let handle = db else {
                return
            }
            defer { sqlite3_close(handle) }
            
            func readKey(_ key: String) -> String? {
                let sql = "SELECT value FROM ItemTable WHERE key = ? LIMIT 1"
                var stmt: OpaquePointer?
                guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else { return nil }
                defer { sqlite3_finalize(stmt) }
                sqlite3_bind_text(stmt, 1, (key as NSString).utf8String, -1, nil)
                if sqlite3_step(stmt) == SQLITE_ROW, let cStr = sqlite3_column_text(stmt, 0) {
                    return String(cString: cStr)
                }
                return nil
            }
            
            let token = readKey("cursorAuth/accessToken")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let email = readKey("cursorAuth/cachedEmail")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let plan = readKey("cursorAuth/stripeMembershipType")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Pro"
            
            guard !token.isEmpty else {
                DispatchQueue.main.async {
                    self.cursorProfile.isActive = false
                    self.cursorProfile.accountEmail = "未登录 Grok Build 账户"
                    self.cursorProfile.accountType = ActiveAISource.cursor.isDetectedOnMachine ? "已检测到 Grok Build · 待登录" : "未检测到 Grok Build"
                    self.cursorProfile.categories = []
                    self.syncActiveStatusSourceIfNeeded()
                }
                return
            }
            
            // Extract userId (sub) from JWT payload if available
            var userId = ""
            let jwtParts = token.split(separator: ".")
            if jwtParts.count >= 2 {
                var b64 = String(jwtParts[1])
                while b64.count % 4 != 0 { b64.append("=") }
                b64 = b64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
                if let pData = Data(base64Encoded: b64),
                   let claims = try? JSONSerialization.jsonObject(with: pData) as? [String: Any],
                   let sub = claims["sub"] as? String {
                    userId = sub.components(separatedBy: "|").last ?? sub
                }
            }
            
            let urlStr = userId.isEmpty ? "https://cursor.com/api/usage" : "https://cursor.com/api/usage?user=\(userId)"
            guard let url = URL(string: urlStr) else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8.0
            if !userId.isEmpty {
                req.setValue("WorkosCursorSessionToken=\(userId)%3A%3A\(token)", forHTTPHeaderField: "Cookie")
            }
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            
            let task = URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
                guard let self = self,
                      error == nil,
                      let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode),
                      let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return
                }
                
                // Cursor returns {"gpt-4": {"numRequests": X, "maxRequestUsage": Y}, "startOfMonth": "..."}
                let primaryBucket = (json["gpt-4"] as? [String: Any]) ?? (json["gpt-4o"] as? [String: Any])
                let used = (primaryBucket?["numRequests"] as? Double) ?? 0.0
                let maxReq = (primaryBucket?["maxRequestUsage"] as? Double) ?? 500.0
                let remPct = maxReq > 0 ? max(0.0, min(100.0, round((1.0 - used / maxReq) * 100.0))) : 100.0
                let exhausted = remPct <= 0.0
                let resetText = "已用 \(Int(used)) / \(Int(maxReq)) 次快速请求"
                
                DispatchQueue.main.async {
                    self.isCursorExhausted = exhausted
                    self.cursor30dStr = quotaString(remPct)
                    self.cursorCapsuleText = exhausted ? "Grok Build · 额度已用尽" : "Grok Build · 月度: \(self.cursor30dStr)"
                    self.cursorProfile.isActive = true
                    self.cursorProfile.accountEmail = email.isEmpty ? "Grok Build 账户" : email
                    self.cursorProfile.accountType = "Grok Build \(plan.capitalized) · 月度配额"
                    self.cursorProfile.categories = [
                        ModelCategoryQuota(
                            categoryName: "Grok Build Premium Requests",
                            windows: [
                                RollingWindowQuota(windowLabel: "30d", percent: remPct, resetText: resetText, isExhausted: exhausted)
                            ]
                        )
                    ]
                    let fmt = DateFormatter()
                    fmt.dateFormat = "HH:mm"
                    self.cursorProfile.lastRefreshed = fmt.string(from: Date())
                    self.onActiveAIChanged?()
                    self.syncActiveStatusSourceIfNeeded()
                }
            }
            task.resume()
        }
    }
    
    // MARK: - Live GitHub Copilot Monthly Premium Quota (Auto-Scan ~/.config/github-copilot)
    func fetchCopilotLiveQuota(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastCopilotFetchAt) < 60.0 {
            return
        }
        lastCopilotFetchAt = now
        
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            guard let creds = self.readCopilotOAuthToken() else {
                DispatchQueue.main.async {
                    self.copilotProfile.isActive = false
                    self.copilotProfile.categories = []
                    self.syncActiveStatusSourceIfNeeded()
                }
                return
            }
            
            guard let url = URL(string: "https://api.github.com/copilot_internal/user") else { return }
            var req = URLRequest(url: url)
            req.httpMethod = "GET"
            req.timeoutInterval = 8.0
            req.setValue("token \(creds.token)", forHTTPHeaderField: "Authorization")
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("vscode/1.96.0", forHTTPHeaderField: "Editor-Version")
            req.setValue("copilot-chat/0.24.0", forHTTPHeaderField: "Editor-Plugin-Version")
            
            let task = URLSession.shared.dataTask(with: req) { [weak self] data, response, error in
                guard let self = self,
                      error == nil,
                      let http = response as? HTTPURLResponse,
                      (200..<300).contains(http.statusCode),
                      let data = data,
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                    return
                }
                
                let plan = (json["copilot_plan"] as? String) ?? "Pro"
                let resetDate = (json["quota_reset_date"] as? String) ?? ""
                let snapshots = json["quota_snapshots"] as? [String: Any]
                let premium = (snapshots?["premium_interactions"] as? [String: Any]) ?? (snapshots?["chat"] as? [String: Any])
                
                let remPct: Double
                if let pctRem = premium?["percent_remaining"] as? Double {
                    remPct = max(0.0, min(100.0, round(pctRem)))
                } else {
                    remPct = 100.0
                }
                let exhausted = remPct <= 0.0
                let resetText = resetDate.isEmpty ? "月度高级请求配额" : "重置日期 \(resetDate.prefix(10))"
                
                DispatchQueue.main.async {
                    self.isCopilotExhausted = exhausted
                    self.copilot30dStr = quotaString(remPct)
                    self.copilotCapsuleText = exhausted ? "Copilot · 额度已用尽" : "Copilot · 月度: \(self.copilot30dStr)"
                    self.copilotProfile.isActive = true
                    self.copilotProfile.accountEmail = creds.user.isEmpty ? "GitHub Copilot" : creds.user
                    self.copilotProfile.accountType = "GitHub Copilot \(plan.capitalized) · 月度配额"
                    self.copilotProfile.categories = [
                        ModelCategoryQuota(
                            categoryName: "Copilot Premium Requests",
                            windows: [
                                RollingWindowQuota(windowLabel: "30d", percent: remPct, resetText: resetText, isExhausted: exhausted)
                            ]
                        )
                    ]
                    let fmt = DateFormatter()
                    fmt.dateFormat = "HH:mm"
                    self.copilotProfile.lastRefreshed = fmt.string(from: Date())
                    self.onActiveAIChanged?()
                    self.syncActiveStatusSourceIfNeeded()
                }
            }
            task.resume()
        }
    }
    
    private func readCopilotOAuthToken() -> (token: String, user: String)? {
        let home = NSHomeDirectory()
        for path in [home + "/.config/github-copilot/hosts.json", home + "/.config/github-copilot/apps.json"] {
            guard let data = FileManager.default.contents(atPath: path),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }
            for (_, val) in json {
                if let entry = val as? [String: Any],
                   let token = entry["oauth_token"] as? String, !token.isEmpty {
                    let user = (entry["user"] as? String) ?? ""
                    return (token, user)
                }
            }
        }
        return nil
    }
}

func quotaString(_ percent: Double) -> String {
    (0...100).contains(percent) ? String(Int(percent)) + "%" : "—"
}
