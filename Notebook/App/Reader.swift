import AVFoundation
import Observation

struct ReadItem: Identifiable, Equatable {
    let id: UUID
    let text: String
}

@Observable
@MainActor
final class Reader: NSObject {
    struct Piece: Equatable {
        let item: Int
        let text: String
    }

    static let speeds = [0.8, 0.9, 1, 1.15, 1.3, 1.5]

    let model = SpeechModel(.voices)
    var voice = UserDefaults.standard.object(forKey: "stimme") as? Int ?? 5 {
        didSet {
            UserDefaults.standard.set(voice, forKey: "stimme")
            if voice != oldValue { restart() }
        }
    }
    var speed = UserDefaults.standard.object(forKey: "tempo") as? Double ?? 1 {
        didSet {
            UserDefaults.standard.set(speed, forKey: "tempo")
            if speed != oldValue { restart() }
        }
    }
    var title = ""
    var items: [ReadItem] = []
    var position = 0
    var isPaused = false
    var isPreparing = false
    var errorText: String?
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var ending: CheckedContinuation<Void, Never>?

    var isActive: Bool { !items.isEmpty }
    var current: UUID? { items.indices.contains(position) ? items[position].id : nil }

    func play(_ items: [ReadItem], title: String, from id: UUID? = nil) {
        let items = items.filter { !Self.spoken($0.text).isEmpty }
        guard !items.isEmpty else { return }
        halt()
        self.items = items
        self.title = title
        position = items.firstIndex { $0.id == id } ?? 0
        isPaused = false
        run()
    }

    func preview(_ voice: Voice) {
        self.voice = voice.id
        play([ReadItem(id: UUID(), text: "Hallo, ich bin \(voice.name). So klinge ich, wenn ich dir deine Notizen vorlese.")], title: voice.name)
    }

    func togglePause() {
        guard isActive else { return }
        isPaused.toggle()
        if isPaused { player?.pause() } else { player?.play() }
    }

    func skip(_ step: Int) {
        guard items.indices.contains(position + step) else { return }
        halt()
        position += step
        isPaused = false
        run()
    }

    func stop() {
        halt()
        items = []
        position = 0
        isPaused = false
        errorText = nil
    }

    private func restart() {
        guard isActive, errorText == nil else { return }
        halt()
        run()
    }

    private func halt() {
        work?.cancel()
        work = nil
        player?.stop()
        player = nil
        ending?.resume()
        ending = nil
        isPreparing = false
    }

    private func run() {
        errorText = nil
        isPreparing = true
        work = Task { await follow() }
    }

    private func follow() async {
        model.start(onAnyNetwork: true)
        while !Task.isCancelled, model.isLoading { try? await Task.sleep(for: .milliseconds(200)) }
        guard !Task.isCancelled else { return }
        guard let folder = model.installed else { return fail("Die Stimmen konnten nicht geladen werden. Dafür brauchst du einmalig Internet.") }
        let pieces = Self.pieces(items, from: position)
        let voice = voice
        let speed = speed
        func sound(_ index: Int) -> Task<Data?, Never>? {
            guard pieces.indices.contains(index) else { return nil }
            return Task { await Speaker.shared.wave(pieces[index].text, voice: voice, speed: speed, folder: folder) }
        }
        var next = sound(0)
        for index in pieces.indices {
            let data = await next?.value
            guard !Task.isCancelled else { return }
            guard let data, let player = try? AVAudioPlayer(data: data) else { return fail("Das Vorlesen hat nicht geklappt.") }
            isPreparing = false
            position = pieces[index].item
            next = sound(index + 1)
            await listen(to: player)
            guard !Task.isCancelled else { return }
            let isNewItem = pieces.indices.contains(index + 1) && pieces[index + 1].item != pieces[index].item
            try? await Task.sleep(for: .milliseconds(isNewItem ? 550 : 120))
            guard !Task.isCancelled else { return }
        }
        stop()
    }

    private func listen(to player: AVAudioPlayer) async {
        self.player = player
        player.delegate = self
        await withCheckedContinuation { continuation in
            ending = continuation
            if !isPaused, !player.play() { finished() }
        }
    }

    private func finished() {
        ending?.resume()
        ending = nil
    }

    private func fail(_ text: String) {
        isPreparing = false
        errorText = text
    }

    nonisolated static func pieces(_ items: [ReadItem], from start: Int = 0) -> [Piece] {
        items.indices.dropFirst(start).flatMap { index in
            spoken(items[index].text).components(separatedBy: "\n").filter { !$0.isEmpty }
                .flatMap { Transcriber.pieces($0, limit: 220) }.map { Piece(item: index, text: $0) }
        }
    }

    nonisolated static func spoken(_ text: String) -> String {
        text.replacingOccurrences(of: #"(\d+),(\d{2}) ?€"#, with: "$1 Euro $2", options: .regularExpression)
            .replacingOccurrences(of: "€", with: " Euro")
            .components(separatedBy: .newlines)
            .map { line in
                let line = line.replacingOccurrences(of: #"^\s*([-*•#>]+\s+)+"#, with: "", options: .regularExpression)
                    .filter { !$0.unicodeScalars.contains { $0.properties.isEmojiPresentation } }
                    .trimmingCharacters(in: .whitespaces)
                guard line.contains(where: { $0.isLetter || $0.isNumber }) else { return "" }
                return line.last?.isPunctuation == true ? line : line + "."
            }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}

extension Reader: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        let finishedPlayer = ObjectIdentifier(player)
        Task { @MainActor in
            if let current = self.player, ObjectIdentifier(current) == finishedPlayer { finished() }
        }
    }
}
