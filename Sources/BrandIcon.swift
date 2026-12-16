import SwiftUI

enum BrandArt {
    static let assets = [
        "Claude": "claude",
        "DeepSeek": "deepseek",
        "Cursor": "cursor",
        "GitHub Copilot": "githubcopilot",
        "Gemini CLI": "geminicli",
        "Grok": "grok",
        "ChatGPT": "openai",
        "Gemini": "gemini",
        "Kimi": "kimi",
        "通义千问": "qwen",
        "豆包": "doubao",
        "腾讯元宝": "yuanbao",
        "文心一言": "wenxin",
        "智谱清言": "chatglm",
        "Perplexity": "perplexity",
        "Microsoft Copilot": "copilot",
        "Poe": "poe",
        "NotebookLM": "notebooklm",
        "Windsurf": "windsurf",
        "TRAE": "trae",
        "Kiro": "kiro",
        "Amazon Q Developer": "aws",
        "Cline": "cline",
        "OpenCode": "opencode",
        "Replit": "replit",
        "Augment Code": "augment",
        "bun": "bun",
        "Qoder": "qoder",
        "OpenAI API": "openai",
        "Google AI Studio": "aistudio",
        "Moonshot API": "moonshot",
        "智谱开放平台": "zhipu",
        "MiniMax": "minimax",
        "阿里云百炼": "bailian",
        "火山方舟": "volcengine",
        "腾讯混元": "hunyuan",
        "百度千帆": "baiducloud",
        "硅基流动": "siliconcloud",
        "OpenRouter": "openrouter",
        "Mistral AI": "mistral",
        "Groq": "groq",
        "Together AI": "together",
        "Hugging Face": "huggingface",
        "Midjourney": "midjourney",
        "Adobe Firefly": "adobefirefly",
        "可灵 AI": "kling",
        "即梦 AI": "jimeng",
        "Runway": "runway",
        "Suno": "suno",
        "ElevenLabs": "elevenlabs",
    ]
    private static let cache = NSCache<NSString,NSImage>()
    static func image(_ name:String) -> NSImage? {
        if let hit = cache.object(forKey:name as NSString) { return hit }
        let image: NSImage?
        if ["Antigravity","Codex"].contains(name) {
            image = AIStatusBarView.loadResourceImage(named:name)
        } else if let id = assets[name] {
            let file = (Bundle.main.resourceURL ?? URL(fileURLWithPath:"Resources")).appendingPathComponent("Brands/" + id + ".png")
            image = NSImage(contentsOf:file) ?? NSImage(contentsOfFile:"Resources/Brands/" + id + ".png")
        } else { return nil }
        if let image { cache.setObject(image,forKey:name as NSString) }
        return image
    }
}

struct BrandIcon: View {
    let name:String
    let size:CGFloat
    var body: some View {
        if let icon = BrandArt.image(name) {
            Image(nsImage:icon).resizable().scaledToFit().frame(width:size,height:size).accessibilityHidden(true)
        }
    }
}
