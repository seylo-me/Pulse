import AppKit
import CoreText

if let url = Bundle.main.url(forResource:"PulseDotMatrix-Regular",withExtension:"ttf") {
    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
}

// Entry point
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
