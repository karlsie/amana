import AVFoundation
import MediaPlayer
import UIKit

/// Plays one block: the spoken greeting, then the ayah queue, stopping at the block's time cap.
/// Runs natively so it keeps going with the screen locked and shows on the lock screen.
final class Player: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Player()

    private struct Track { let url: URL; let title: String }

    private let player = AVQueuePlayer()
    private nonisolated(unsafe) let speech = AVSpeechSynthesizer()
    private var tracks: [Track] = []
    private var index = 0
    private var queuedThrough = -1
    private var itemIndex: [ObjectIdentifier: Int] = [:]
    private var cap = 0.0
    private var elapsed = 0.0
    private var fadeOut = false
    private var album = ""
    private var artist = ""
    private var greeting = false
    private var phrasesLeft = 0
    private var greetingTail = 1.2
    private var active = false
    private var finished = false
    private var finishMessage: String?
    private var loadFailed = false
    private var generation = 0
    private var tick: Timer?
    private var currentItemObservation: NSKeyValueObservation?

    private var isPlaying: Bool { !greeting && player.timeControlStatus != .paused }

    private override init() {
        super.init()
        speech.delegate = self
        player.actionAtItemEnd = .advance
        currentItemObservation = player.observe(\.currentItem) { [weak self] _, _ in
            DispatchQueue.main.async { self?.currentItemChanged() }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted(_:)),
                                               name: AVAudioSession.interruptionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(cameToForeground),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
        setUpRemoteCommands()
    }

    // MARK: commands from the page

    func play(_ body: [String: Any]) {
        reset()
        generation += 1
        tracks = (body["tracks"] as? [[String: Any]] ?? []).compactMap { t in
            guard let s = t["url"] as? String, let url = URL(string: s) else { return nil }
            return Track(url: url, title: t["title"] as? String ?? "")
        }
        cap = (body["cap"] as? NSNumber)?.doubleValue ?? 1800
        fadeOut = body["fadeOut"] as? Bool ?? false
        album = body["album"] as? String ?? ""
        artist = body["artist"] as? String ?? ""
        active = true

        activateSession()
        startTick()
        if let g = body["greeting"] as? [String: Any], let text = g["text"] as? String, !text.isEmpty {
            speakGreeting(text, settings: g)
        } else {
            startQueue(fadeIn: false)
        }
        updateNowPlaying()
        sendState()
    }

    func control(_ action: String) {
        guard active, !finished else { return }
        switch action {
        case "toggle":
            if greeting { skipGreeting() } else if isPlaying { player.pause() } else { resume() }
        case "play":
            if greeting { skipGreeting() } else { resume() }
        case "pause":
            if greeting { skipGreeting() }
            player.pause()
        case "next":
            if greeting { skipGreeting() } else if index < tracks.count - 1 { load(from: index + 1); player.play() }
        case "prev":
            if !greeting && index > 0 { load(from: index - 1); player.play() }
        case "stop":
            reset()
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        default:
            return
        }
        updateNowPlaying()
        sendState()
    }

    // MARK: greeting

    private func speakGreeting(_ text: String, settings g: [String: Any]) {
        greeting = true
        let number = { (key: String, fallback: Double) in (g[key] as? NSNumber)?.doubleValue ?? fallback }
        let voice = Self.voice(language: g["lang"] as? String ?? "en-GB", preferred: g["voices"] as? [String] ?? [])
        greetingTail = number("tail", 1200) / 1000

        // One sentence at a time with a breath between, like the pause between ayat.
        let phrases = text.replacingOccurrences(of: "(?<=[.!?؟])\\s+", with: "\n", options: .regularExpression)
            .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        phrasesLeft = phrases.count
        for phrase in phrases {
            let u = AVSpeechUtterance(string: phrase)
            u.voice = voice
            u.rate = AVSpeechUtteranceDefaultSpeechRate * Float(number("rate", 0.88))
            u.pitchMultiplier = Float(number("pitch", 0.95))
            u.volume = Float(number("volume", 0.9))
            u.postUtteranceDelay = number("pause", 700) / 1000
            speech.speak(u)
        }
        if phrases.isEmpty { greeting = false; startQueue(fadeIn: false) }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async {
            self.phrasesLeft -= 1
            guard self.phrasesLeft <= 0, self.greeting else { return }
            let gen = self.generation
            DispatchQueue.main.asyncAfter(deadline: .now() + self.greetingTail) {
                guard self.generation == gen, self.greeting else { return }
                self.greeting = false
                self.startQueue(fadeIn: true)
            }
        }
    }

    private func skipGreeting() {
        greeting = false
        speech.stopSpeaking(at: .immediate)
        startQueue(fadeIn: true)
    }

    /// The clearest voice for the language: premium/enhanced quality first, then the page's preferred names, then the exact accent.
    static func voice(language: String, preferred: [String]) -> AVSpeechSynthesisVoice? {
        let base = preferred.map { $0.components(separatedBy: " (").first ?? $0 }
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter { v in
            guard v.language.hasPrefix(String(language.prefix(2))) else { return false }
            if #available(iOS 17.0, *), v.voiceTraits.contains(.isNoveltyVoice) || v.voiceTraits.contains(.isPersonalVoice) {
                return false
            }
            return true
        }
        func score(_ v: AVSpeechSynthesisVoice) -> Int {
            var s = 0
            if v.quality == .premium { s += 300 } else if v.quality == .enhanced { s += 200 }
            if let i = base.firstIndex(where: { v.name.contains($0) }) { s += 100 - i }
            if v.language == language { s += 10 }
            return s
        }
        return candidates.max { score($0) < score($1) } ?? AVSpeechSynthesisVoice(language: language)
    }

    // MARK: queue

    private func startQueue(fadeIn: Bool) {
        guard !tracks.isEmpty else { finish(nil); return }
        load(from: index)
        player.volume = fadeIn ? 0.3 : 1
        player.play()
        if fadeIn {
            // Let the recitation rise in gently after the greeting.
            let gen = generation
            Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] t in
                guard let self, self.generation == gen else { t.invalidate(); return }
                self.player.volume = min(1, self.player.volume + 0.05)
                if self.player.volume >= 1 { t.invalidate() }
            }
        }
        updateNowPlaying()
        sendState()
    }

    private func load(from i: Int) {
        player.removeAllItems()
        itemIndex.removeAll()
        index = i
        queuedThrough = i - 1
        topUp()
    }

    /// Keeps the current ayah and the next two queued, so streaming stays a step ahead.
    private func topUp() {
        while queuedThrough < min(index + 2, tracks.count - 1) {
            queuedThrough += 1
            let item = AVPlayerItem(url: tracks[queuedThrough].url)
            itemIndex[ObjectIdentifier(item)] = queuedThrough
            player.insert(item, after: nil)
        }
    }

    private func currentItemChanged() {
        guard active, !finished, !greeting else { return }
        if let item = player.currentItem, let i = itemIndex[ObjectIdentifier(item)] {
            index = i
            topUp()
            updateNowPlaying()
            sendState()
        } else if player.currentItem == nil, player.items().isEmpty, queuedThrough >= tracks.count - 1 {
            finish(nil)
        }
    }

    private func resume() {
        activateSession()
        if player.currentItem == nil { load(from: index) }
        player.play()
    }

    // MARK: time cap, fade and state

    private func startTick() {
        tick?.invalidate()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.onTick() }
        RunLoop.main.add(t, forMode: .common)
        tick = t
    }

    private func onTick() {
        guard active, !finished else { return }
        if let item = player.currentItem, item.status == .failed {
            loadFailed = true
            if index < tracks.count - 1 { load(from: index + 1); player.play() } else { finish(nil); return }
        }
        let playing = isPlaying
        if playing { elapsed += 1 }
        let left = cap - elapsed
        if fadeOut && playing && left < 30 && left > 0 { player.volume = max(0.05, Float(left / 30)) }
        if left <= 0 { finish("Time's up for this block. Well done."); return }
        sendState()
    }

    private func finish(_ message: String?) {
        finished = true
        finishMessage = message
        tick?.invalidate()
        player.pause()
        player.removeAllItems()
        updateNowPlaying()
        sendState()
    }

    private func reset() {
        generation += 1
        speech.stopSpeaking(at: .immediate)
        tick?.invalidate()
        player.pause()
        player.removeAllItems()
        itemIndex.removeAll()
        tracks = []
        index = 0
        queuedThrough = -1
        elapsed = 0
        greeting = false
        active = false
        finished = false
        finishMessage = nil
        loadFailed = false
    }

    func sendState() {
        guard active else { return }
        // Skip per-second updates while in the background; the page catches up on return.
        if UIApplication.shared.applicationState == .background && !finished { return }
        var state: [String: Any] = ["i": index, "elapsed": Int(elapsed), "playing": isPlaying, "greeting": greeting]
        if finished {
            state["done"] = true
            if let m = finishMessage { state["message"] = m }
        }
        if loadFailed { state["error"] = true; loadFailed = false }
        Bridge.shared.sendState(state)
    }

    @objc private func cameToForeground() { sendState() }

    // MARK: audio session, lock screen

    private func activateSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio)
        if #available(iOS 27.0, *) {
            session.activate { _, _ in }
        } else {
            // Synchronous activation can block, so keep it off the main thread.
            DispatchQueue.global(qos: .userInitiated).async { try? session.setActive(true) }
        }
    }

    @objc private func interrupted(_ note: Notification) {
        guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              AVAudioSession.InterruptionType(rawValue: raw) == .ended,
              let opts = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
              AVAudioSession.InterruptionOptions(rawValue: opts).contains(.shouldResume) else { return }
        DispatchQueue.main.async {
            if self.active && !self.finished && !self.greeting { self.resume() }
            self.sendState()
        }
    }

    private func setUpRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let pairs: [(MPRemoteCommand, String)] = [
            (center.playCommand, "play"), (center.pauseCommand, "pause"), (center.togglePlayPauseCommand, "toggle"),
            (center.nextTrackCommand, "next"), (center.previousTrackCommand, "prev"),
        ]
        for (command, action) in pairs {
            command.addTarget { [weak self] _ in
                self?.control(action)
                return .success
            }
        }
    }

    private func updateNowPlaying() {
        guard active else { return }
        let title = greeting ? "Greeting" : (index < tracks.count ? tracks[index].title : album)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: title,
            MPMediaItemPropertyArtist: artist,
            MPMediaItemPropertyAlbumTitle: album,
            MPNowPlayingInfoPropertyPlaybackRate: isPlaying ? 1.0 : 0.0,
        ]
    }
}
