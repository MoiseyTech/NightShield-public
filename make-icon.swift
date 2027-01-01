// Draws AppIcon.icns from code. Run through build-icon.sh, which adds the shapes of the logo from NightShield.swift.
struct IconView: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 186, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.23, green: 0.16, blue: 0.21), Color(red: 0.08, green: 0.05, blue: 0.08)],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 824, height: 824)
            ZStack {
                SettingSun()
                    .fill(LinearGradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.54), Color(red: 0.93, green: 0.44, blue: 0.23)],
                                         startPoint: UnitPoint(x: 0.3, y: 0.25), endPoint: UnitPoint(x: 0.65, y: 0.6)))
                Horizon(lines: 0..<1)
                    .stroke(Color(red: 1.0, green: 0.94, blue: 0.84), style: StrokeStyle(lineWidth: 44, lineCap: .round))
                Horizon(lines: 1..<3)
                    .stroke(Color(red: 0.94, green: 0.54, blue: 0.28), style: StrokeStyle(lineWidth: 44, lineCap: .round))
            }
            .frame(width: 680, height: 680)
            .offset(y: -68)
        }
        .frame(width: 1024, height: 1024)
    }
}

@main struct MakeIcon {
    @MainActor static func main() throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1])
        for points in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: IconView())
                renderer.scale = CGFloat(points * scale) / 1024
                let png = NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
                try png.write(to: folder.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
            }
        }
    }
}
