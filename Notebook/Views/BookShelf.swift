import AppKit
import ImageIO
import SwiftUI

struct SpineColors: Equatable, Sendable {
    var base: UInt32
    var ink: UInt32
    var band: UInt32

    static func from(_ data: Data) -> SpineColors? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 90
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 255, count: width * height * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard isDrawn else { return nil }

        var sums: [Int: (count: Int, red: Int, green: Int, blue: Int)] = [:]
        for index in stride(from: 0, to: pixels.count, by: 4) {
            let red = Int(pixels[index]), green = Int(pixels[index + 1]), blue = Int(pixels[index + 2])
            let key = (red >> 5) << 6 | (green >> 5) << 3 | blue >> 5
            let old = sums[key] ?? (0, 0, 0, 0)
            sums[key] = (old.count + 1, old.red + red, old.green + green, old.blue + blue)
        }
        let found = sums.sorted { ($0.value.count, $0.key) > ($1.value.count, $1.key) }.map { _, sum in
            (count: sum.count, color: UInt32(sum.red / sum.count) << 16 | UInt32(sum.green / sum.count) << 8 | UInt32(sum.blue / sum.count))
        }
        guard let base = found.first?.color else { return nil }
        let plain: UInt32 = contrast(0xFFFFFF, base) >= contrast(0x14172A, base) ? 0xFFFFFF : 0x14172A
        func best(_ minimum: Double, vivid: Bool) -> UInt32? {
            found
                .filter { $0.count * 400 > width * height && contrast($0.color, base) >= minimum && (!vivid || chroma($0.color) > 0.15) }
                .max { Double($0.count) * (0.02 + chroma($0.color)) < Double($1.count) * (0.02 + chroma($1.color)) }?.color
        }
        let band = best(4.5, vivid: true) ?? best(2.5, vivid: false) ?? plain
        return SpineColors(base: base, ink: contrast(band, base) >= 4.5 ? band : plain, band: band)
    }

    static func contrast(_ first: UInt32, _ second: UInt32) -> Double {
        let values = [luminance(first), luminance(second)].sorted()
        return (values[1] + 0.05) / (values[0] + 0.05)
    }

    private static func channels(_ color: UInt32) -> [Double] {
        [16, 8, 0].map { Double((color >> UInt32($0)) & 0xFF) / 255 }
    }

    private static func chroma(_ color: UInt32) -> Double {
        let values = channels(color)
        return (values.max() ?? 0) - (values.min() ?? 0)
    }

    private static func luminance(_ color: UInt32) -> Double {
        let linear = channels(color).map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return linear[0] * 0.2126 + linear[1] * 0.7152 + linear[2] * 0.0722
    }
}

enum Shelving {
    static let gap: CGFloat = 3
    static let inset: CGFloat = 20
    static let ornament: CGFloat = 130

    static func size(_ book: Book, tallest: CGFloat) -> CGSize {
        let value = book.id.uuidString.unicodeScalars.reduce(UInt32(7)) { ($0 &* 31) &+ $1.value } &* 2_654_435_761
        let height = (tallest * (0.82 + CGFloat((value >> 8) % 10) * 0.02)).rounded()
        let lines = min(3, max(1, (CGFloat(book.title.count) * 8 / (height - 58)).rounded(.up)))
        return CGSize(width: max(36 + CGFloat((value >> 20) % 5) * 3, lines * 17 + 14), height: height)
    }

    static func rows(_ books: [Book], width: CGFloat, tallest: CGFloat) -> [[Book]] {
        var rows: [[Book]] = []
        var used: CGFloat = 0
        for book in books {
            let needed = size(book, tallest: tallest).width + gap
            let limit = width - inset * 2 - (rows.count <= 2 ? ornament : 0)
            if rows.isEmpty || used + needed > limit {
                rows.append([])
                used = 0
            }
            rows[rows.count - 1].append(book)
            used += needed
        }
        return rows
    }
}

struct Shelf: View {
    enum Ornament { case none, globe, plant }

    let books: [Book]
    let height: CGFloat
    let tallest: CGFloat
    var taken: UUID?
    var ornament = Ornament.none
    var hint = ""
    let pick: (Book) -> Void
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 0) {
            Lamp().padding(.top, 2)
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: Shelving.gap) {
                ForEach(books) { book in
                    let size = Shelving.size(book, tallest: tallest)
                    if book.id == taken {
                        Button { app.openBook = book.id } label: {
                            Color.clear.frame(width: size.width, height: size.height).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .focusable(false)
                        .accessibilityHidden(true)
                    } else {
                        Spine(book: book, size: size) { pick(book) }
                    }
                }
                if !hint.isEmpty {
                    Text(hint).font(Theme.body(16)).foregroundStyle(Theme.muted).padding(.leading, 8).padding(.bottom, 22)
                }
                Spacer(minLength: 0)
                switch ornament {
                case .globe: Globe().padding(.trailing, 14)
                case .plant: Plant().padding(.trailing, 14)
                case .none: EmptyView()
                }
            }
            .padding(.horizontal, Shelving.inset)
            Board()
        }
        .frame(height: height)
        .background(Glow(strength: 0.27))
    }
}

struct Spine: View {
    let book: Book
    let size: CGSize
    let action: () -> Void
    @Environment(AppModel.self) private var app
    @Environment(NotebookStore.self) private var store
    @State private var fromCover: SpineColors?
    @State private var isHovered = false

    private static var cache: [URL: SpineColors] = [:]

    var body: some View {
        let colors = fromCover ?? DrawnCover.spine(seed: book.id.uuidString)
        let shape = UnevenRoundedRectangle(topLeadingRadius: 4, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 4)
        Button(action: action) {
            ZStack {
                Color(hex: colors.base)
                VStack(spacing: 0) {
                    Color(hex: colors.band).frame(height: 3).padding(.top, 12)
                    Spacer(minLength: 0)
                    Color(hex: colors.band).frame(height: 9).padding(.bottom, 12)
                }
                LinearGradient(stops: [
                    .init(color: .black.opacity(0.28), location: 0),
                    .init(color: .white.opacity(0.16), location: 0.28),
                    .init(color: .white.opacity(0), location: 0.6),
                    .init(color: .black.opacity(0.24), location: 1)
                ], startPoint: .leading, endPoint: .trailing)
                Text(book.title)
                    .font(Theme.display(15))
                    .lineSpacing(-2)
                    .lineLimit(3)
                    .minimumScaleFactor(0.65)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(hex: colors.ink))
                    .frame(width: size.height - 50, height: size.width - 6)
                    .rotationEffect(.degrees(-90))
                    .frame(width: size.width, height: size.height - 50)
                    .offset(y: -3)
            }
            .frame(width: size.width, height: size.height)
            .clipShape(shape)
            .background(alignment: .top) {
                if book.isReading {
                    Theme.band.frame(width: 9, height: 22).offset(y: -9)
                }
            }
            .shadow(color: .black.opacity(0.4), radius: 3, x: 2, y: 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .offset(y: isHovered ? -8 : 0)
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .onHover { isHovered = $0 }
        .help(book.author.isEmpty ? book.title : "\(book.title), \(book.author)")
        .accessibilityLabel("\(book.title), \(book.author), \(book.isReading ? "lese ich gerade" : "gelesen"), \(book.countText)")
        .contextMenu {
            Button("Öffnen") { app.openBook = book.id }
            Button("Buch bearbeiten …") { app.editor = BookEditorTarget(book: book) }
        }
        .task(id: store.coverURL(book)) { await load() }
    }

    private func load() async {
        guard let url = store.coverURL(book) else {
            fromCover = nil
            return
        }
        if let cached = Self.cache[url] {
            fromCover = cached
            return
        }
        let colors = await Task.detached { (try? Data(contentsOf: url)).flatMap(SpineColors.from) }.value
        guard !Task.isCancelled else { return }
        fromCover = colors
        if let colors { Self.cache[url] = colors }
    }
}

struct Board: View {
    var body: some View {
        VStack(spacing: 0) {
            Color(hex: 0xE9CFA6).frame(height: 4)
            Color(hex: 0xB98D55).frame(height: 10)
        }
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.5), radius: 7, y: 8)
        .accessibilityHidden(true)
    }
}

struct Lamp: View {
    var body: some View {
        ZStack(alignment: .top) {
            Color(hex: 0xDB9F1C).frame(width: 6, height: 12)
            Capsule().fill(Theme.band).frame(width: 104, height: 11).padding(.top, 10)
            Capsule().fill(Color(hex: 0xFFF3D1)).frame(width: 88, height: 4).padding(.top, 18)
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}

struct Glow: View {
    let strength: Double

    var body: some View {
        EllipticalGradient(stops: [
            .init(color: Color(hex: 0xFFD682, opacity: strength), location: 0),
            .init(color: Color(hex: 0xFFC85A, opacity: strength / 3), location: 0.56),
            .init(color: Color(hex: 0xFFC85A, opacity: 0), location: 1)
        ], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct Globe: View {
    var body: some View {
        ZStack(alignment: .topLeading) {
            DrawnShape(data: "M 44 98 L 52 98 L 52 124 L 44 124 Z M 22 124 L 74 124 L 74 136 L 22 136 Z", box: CGSize(width: 104, height: 136)).fill(Theme.band)
            DrawnShape(data: "O 48 50 38", box: CGSize(width: 104, height: 136)).fill(Color(hex: 0x8FB7D9))
            DrawnShape(data: "M 24 30 C 36 20 52 26 50 38 C 46 50 34 44 30 54 C 22 52 18 40 24 30 Z M 56 52 C 68 46 80 54 78 64 C 72 78 60 80 56 70 C 52 64 50 56 56 52 Z", box: CGSize(width: 104, height: 136)).fill(Color(hex: 0x5B9A78))
            Circle().trim(from: 0, to: 0.524)
                .stroke(Theme.band, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-52))
                .frame(width: 98, height: 98)
                .offset(x: -1, y: 1)
        }
        .frame(width: 104, height: 136, alignment: .topLeading)
        .accessibilityHidden(true)
    }
}

struct Plant: View {
    private let box = CGSize(width: 116, height: 150)

    var body: some View {
        ZStack {
            DrawnShape(data: "M 58 104 C 52 70 30 58 14 56 C 18 80 34 98 58 104 Z M 58 104 C 56 58 70 30 86 12 C 96 44 84 84 58 104 Z", box: box).fill(Color(hex: 0x3F7A5E))
            DrawnShape(data: "M 58 104 C 60 62 44 36 32 18 C 22 46 34 84 58 104 Z M 58 104 C 66 74 86 60 104 60 C 100 84 82 100 58 104 Z", box: box).fill(Color(hex: 0x5B9A78))
            DrawnShape(data: "M 32 100 L 84 100 L 78 150 L 38 150 Z", box: box).fill(Theme.band)
            DrawnShape(data: "M 29 98 L 87 98 L 87 110 L 29 110 Z", box: box).fill(Color(hex: 0xDB9F1C))
        }
        .frame(width: 100, height: 130)
        .accessibilityHidden(true)
    }
}
