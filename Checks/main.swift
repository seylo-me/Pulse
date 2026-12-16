import SwiftUI
import CoreText
precondition(UsageBand(0) == .normal && UsageBand(50) == .normal)
precondition(UsageBand(50.1) == .warning && UsageBand(79.9) == .warning)
precondition(UsageBand(80) == .critical && UsageBand(100) == .critical)
precondition("192.0.2.12".maskedIP == "192.***.***.12")
precondition(!"2001:db8::1".maskedIP.contains("db8"))
precondition(quotaString(-1) == "—" && quotaString(0) == "0%" && quotaString(100) == "100%")
var profile = AIProfileQuota(brandName:"Test",accountEmail:"",accountType:"",isActive:true,lastRefreshed:"",categories:[])
profile.categories = [ModelCategoryQuota(categoryName:"Test",windows:[-1.0,0,20,100,101].map { RollingWindowQuota(windowLabel:"5h",percent:$0,resetText:"",isExhausted:false) })]
precondition(profile.categories.first?.windows.map(\.percent) == [0,20,100])
let sampler = ProcessSampler()
let first = sampler.sample(apps:[:])
precondition(first.0.isEmpty && !first.1.isEmpty)
Thread.sleep(forTimeInterval:0.35)
let next = sampler.sample(apps:[:])
for rows in [next.0,next.1] {
    precondition(!rows.isEmpty && Set(rows.map(\.id)).count == rows.count)
    precondition(zip(rows,rows.dropFirst()).allSatisfy { $0.ratio >= $1.ratio })
}
precondition(next.1.first(where:{$0.pids.contains(getpid())})?.target == nil)
let url = URL(fileURLWithPath:"Resources/PulseDotMatrix-Regular.ttf")
let font = CGFont(CGDataProvider(url:url as CFURL)!)!
print("PASS",font.postScriptName!,next.0.count,next.1.count)
