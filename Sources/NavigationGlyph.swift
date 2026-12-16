import SwiftUI

// kubai-icons line weight 2. License in Resources/Kubai-LICENSE.txt.
struct NavigationGlyph: View {
    let module: DetailModule
    let hover: Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private static func layer(_ path: String,_ solid:Bool) -> NSImage {
        let style = solid ? "fill='black'" : "fill='none' stroke='black' stroke-width='2' stroke-linecap='round' stroke-linejoin='round'"
        let svg = "<svg xmlns='http://www.w3.org/2000/svg' width='48' height='48' viewBox='0 0 24 24'><path \(style) d='\(path)'/></svg>"
        let img = NSImage(data:Data(svg.utf8)) ?? NSImage(size:.zero)
        img.isTemplate = true
        return img
    }
    private static let icons:[[NSImage]] = [
[layer("M3 10.4C3 8.171 3 6.757 3.879 5.879C4.757 5 6.171 5 8.4 5L15.6 5C17.829 5 19.243 5 20.121 5.879C21 6.757 21 8.171 21 10.4L21 13.6C21 15.829 21 17.243 20.121 18.121C19.243 19 17.829 19 15.6 19L8.4 19C6.171 19 4.757 19 3.879 18.121C3 17.243 3 15.829 3 13.6Z",false),
layer("M12 6L12 18",false),
layer("M4 15L12 15",false),
layer("M12 9L20 9",false)],
[layer("M9 4L9 6M9 20L9 18M4 9L6 9M20 9L18 9M15 4L15 6M15 20L15 18M4 15L6 15M20 15L18 15",false),
layer("M6 10.5C6 8.643 6 7.464 6.732 6.732C7.464 6 8.643 6 10.5 6L13.5 6C15.357 6 16.536 6 17.268 6.732C18 7.464 18 8.643 18 10.5L18 13.5C18 15.357 18 16.536 17.268 17.268C16.536 18 15.357 18 13.5 18L10.5 18C8.643 18 7.464 18 6.732 17.268C6 16.536 6 15.357 6 13.5Z",false),
layer("M10 10.9C10 10.528 10 10.293 10.146 10.146C10.293 10 10.528 10 10.9 10L13.1 10C13.472 10 13.707 10 13.854 10.146C14 10.293 14 10.528 14 10.9L14 13.1C14 13.472 14 13.707 13.854 13.854C13.707 14 13.472 14 13.1 14L10.9 14C10.528 14 10.293 14 10.146 13.854C10 13.707 10 13.472 10 13.1Z",false)],
[layer("M10.24 19.85A1.76 1.76 0 1 1 13.76 19.85A1.76 1.76 0 1 1 10.24 19.85Z",true),
layer("M8.86 15.831A5.1 5.1 0 0 1 15.14 15.831",false),
layer("M5.843 11.97A10 10 0 0 1 18.157 11.97",false),
layer("M2.827 8.109A14.9 14.9 0 0 1 21.173 8.109",false)],
[layer("M9.441 8.114C10.084 5.831 10.319 5 11 5C11.681 5 11.916 5.831 12.559 8.114L13.154 10.224C13.211 10.424 13.25 10.565 13.343 10.657C13.435 10.75 13.576 10.789 13.776 10.846L15.886 11.441C18.169 12.084 19 12.319 19 13C19 13.681 18.169 13.916 15.886 14.559L13.776 15.154C13.576 15.211 13.435 15.25 13.343 15.343C13.25 15.435 13.211 15.576 13.154 15.776L12.559 17.886C11.916 20.169 11.681 21 11 21C10.319 21 10.084 20.169 9.441 17.886L8.846 15.776C8.789 15.576 8.75 15.435 8.657 15.343C8.565 15.25 8.424 15.211 8.224 15.154L6.114 14.559C3.831 13.916 3 13.681 3 13C3 12.319 3.831 12.084 6.114 11.441L8.224 10.846C8.424 10.789 8.565 10.75 8.657 10.657C8.75 10.565 8.789 10.424 8.846 10.224Z",false),
layer("M18.396 3.148C18.646 2.314 18.739 2 19 2C19.261 2 19.354 2.314 19.604 3.148L19.835 3.923C19.858 4 19.875 4.054 19.91 4.09C19.946 4.125 20 4.142 20.077 4.165L20.852 4.396C21.686 4.646 22 4.739 22 5C22 5.261 21.686 5.354 20.852 5.604L20.077 5.835C20 5.858 19.946 5.875 19.91 5.91C19.875 5.946 19.858 6 19.835 6.077L19.604 6.852C19.354 7.686 19.261 8 19 8C18.739 8 18.646 7.686 18.396 6.852L18.165 6.077C18.142 6 18.125 5.946 18.09 5.91C18.054 5.875 18 5.858 17.923 5.835L17.148 5.604C16.314 5.354 16 5.261 16 5C16 4.739 16.314 4.646 17.148 4.396L17.923 4.165C18 4.142 18.054 4.125 18.09 4.09C18.125 4.054 18.142 4 18.165 3.923Z",true)],
[layer("M3 10.4C3 8.171 3 6.757 3.879 5.879C4.757 5 6.171 5 8.4 5L15.6 5C17.829 5 19.243 5 20.121 5.879C21 6.757 21 8.171 21 10.4L21 13.6C21 15.829 21 17.243 20.121 18.121C19.243 19 17.829 19 15.6 19L8.4 19C6.171 19 4.757 19 3.879 18.121C3 17.243 3 15.829 3 13.6Z",false),
layer("M12 6L12 18",false),
layer("M4 12L20 12",false)]
    ]
    var body: some View {
        let idx = DetailModule.allCases.firstIndex(of:module) ?? 5
        let active = hover && !reduced
        ZStack {
            if idx < Self.icons.count {
                ForEach(Self.icons[idx].indices,id: \.self) { i in
                    Image(nsImage:Self.icons[idx][i]).renderingMode(.template).resizable()
                    .scaleEffect(active ? scale(i) : 1)
                    .offset(y:active && idx == 0 && i >= 2 ? (i == 2 ? -2 : 2) : 0)
                    .opacity(active && idx == 2 && i > 1 ? 0.4 : 1)
                }
            } else { Image(systemName:module.icon) }
        }.frame(width:17,height:17).animation(.easeInOut(duration:0.2),value:active)
    }
    func scale(_ i:Int)->CGFloat {
        switch module {
        case .hardware: return i == 2 ? 1.16 : 1
        case .aiQuota: return i == 0 ? 0.82 : 1.3
        case .services: return i == 0 ? 1 : 0.65
        default: return 1
        }
    }
}
