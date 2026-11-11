import Foundation

nonisolated struct ScriptWord: Equatable {
    let value: String
    let line: Int
    let range: NSRange
}

/// Partial transcripts may be revised; align their tail against a bounded script window.
/// Progress is monotonic, isolated single-word noise cannot skip ahead, and repeated phrases
/// choose the earliest plausible occurrence. Explicit restart resets the cursor.
nonisolated struct SpokenWordMatcher {
    private(set) var words: [ScriptWord] = []
    private(set) var cursor = -1
    private var previousTranscript = ""
    init(lines: [String]) {
        let regex = try! NSRegularExpression(pattern: "[\\p{L}\\p{N}]+")
        for (line, text) in lines.enumerated() {
            for match in regex.matches(in: text, range: NSRange(location: 0, length: (text as NSString).length)) {
                let value = (text as NSString).substring(with: match.range).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
                words.append(ScriptWord(value: value, line: line, range: match.range))
            }
        }
    }
    mutating func accept(_ transcript: String) -> Int? {
        guard transcript != previousTranscript, !words.isEmpty else { return nil }
        previousTranscript = transcript
        let spoken = SpokenWordMatcher(lines: [transcript]).words.map(\.value)
        guard !spoken.isEmpty else { return nil }
        let tail = Array(spoken.suffix(10))
        let low = max(0, cursor - 10)
        let high = min(words.count, cursor + 36)
        var best: (end: Int, score: Int)?
        for end in low..<high {
            var matched = 0
            var s = tail.count - 1
            var w = end
            while s >= 0, w >= low, words[w].value == tail[s] { matched += 1; s -= 1; w -= 1 }
            guard matched > 0, end > cursor else { continue }
            // A single new word must be exactly the next word; skips require a phrase.
            guard matched >= 2 || end == cursor + 1 else { continue }
            if best == nil || matched > best!.score { best = (end, matched) }
        }
        guard let best else { return nil }
        cursor = best.end
        return cursor
    }
}
