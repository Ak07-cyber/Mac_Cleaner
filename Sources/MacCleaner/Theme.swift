import SwiftUI

// MARK: - Bawa "warm brutalism" palette (from bawa-rewards/app/globals.css)

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}

enum NB {
    static let ink = Color(hex: 0x111111)
    static let white = Color(hex: 0xFFFFFF)
    static let offwhite = Color(hex: 0xF2EFE5)
    static let cream = Color(hex: 0xF0E4CB)
    static let creamHover = Color(hex: 0xE7D7B4)
    static let pink = Color(hex: 0xF8C1E1)
    static let red = Color(hex: 0xED1C24)
    static let redInk = Color(hex: 0xD3181F)
    static let redTint = Color(hex: 0xFFE0E1)
    static let green = Color(hex: 0x2F9E54)
    static let greenTint = Color(hex: 0xD9F2E2)
    static let brown = Color(hex: 0x755540)
    static let muted = Color(hex: 0x5A5248)

    static let radius: CGFloat = 14
    static let border: CGFloat = 3
    static let shadow: CGFloat = 5
}

// MARK: - Typography

extension Font {
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black, design: .rounded)
    }
    static func heavy(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded)
    }
    static func mono(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - Neo card

struct NeoCard: ViewModifier {
    var fill: Color = NB.white
    var shadow: Color = NB.ink
    var radius: CGFloat = NB.radius
    var shadowOffset: CGFloat = NB.shadow

    func body(content: Content) -> some View {
        content
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(shadow)
                        .offset(x: shadowOffset, y: shadowOffset)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(fill)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(NB.ink, lineWidth: NB.border)
                }
            )
            .padding(.trailing, shadowOffset)
            .padding(.bottom, shadowOffset)
    }
}

extension View {
    func neoCard(_ fill: Color = NB.white, shadow: Color = NB.ink, radius: CGFloat = NB.radius, offset: CGFloat = NB.shadow) -> some View {
        modifier(NeoCard(fill: fill, shadow: shadow, radius: radius, shadowOffset: offset))
    }
}

// MARK: - Neo button

struct NeoButtonStyle: ButtonStyle {
    var fill: Color = NB.cream
    var textColor: Color = NB.ink
    var big: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(big ? .heavy(16) : .heavy(13))
            .foregroundStyle(textColor)
            .padding(.horizontal, big ? 22 : 14)
            .padding(.vertical, big ? 12 : 8)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(NB.ink)
                        .offset(x: pressed ? 0 : 4, y: pressed ? 0 : 4)
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(fill)
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(NB.ink, lineWidth: 2.5)
                }
            )
            .offset(x: pressed ? 4 : 0, y: pressed ? 4 : 0)
            .padding(.trailing, 4)
            .padding(.bottom, 4)
            .animation(.easeOut(duration: 0.08), value: pressed)
    }
}

// MARK: - Mono tag ("uppercase mono micro-label")

struct NeoTag: View {
    let text: String
    var fill: Color = NB.cream
    var textColor: Color = NB.ink

    var body: some View {
        Text(text.uppercased())
            .font(.mono(9.5))
            .tracking(1.2)
            .foregroundStyle(textColor)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(NB.ink, lineWidth: 1.5)
            )
    }
}

// MARK: - Checkbox (chunky)

struct NeoCheckbox: View {
    let isOn: Bool
    let disabled: Bool
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(disabled ? NB.offwhite : (isOn ? NB.green : NB.white))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(disabled ? NB.muted.opacity(0.5) : NB.ink, lineWidth: 2.5)
            if isOn {
                Image(systemName: "checkmark")
                    .font(.system(size: 12, weight: .black))
                    .foregroundStyle(NB.white)
            }
            if disabled {
                Image(systemName: "lock.fill")
                    .font(.system(size: 10, weight: .black))
                    .foregroundStyle(NB.muted)
            }
        }
        .frame(width: 22, height: 22)
    }
}

// MARK: - Byte formatting

let byteFormatter: ByteCountFormatter = {
    let f = ByteCountFormatter()
    f.countStyle = .file
    return f
}()

func fmtBytes(_ n: Int64) -> String {
    if n <= 0 { return "0 MB" }
    return byteFormatter.string(fromByteCount: n)
}
