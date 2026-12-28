import AppKit
import SwiftUI

struct CoverView: View {
    let book: Book
    var titleSize: CGFloat = 19
    @Environment(NotebookStore.self) private var store
    @State private var image: NSImage?

    private static let cache = NSCache<NSURL, NSImage>()

    var body: some View {
        Color.clear
            .aspectRatio(2 / 3, contentMode: .fit)
            .overlay {
                if let image {
                    Image(nsImage: image).resizable().scaledToFill()
                } else {
                    DrawnCover(title: book.title, seed: book.id.uuidString, titleSize: titleSize)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
            .shadow(color: .black.opacity(0.3), radius: 9, y: 9)
            .task(id: store.coverURL(book)) { await load() }
            .accessibilityHidden(true)
    }

    private func load() async {
        guard let url = store.coverURL(book) else {
            image = nil
            return
        }
        if let cached = Self.cache.object(forKey: url as NSURL) {
            image = cached
            return
        }
        let data = await Task.detached { try? Data(contentsOf: url) }.value
        guard !Task.isCancelled else { return }
        image = data.flatMap(NSImage.init(data:))
        if let image { Self.cache.setObject(image, forKey: url as NSURL) }
    }
}

struct DrawnCover: View {
    let title: String
    let seed: String
    let titleSize: CGFloat

    private struct Look {
        let base: UInt32
        let ink: UInt32
        let shapes: [(UInt32, String)]
    }

    private static let looks: [Look] = [
        Look(base: 0x0E4A5A, ink: 0xFFFFFF, shapes: [(0xF1F5F2, "O 146 118 26"), (0x3D8C97, "M 0 190 C 40 150 80 220 126 184 S 180 170 200 176 L 200 300 L 0 300 Z"), (0x08303B, "M 0 236 C 40 200 90 260 140 230 S 180 220 200 222 L 200 300 L 0 300 Z")]),
        Look(base: 0xEF8A3C, ink: 0x3A1604, shapes: [(0xFFE3B0, "O 100 150 46"), (0xB8451C, "M 0 214 C 60 180 90 250 200 200 L 200 300 L 0 300 Z"), (0x7A2810, "M 0 262 C 70 226 110 290 200 250 L 200 300 L 0 300 Z")]),
        Look(base: 0xB7C3D6, ink: 0x17213A, shapes: [(0x7F90AE, "M 34 96 L 166 96 L 166 300 L 34 300 Z"), (0x40517A, "M 58 134 L 142 134 L 142 300 L 58 300 Z"), (0x17213A, "M 80 172 L 120 172 L 120 300 L 80 300 Z")]),
        Look(base: 0x2B1D4F, ink: 0xF0E6FF, shapes: [(0x8C6BE0, "M 100 92 L 184 190 L 100 288 L 16 190 Z"), (0x2B1D4F, "M 100 122 L 158 190 L 100 258 L 42 190 Z"), (0xF0E6FF, "M 100 152 L 132 190 L 100 228 L 68 190 Z")]),
        Look(base: 0xCFDD5B, ink: 0x1F2B16, shapes: [(0x1F2B16, "O 100 200 66"), (0xCFDD5B, "O 100 200 44"), (0x1F2B16, "O 100 200 20")]),
        Look(base: 0xF4B9C6, ink: 0x5A1230, shapes: [(0xD8456B, "O 100 198 70"), (0x5A1230, "M 30 198 L 170 198 L 170 300 L 30 300 Z"), (0xFFF1F3, "O 100 198 18")])
    ]

    static func spine(seed: String) -> SpineColors {
        let look = look(seed)
        return SpineColors(base: look.base, ink: look.ink, band: look.shapes[1].0 == look.base ? look.ink : look.shapes[1].0)
    }

    private static func look(_ seed: String) -> Look {
        let value = seed.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value }
        return looks[Int(((value &* 2_654_435_761) >> 16) % UInt32(looks.count))]
    }

    var body: some View {
        let look = Self.look(seed)
        ZStack(alignment: .topLeading) {
            Color(hex: look.base)
            ForEach(look.shapes.indices, id: \.self) { index in
                DrawnShape(data: look.shapes[index].1).fill(Color(hex: look.shapes[index].0))
            }
            GeometryReader { geometry in
                Text(title)
                    .font(Theme.display(titleSize))
                    .lineSpacing(-2)
                    .minimumScaleFactor(0.4)
                    .lineLimit(4)
                    .foregroundStyle(Color(hex: look.ink))
                    .frame(maxWidth: .infinity, maxHeight: geometry.size.height * 0.25, alignment: .topLeading)
                    .padding(EdgeInsets(top: 14, leading: 15, bottom: 0, trailing: 10))
            }
        }
    }
}

struct DrawnShape: Shape {
    let data: String
    var box = CGSize(width: 200, height: 300)

    func path(in rect: CGRect) -> Path {
        parse().applying(CGAffineTransform(scaleX: rect.width / box.width, y: rect.height / box.height))
    }

    private func parse() -> Path {
        let parts = data.split(separator: " ")
        var path = Path()
        var index = 0
        var control = CGPoint.zero
        func number() -> CGFloat {
            index += 1
            return CGFloat(Double(parts[index - 1]) ?? 0)
        }
        func point() -> CGPoint {
            let x = number()
            return CGPoint(x: x, y: number())
        }
        while index < parts.count {
            let command = parts[index]
            index += 1
            switch command {
            case "M": path.move(to: point())
            case "L": path.addLine(to: point())
            case "O":
                let center = point()
                let radius = number()
                path.addEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            case "C":
                let first = point()
                control = point()
                path.addCurve(to: point(), control1: first, control2: control)
            case "S":
                let current = path.currentPoint ?? .zero
                let first = CGPoint(x: current.x * 2 - control.x, y: current.y * 2 - control.y)
                control = point()
                path.addCurve(to: point(), control1: first, control2: control)
            default: path.closeSubpath()
            }
        }
        return path
    }
}
