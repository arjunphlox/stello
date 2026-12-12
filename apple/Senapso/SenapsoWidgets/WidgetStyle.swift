import CoreText
import SwiftUI
import WidgetKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The app's look in a widget: Karst (never bold), the sand greys, liquid glass labels.
enum WidgetStyle {
    private static var registered = false

    static func registerFonts() {
        guard !registered else { return }
        registered = true
        for url in Bundle.main.urls(forResourcesWithExtension: "otf", subdirectory: nil) ?? [] {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

    static func font(_ size: CGFloat, medium: Bool = false) -> Font {
        .custom(medium ? "Karst-Medium" : "Karst-Regular", size: size)
    }

    static func background(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0x19 / 255, green: 0x19 / 255, blue: 0x18 / 255)
            : Color(red: 0xf9 / 255, green: 0xf9 / 255, blue: 0xf8 / 255)
    }
    static func tile(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0x2a / 255, green: 0x2a / 255, blue: 0x28 / 255)
            : Color(red: 0xe9 / 255, green: 0xe8 / 255, blue: 0xe6 / 255)
    }
    static func text(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0xee / 255, green: 0xee / 255, blue: 0xec / 255)
            : Color(red: 0x21 / 255, green: 0x20 / 255, blue: 0x1c / 255)
    }
    static func secondary(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(red: 0xb5 / 255, green: 0xb3 / 255, blue: 0xad / 255)
            : Color(red: 0x63 / 255, green: 0x63 / 255, blue: 0x5e / 255)
    }

    static func image(_ name: String?) -> Image? {
        guard let name, let url = WidgetCache.thumbURL(name) else { return nil }
        #if os(macOS)
        guard let ns = NSImage(contentsOf: url) else { return nil }
        return Image(nsImage: ns)
        #else
        guard let ui = UIImage(contentsOfFile: url.path) else { return nil }
        return Image(uiImage: ui)
        #endif
    }
}

/// A cover filling its box, or a plain tile with the title when there's no picture.
struct WidgetCover: View {
    let thumb: String?
    let title: String
    var radius: CGFloat = 12
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Group {
            if let image = WidgetStyle.image(thumb) {
                image
                    .resizable()
                    .widgetAccentedRenderingMode(.accentedDesaturated)
                    .scaledToFill()
            } else {
                ZStack(alignment: .topLeading) {
                    WidgetStyle.tile(scheme)
                    Text(title)
                        .font(WidgetStyle.font(13))
                        .foregroundStyle(WidgetStyle.text(scheme))
                        .lineLimit(4)
                        .padding(10)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// A small liquid glass label, like the app's pills.
struct GlassLabel: View {
    let text: String
    var size: CGFloat = 11
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(WidgetStyle.font(size, medium: true))
            .foregroundStyle(WidgetStyle.text(scheme))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .glassEffect(.regular, in: .capsule)
    }
}

/// A line of plain text for empty states.
struct WidgetNote: View {
    let text: String
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Text(text)
            .font(WidgetStyle.font(13))
            .foregroundStyle(WidgetStyle.secondary(scheme))
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }
}
