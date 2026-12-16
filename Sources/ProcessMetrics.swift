import AppKit
import SwiftUI
import Darwin

struct AppIdentity: Hashable {
    let pid: pid_t
    let launched: Date
    let bundle: URL
    init?(_ app: NSRunningApplication) {
        guard app.activationPolicy == .regular, !app.isTerminated,
              let url = app.bundleURL, let date = app.launchDate else { return nil }
        pid = app.processIdentifier; launched = date; bundle = url
    }
    var live: NSRunningApplication? {
        guard let app = NSRunningApplication(processIdentifier: pid), AppIdentity(app) == self else { return nil }
        return app
    }
    var canQuit: Bool {
        guard let app = live, pid != getpid(), let id = app.bundleIdentifier else { return false }
        return !bundle.path.hasPrefix("/System/") && !["com.apple.finder","com.apple.dock","com.apple.loginwindow","com.apple.systemuiserver"].contains(id)
    }
}

struct ResourceProcessItem: Identifiable {
    let id: String
    let name: String
    let target: AppIdentity?
    let pids: [pid_t]
    let valueText: String
    let ratio: Double
    let executable: String
}

final class ProcessSampler {
    private struct Sample {
        let start: UInt64
        let time: UInt64
    }
    private struct Entry {
        var name: String
        let executable: String
        var owner: AppIdentity?
        var pids: [pid_t] = []
        var cpu = 0.0
        var rss = 0.0
    }
    private var previous = [pid_t: Sample]()
    private var lastTick: UInt64 = 0
    // Called only on the serial process monitor queue. Both clocks use Mach ticks.
    func sample(apps: [AppIdentity:String]) -> ([ResourceProcessItem],[ResourceProcessItem]) {
        let now = mach_absolute_time()
        let capacity = max(2048,Int(proc_listallpids(nil,0)) + 512)
        var ids = [pid_t](repeating:0,count:capacity)
        let count = Int(proc_listallpids(&ids, Int32(capacity * MemoryLayout<pid_t>.stride)))
        guard count > 0 else { return ([],[]) }
        let byPid = Dictionary(apps.keys.map { ($0.pid,$0) },uniquingKeysWith:{x,_ in x})
        let byPath = Dictionary(grouping: apps.keys,by: { $0.bundle.path })
        var next = [pid_t:Sample](), groups = [String:Entry]()
        let size = Int32(MemoryLayout<proc_taskallinfo>.size)
        for pid in ids.prefix(count) where pid > 0 {
            var info = proc_taskallinfo()
            guard proc_pidinfo(pid,PROC_PIDTASKALLINFO,0,&info,size) == size else { continue }
            let ti = info.ptinfo, bi = info.pbsd
            let sample = Sample(start: bi.pbi_start_tvsec * 1_000_000 + bi.pbi_start_tvusec, time: ti.pti_total_user + ti.pti_total_system)
            next[pid] = sample
            var cpu = 0.0
            if let old = previous[pid], old.start == sample.start, sample.time >= old.time, now > lastTick {
                cpu = 100 * Double(sample.time - old.time) / Double(now - lastTick) / Double(max(1, ProcessInfo.processInfo.activeProcessorCount))
            }
            var buf = [CChar](repeating:0,count:4096)
            let ok = proc_pidpath(pid,&buf,4096) > 0
            let path = ok ? String(cString:buf) : ""
            var owner = byPid[pid]
            if owner == nil, let end = path.range(of: ".app/") {
                let parent = String(path[..<end.lowerBound]) + ".app"
                if let matches = byPath[parent], matches.count == 1 { owner = matches.first }
            }
            var name = (path as NSString).lastPathComponent
            if name.isEmpty && proc_name(pid,&buf,4096) > 0 { name = String(cString:buf) }
            if let app = owner { name = apps[app] ?? name }
            guard !name.isEmpty else { continue }
            let key = owner.map { "app:\($0.pid):\($0.launched.timeIntervalSince1970)" } ?? "task:\(pid):\(sample.start)"
            var e = groups[key] ?? Entry(name:name,executable:path,owner:owner)
            e.pids.append(pid); e.cpu += cpu; e.rss += Double(ti.pti_resident_size)
            groups[key] = e
        }
        previous = next; lastTick = now
        func rows(cpu: Bool) -> [ResourceProcessItem] {
            func metric(_ e: Entry) -> Double { cpu ? e.cpu : e.rss }
            let sorted = groups.filter { metric($0.value) > 0 }.sorted {
                let l = metric($0.value), r = metric($1.value)
                return l == r ? $0.key < $1.key : l > r
            }
            let peak = max(0.001,sorted.first.map { metric($0.value) } ?? 0)
            return sorted.map { id,e in
                let gb = e.rss/1073741824
                let text = cpu ? String(format:"%.1f%%",e.cpu) : (gb >= 0.5 ? String(format:"%.2f GB",gb) : String(format:"%.0f MB",gb*1024))
                return ResourceProcessItem(id:id,name:e.name,target:e.owner,pids:e.pids,valueText:text,ratio:metric(e)/peak,executable:e.executable)
            }
        }
        return (rows(cpu:true),rows(cpu:false))
    }
}

enum ProcessMenu {
    static func showDetails(_ item: ResourceProcessItem) {
        let alert = NSAlert()
        alert.messageText = item.name
        alert.informativeText = "进程数 " + String(item.pids.count) + "  ·  " + item.valueText + "\nPID " + item.pids.sorted().map(String.init).joined(separator:", ") + "\n" + (item.target?.bundle.path ?? "系统或独立进程，仅供查看")
        alert.runModal()
    }
    static func quit(_ item: ResourceProcessItem, force: Bool) {
        guard let target = item.target, target.canQuit else { NSSound.beep(); return }
        if force {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = "强制退出 \(item.name)？"
            alert.informativeText = "未保存的更改将会丢失。"
            alert.addButton(withTitle:"取消")
            alert.addButton(withTitle:"强制退出").hasDestructiveAction = true
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        guard target.canQuit, let app = target.live else { NSSound.beep(); return }
        if !(force ? app.forceTerminate() : app.terminate()) {
            let alert = NSAlert(); alert.messageText = "未能退出 " + item.name; alert.runModal()
        }
    }
    @ViewBuilder static func actions(_ item: ResourceProcessItem) -> some View {
        Button("查看进程详情") { showDetails(item) }
        if item.target?.canQuit == true {
            Divider()
            Button("退出 " + item.name) { quit(item,force:false) }
            Button("强制退出…",role:.destructive) { quit(item,force:true) }
        }
    }
}

// Display-only associations. Never use these paths or aliases to select a quit target.
enum ProcessArtwork {
    private static let cache = NSCache<NSString,NSImage>()
    static func native(name: String, executable: String) -> NSImage? {
        let key = name.lowercased()
        let path: String
        if key == "figma_agent" || key == "figma" {
            path = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.figma.Desktop")?.path ?? "/Applications/Figma+EX.app"
        } else if key == "siri" {
            path = "/System/Applications/Siri.app"
        } else if let range = executable.range(of:".app/") {
            path = String(executable[..<range.lowerBound]) + ".app"
        } else { return nil }
        if let hit = cache.object(forKey:path as NSString) { return hit }
        guard FileManager.default.fileExists(atPath:path) else { return nil }
        let image = NSWorkspace.shared.icon(forFile:path)
        cache.setObject(image,forKey:path as NSString)
        return image
    }

    static func badge(_ name:String) -> (String,Color) {
        let key = name.lowercased()
        switch key {
        case "replayd","screencapture","screencaptureui": return ("record.circle.fill",.pink)
        case "cfprefsd","systemsettings": return ("gearshape.fill",.gray)
        case "distnoted","usernoted","notificationcenter": return ("bell.fill",.orange)
        case "bun","node","deno","zsh","bash","python","python3","swift","git","ruby","sh": return ("terminal.fill",.mint)
        case "figma_agent","figma": return ("paintbrush.fill",.purple)
        case "siri","assistantd": return ("waveform",.purple)
        case "windowserver": return ("display",.blue)
        case "mds","mdworker","mds_stores","mdworker_shared": return ("magnifyingglass",.cyan)
        default: break
        }
        if key.contains("widget") { return ("square.grid.2x2.fill",.indigo) }
        if key.contains("audio") { return ("speaker.wave.2.fill",.purple) }
        if key.contains("cloud") { return ("cloud.fill",.cyan) }
        if key.contains("network") || key.contains("wifi") { return ("network",.blue) }
        if key.contains("security") || key.contains("trust") { return ("lock.fill",.green) }
        if key.contains("helper") || key.contains("agent") { return ("puzzlepiece.fill",.teal) }
        if key.hasSuffix("d") || key.contains("service") { return ("gearshape.2.fill",.gray) }
        return ("cpu.fill",.gray)
    }
}

struct ProcessIcon: View {
    private let name: String
    private let executable: String
    private let native: NSImage?
    private let fallback: String?
    init(item:ResourceProcessItem) {
        name = item.name
        executable = item.executable
        native = item.target?.live?.icon
        fallback = nil
    }
    init(traffic:ProcessItem) {
        name = traffic.name
        var path = ""
        if let pid = traffic.pids.first, traffic.pids.count == 1 {
            var buffer = [CChar](repeating:0,count:4096)
            if proc_pidpath(pid,&buffer,4096) > 0 { path = String(cString:buffer) }
        }
        executable = path
        native = traffic.pids.sorted().compactMap { NSRunningApplication(processIdentifier:$0)?.icon }.first
        fallback = ["app","gearshape"].contains(traffic.iconSystemName) ? nil : traffic.iconSystemName
    }
    var body: some View {
        if let icon = ProcessArtwork.native(name:name, executable:executable) ?? native ?? BrandArt.image(name) {
            Image(nsImage:icon).resizable().scaledToFit()
        } else {
            let (symbol,tint) = ProcessArtwork.badge(name)
            GeometryReader { geo in
                let side = min(geo.size.width,geo.size.height)
                ZStack {
                    RoundedRectangle(cornerRadius:side*0.24).fill(tint.opacity(0.22))
                    Image(systemName:fallback ?? symbol).font(.system(size:side*0.62,weight:.medium))
                        .foregroundColor(tint == .gray ? Color.white.opacity(0.8) : tint)
                }
            }
        }
    }
}

struct ProcessColumn: View {
    let items: [ResourceProcessItem]
    let tint: Color
    @State private var order: [String]?
    private var rows: [ResourceProcessItem] {
        guard let order else { return items }
        let latest = Dictionary(uniqueKeysWithValues:items.map { ($0.id,$0) })
        return order.compactMap { latest[$0] }
    }
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 1) {
                ForEach(rows) { item in
                    HStack(spacing: 8) {
                        ProcessIcon(item:item).frame(width:19,height:19)
                        Text(item.name).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength:2)
                        Text(item.valueText).foregroundColor(tint).fixedSize()
                        Menu { ProcessMenu.actions(item) } label: { Image(systemName:"ellipsis") }
                            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }
                    .font(.sfMono(11)).padding(.horizontal,8).frame(height:35)
                    .background(alignment:.bottomLeading) {
                        GeometryReader { geo in
                            Capsule().fill(tint.opacity(0.55)).frame(width:geo.size.width*item.ratio,height:2)
                        }.frame(height:2)
                    }.contentShape(Rectangle()).help(item.name).contextMenu { ProcessMenu.actions(item) }
                }
            }.padding(.trailing,8)
        }.frame(height:288).onHover { inside in order = inside ? items.map(\.id) : nil }
    }
}
