import SwiftUI

/// 流光 (Flowing Light): Golia's classic visualizer, rewritten natively.
///
/// One lyric line sits in the middle of the page. Every word carries a
/// deterministic pose seeded by the line's start time — a small offset, a
/// slight turn, a base scale — so the same line always lands the same way.
/// Words wait invisible and blurred, flare up enlarged with a gold glow
/// while they are sung, then settle back with a touch of afterglow and an
/// extra turn. The whole line breathes slowly so the page never sits still
/// between word events. This mirrors the web original
/// (`src/components/visualizer/classic` in Golia's Folia tree): waiting
/// opacity 0 / scale 0.5 / blur 10, active scale ×1.4, passed opacity 0.82,
/// breathing float 14pt over 7s, word rotation on, spacing 0.7.
///
/// Timing comes from Coda's own lyric clock, so word timings, the user's
/// per-track timing offset and seeks all stay in sync with the rest of the
/// player. Lines without word timings get even per-character timings spread
/// across the line, so plain LRC still lights up character by character.
struct FlowingLightLyricsView: View {
    let lyrics: ParsedLyrics

    @ObservedObject private var cursor = PlayerService.shared.lyricsCursor
    @EnvironmentObject private var player: PlayerService
    @EnvironmentObject private var settings: SettingsManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tick: UInt = 0
    @State private var breathingUp = false

    private var updatesContinuously: Bool {
        player.isPlaying && !player.isBuffering
    }

    /// What restarts the word-boundary refresh task.
    private struct ScheduleID: Equatable {
        var index: Int?
        var seekRevision: UInt
        var running: Bool
    }

    var body: some View {
        // Event-driven refresh: sleep until the next word starts or ends
        // instead of re-rendering at 30fps. The old fixed-rate tick re-ran
        // the custom flow layout and every word's shadows/blur thirty times
        // a second, which dropped frames and heated the phone; word states
        // only change at word boundaries, so that is when we redraw.
        let _ = tick
        GeometryReader { geo in
            let time = cursor.playbackTime
            let index = cursor.activeIndex
            ZStack {
                if let index, lyrics.lines.indices.contains(index) {
                    lineView(index: index, time: time, width: geo.size.width)
                        .id(lyrics.lines[index].id)
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.94)).combined(with: .offset(y: 18)),
                            removal: .opacity.combined(with: .scale(scale: 1.05)).combined(with: .offset(y: -18))
                        ))
                } else {
                    Text("等待音乐")
                        .font(.system(size: 20, weight: .medium))
                        .foregroundStyle(.white.opacity(0.5))
                        .transition(.opacity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: index)
            .task(id: ScheduleID(index: index, seekRevision: cursor.seekRevision,
                                 running: updatesContinuously)) {
                guard updatesContinuously else { return }
                while !Task.isCancelled {
                    let delay = secondsUntilNextWordBoundary()
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled else { return }
                    tick &+= 1
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(currentLineText)
        .accessibilityIdentifier("flowingLightLyrics")
    }

    /// Seconds until the next word in the current line starts or ends (or
    /// the next line begins), capped so seeks and stalls re-sync within a
    /// second even if a boundary was misjudged.
    private func secondsUntilNextWordBoundary() -> TimeInterval {
        let time = cursor.playbackTime
        guard let index = cursor.activeIndex, lyrics.lines.indices.contains(index) else {
            return 0.5
        }
        var next = TimeInterval.infinity
        for word in displayWords(for: lyrics.lines[index], index: index) {
            if word.start > time + 0.001 { next = min(next, word.start) }
            if word.end > time + 0.001 { next = min(next, word.end) }
        }
        if lyrics.lines.indices.contains(index + 1) {
            let lineStart = lyrics.lines[index + 1].time
            if lineStart > time + 0.001 { next = min(next, lineStart) }
        }
        guard next.isFinite else { return 0.5 }
        return min(max(next - time, 0.02), 1.0)
    }

    private var currentLineText: String {
        guard let index = cursor.activeIndex, lyrics.lines.indices.contains(index) else {
            return "流光歌词"
        }
        return lyrics.lines[index].text
    }

    @ViewBuilder
    private func lineView(index: Int, time: TimeInterval, width: CGFloat) -> some View {
        let line = lyrics.lines[index]
        let words = displayWords(for: line, index: index)
        let fontSize = min(46, max(30, width * 0.088)).rounded()
        VStack(spacing: 18) {
            Spacer(minLength: 0)
            FlowingLightFlowLayout(spacing: fontSize * 0.32, rowSpacing: fontSize * 0.55) {
                ForEach(Array(words.enumerated()), id: \.offset) { wordIndex, word in
                    FlowingLightWord(
                        word: word,
                        pose: FlowingLightPose(seed: line.time, index: wordIndex),
                        state: state(of: word, at: time),
                        fontSize: fontSize,
                        reduceMotion: reduceMotion
                    )
                    .equatable()
                }
            }
            .padding(.horizontal, 24)
            // Breathing runs on CoreAnimation (repeat-forever), so it costs
            // no SwiftUI re-renders; it rests while paused or saving power.
            .offset(y: breathingEnabled ? (breathingUp ? -10 : 10) : 0)
            .scaleEffect(breathingEnabled ? (breathingUp ? 1.005 : 0.995) : 1)
            .animation(breathingEnabled
                       ? .easeInOut(duration: 3.5).repeatForever(autoreverses: true) : nil,
                       value: breathingUp)
            .onAppear { breathingUp = true }
            .onChange(of: player.isPlaying) { playing in
                if playing { breathingUp = true }
            }

            if settings.showLyricsTranslation,
               let translation = line.translation?.trimmingCharacters(in: .whitespacesAndNewlines),
               !translation.isEmpty {
                Text(translation)
                    .font(.system(size: max(15, fontSize * 0.42), weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            Spacer(minLength: 0)
            if lyrics.lines.indices.contains(index + 1) {
                Text(lyrics.lines[index + 1].text)
                    .font(.system(size: max(14, fontSize * 0.4), weight: .medium))
                    .foregroundStyle(.white.opacity(0.35))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// Whole-line breathing float: ±10pt over 7 seconds, scale ±0.5%.
    private var breathingEnabled: Bool {
        !reduceMotion && !PowerSaving.shouldReduceWork && player.isPlaying
    }

    private func state(of word: LyricWord, at time: TimeInterval) -> FlowingLightWordState {
        if time < word.start { return .waiting }
        if time < word.end { return .active }
        return .passed
    }

    /// Word timings when the source has them; otherwise spread the line's
    /// characters (CJK) or words (Latin) evenly until the next line.
    private func displayWords(for line: LyricLine, index: Int) -> [LyricWord] {
        if let words = line.words, !words.isEmpty {
            return words.filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        }
        let end: TimeInterval
        if lyrics.lines.indices.contains(index + 1) {
            end = max(line.time + 0.5, lyrics.lines[index + 1].time)
        } else {
            end = line.time + 4
        }
        let units = Self.units(in: line.text)
        guard !units.isEmpty else {
            return [LyricWord(text: line.text, start: line.time, duration: end - line.time)]
        }
        let step = (end - line.time) / Double(units.count)
        return units.enumerated().map { offset, unit in
            LyricWord(text: unit, start: line.time + step * Double(offset), duration: step)
        }
    }

    private static func units(in text: String) -> [String] {
        var units: [String] = []
        var latin = ""
        func flushLatin() {
            if !latin.isEmpty {
                units.append(latin)
                latin = ""
            }
        }
        for character in text {
            if character.isWhitespace {
                flushLatin()
            } else if isCJK(character) {
                flushLatin()
                units.append(String(character))
            } else {
                latin.append(character)
            }
        }
        flushLatin()
        return units
    }

    private static func isCJK(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            (0x4E00...0x9FFF).contains(scalar.value)
                || (0x3040...0x30FF).contains(scalar.value)
                || (0xAC00...0xD7AF).contains(scalar.value)
        }
    }
}

private enum FlowingLightWordState: Equatable {
    case waiting, active, passed
}

/// A word's resting pose, deterministic in (line start, word index) — the
/// same sine hash the web original uses, so poses never reshuffle on redraw.
private struct FlowingLightPose: Equatable {
    let offsetX: CGFloat
    let offsetY: CGFloat
    let rotation: Double
    let passedRotation: Double
    let scale: CGFloat

    init(seed: TimeInterval, index: Int) {
        func random(_ salt: Double) -> Double {
            let value = sin(seed + Double(index) + salt) * 10000
            return value - floor(value)
        }
        offsetX = CGFloat(random(1) - 0.5) * 40
        offsetY = CGFloat(random(2) - 0.5) * 40
        rotation = (random(3) - 0.5) * 10
        scale = 1.1 + CGFloat(random(4)) * 0.2
        passedRotation = (random(8) - 0.5) * 45
    }
}

/// Equatable so unchanged words skip re-rendering at each word boundary;
/// only the word that just lit up (and the one that just passed) redraws.
private struct FlowingLightWord: View, Equatable {
    let word: LyricWord
    let pose: FlowingLightPose
    let state: FlowingLightWordState
    let fontSize: CGFloat
    let reduceMotion: Bool

    var body: some View {
        Text(word.text)
            .font(.system(size: fontSize, weight: .bold))
            .foregroundStyle(.white)
            // One shadow only, and none while waiting: stacked large-radius
            // shadows plus a blur per word were the main offscreen-pass cost.
            .shadow(color: glowColor, radius: glowRadius)
            .opacity(opacity)
            .scaleEffect(scale)
            .rotationEffect(.degrees(rotation))
            .offset(x: reduceMotion ? 0 : pose.offsetX * 0.35, y: offsetY)
            .animation(animation, value: state)
    }

    private var glowColor: Color {
        // Warm gold, matching the festive icon; the sung word flares, the
        // passed words keep a faint afterglow.
        switch state {
        case .waiting: return .clear
        case .active: return Color(red: 1.0, green: 0.72, blue: 0.28).opacity(0.9)
        case .passed: return Color(red: 1.0, green: 0.72, blue: 0.28).opacity(0.35)
        }
    }

    private var glowRadius: CGFloat {
        switch state {
        case .waiting: return 0
        case .active: return 18
        case .passed: return 6
        }
    }

    private var opacity: Double {
        switch state {
        case .waiting: return reduceMotion ? 0.28 : 0
        case .active: return 1
        case .passed: return 0.82
        }
    }

    private var scale: CGFloat {
        if reduceMotion { return 1 }
        switch state {
        case .waiting: return 0.5
        case .active: return pose.scale * 1.4
        case .passed: return pose.scale
        }
    }

    private var rotation: Double {
        if reduceMotion { return 0 }
        switch state {
        case .waiting: return pose.rotation + 20
        case .active: return pose.rotation
        case .passed: return pose.rotation + pose.passedRotation
        }
    }

    private var offsetY: CGFloat {
        if reduceMotion { return 0 }
        switch state {
        case .waiting: return pose.offsetY + CGFloat(cos(Double(pose.offsetX))) * 50
        case .active, .passed: return pose.offsetY * 0.35
        }
    }

    private var animation: Animation? {
        if reduceMotion { return nil }
        switch state {
        case .waiting: return .easeOut(duration: 0.2)
        case .active: return .spring(response: 0.38, dampingFraction: 0.72)
        case .passed: return .spring(response: 0.55, dampingFraction: 0.85)
        }
    }
}

/// Centered wrapping rows for the words of one line. The generous row
/// spacing leaves room for enlarged, turned words so neighbours and the
/// rows above/below are not covered — the native counterpart of the web
/// original's avoid-overlap spacing.
private struct FlowingLightFlowLayout: Layout {
    var spacing: CGFloat
    var rowSpacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let rows = layoutRows(maxWidth: maxWidth, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.reduce(0) { $0 + $1.height }
            + rowSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: min(width, maxWidth), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = layoutRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY
        for row in rows {
            var x = bounds.minX + (bounds.width - row.width) / 2
            for item in row.items {
                let size = subviews[item].sizeThatFits(.unspecified)
                subviews[item].place(
                    at: CGPoint(x: x, y: y + (row.height - size.height) / 2),
                    proposal: ProposedViewSize(size)
                )
                x += size.width + spacing
            }
            y += row.height + rowSpacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func layoutRows(maxWidth: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let added = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if !current.items.isEmpty, added > maxWidth {
                rows.append(current)
                current = Row()
            }
            current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append(index)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}
