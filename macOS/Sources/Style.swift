import SwiftUI

// MainWindow.ApplyTheme, App.xaml and EnergySlider.cs from VERO 1.0.
extension Color {
    init(rgb: Int) {
        self.init(.sRGB, red: Double((rgb >> 16) & 255) / 255,
                  green: Double((rgb >> 8) & 255) / 255, blue: Double(rgb & 255) / 255)
    }
}

struct Palette {
    let scheme: ColorScheme
    init(_ scheme: ColorScheme) { self.scheme = scheme }
    func pair(_ a: Int, _ b: Int) -> Color { Color(rgb: scheme == .light ? a : b) }
    var app: Color { pair(0xF7F7F8, 0x111214) }
    var sidebar: Color { pair(0xF5F5F6, 0x15171A) }
    var card: Color { pair(0xFFFFFF, 0x1B1D21) }
    var preview: Color { pair(0xE4E4E5, 0x090A0C) }
    var previewBorder: Color { pair(0xDCDCDD, 0x2E3238) }
    var text: Color { pair(0x111315, 0xF2F3F5) }
    var muted: Color { pair(0x60646C, 0xA5ABB5) }
    var border: Color { pair(0xDEDEE1, 0x30343A) }
    var control: Color { pair(0xF3F3F4, 0x25282D) }
    var hover: Color { pair(0xE8E8EA, 0x30343A) }
    var inverse: Color { pair(0xFFFFFF, 0x111315) }
    var green: Color { pair(0x48D870, 0x4ADB76) }
    var success: Color { pair(0xEAF7EE, 0x173522) }
    var successText: Color { pair(0x156C34, 0x80D69C) }
    var outline: Color { scheme == .light ? Color(rgb: 0x808287).opacity(0.4) : .white.opacity(0.44) }
    var gradient: [Color] {
        [pair(0xBFC0C6, 0x4C4D52), pair(0xCACBD1, 0x56575D), pair(0xC2C3C9, 0x4E4F55)]
    }
}

extension View {
    func panel(_ p: Palette, _ radius: CGFloat = 16) -> some View {
        background(p.card, in: RoundedRectangle(cornerRadius: radius, style: .circular))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .circular).strokeBorder(p.border))
    }
}

struct VButton: ButtonStyle {
    @Environment(\.isEnabled) var enabled
    @Environment(\.colorScheme) var scheme
    var selected = false
    var height: CGFloat = 36
    var width: CGFloat? = nil
    var pointSize: CGFloat = 14
    var stretch = false
    func makeBody(configuration: Configuration) -> some View {
        let p = Palette(scheme)
        configuration.label.font(.system(size: pointSize, weight: .semibold))
            .padding(.horizontal, width == nil ? 14 : 0)
            .frame(width: width, height: height).frame(maxWidth: stretch ? .infinity : nil)
            .foregroundColor(!enabled ? p.muted : selected ? p.inverse : p.text)
            .background(!enabled ? p.hover : selected ? p.text : p.control, in: RoundedRectangle(cornerRadius: 10))
            .opacity(configuration.isPressed ? 0.68 : 1)
    }
}

struct Field<Value: Hashable>: View {
    @Environment(\.colorScheme) var scheme
    let title: String
    @Binding var selection: Value
    let choices: [Value]
    let label: (Value) -> String
    var body: some View {
        let p = Palette(scheme)
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 13, weight: .semibold))
            Menu {
                ForEach(choices, id: \.self) { choice in
                    Button { selection = choice } label: {
                        if choice == selection { Label(label(choice), systemImage: "checkmark") }
                        else { Text(label(choice)) }
                    }
                }
            } label: {
                HStack {
                    Text(label(selection)).lineLimit(1)
                    Spacer(minLength: 2)
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .medium))
                        .foregroundColor(p.muted).frame(width: 34)
                }.padding(.leading, 12).frame(height: 42)
                    .background(p.control, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(p.border))
                    .contentShape(Rectangle())
            }.menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(title)
        }
    }
}

struct Track: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var enabled
    @Binding var value: Double
    let maximum: Double
    var energy = false
    @State private var dark = 0.0
    @State private var spark = 0.0
    @State private var last = Date()
    private static let particles: [(Double,Double,Double,Int)] = [
        (30,8,4,176),(37,17,3,128),(44,9,2,168),(56,16,5,216),(64,7,3,184),(71,19,2,168),
        (82,13,3.5,192),(93,7,5,226),(101,18,3,176),(114,9,5,226),(122,19,2,168),(130,8,3,184),
        (141,13,4,208),(152,7,2,176),(163,18,3.5,196),(175,9,5,226),(184,19,3,176),(198,12,3.5,192),
        (210,7,5,216),(218,18,2,176),(233,10,4,208),(245,18,3,176),(258,8,3.5,186),(273,16,5,216)
    ]
    private static let sparks: [(Double,Double,Double,Int)] = [(17,11,5,230),(116,19,2,217),(214,12,4,223),(266,7,2,204)]

    var body: some View {
        let p = Palette(scheme)
        let fraction = min(1, max(0, value / maximum))
        GeometryReader { geo in
            let width = max(1, geo.size.width - 20)
            let x = fraction * width
            ZStack(alignment: .leading) {
                if energy {
                    Capsule().fill(LinearGradient(colors: p.gradient, startPoint: .leading, endPoint: .trailing))
                        .frame(width: x + 20, height: 20)
                    TimelineView(.animation(minimumInterval: 1/60, paused: !enabled || fraction == 0)) { tick in
                        Canvas { ctx, size in
                            for shine in [false, true] {
                                for (origin, y, d, a) in shine ? Self.sparks : Self.particles {
                                    let black = !shine && origin < 40
                                    let alpha = black || shine ? a : min(230, a + 24)
                                    let color = (black ? Color(rgb: 0x16171B) : .white).opacity(Double(alpha) / 255)
                                    let left = origin - (shine ? spark : dark)
                                    for px in [left - 280, left, left + 280] where px <= x + 10 && px + d >= 0 {
                                        ctx.fill(Path(ellipseIn: CGRect(x: px, y: y-2, width: d, height: d)), with: .color(color))
                                    }
                                }
                            }
                        }.onChange(of: tick.date) { now in
                            let dt = max(0, min(0.05, now.timeIntervalSince(last))) * fraction
                            dark = (dark + 78 * dt).truncatingRemainder(dividingBy: 280)
                            spark = (spark + 108 * dt).truncatingRemainder(dividingBy: 280)
                            last = now
                        }
                    }.frame(width: x + 20, height: 20).clipShape(Capsule())
                    Capsule().stroke(p.outline).frame(height: 20)
                    Circle().fill(.white).overlay(Circle().strokeBorder(Color(rgb: 0x77787D), lineWidth: 2))
                        .frame(width: 20, height: 20).offset(x: x)
                } else {
                    Capsule().fill(p.border).frame(height: 10)
                    Capsule().fill(p.text).frame(width: x + 10, height: 10)
                    Circle().fill(p.text).overlay(Circle().strokeBorder(p.card, lineWidth: 3))
                        .frame(width: 20, height: 20).offset(x: x)
                }
            }.frame(height: geo.size.height).contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged {
                    value = min(maximum, max(0, ($0.location.x - 10) / width * maximum))
                })
        }.frame(height: energy ? 32 : 28)
            .accessibilityElement().accessibilityValue("\(Int(value.rounded()))")
            .accessibilityAdjustableAction { direction in
                value = max(0, min(maximum, value + (direction == .increment ? 1 : -1)))
            }
    }
}
