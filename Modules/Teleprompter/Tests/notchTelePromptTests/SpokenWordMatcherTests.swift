import Testing
import Foundation
import SwiftData
@testable import notchTelePrompt

@Suite("Spoken word alignment")
struct SpokenWordMatcherTests {
    @Test func punctuationAccentsAndLines() {
        var matcher = SpokenWordMatcher(lines: ["Bonjour à tous !", "L’été commence."])
        #expect(matcher.words.map(\.value) == ["bonjour", "a", "tous", "l", "ete", "commence"])
        #expect(matcher.accept("bonjour a tous") == 2)
        #expect(matcher.words[2].line == 0)
        #expect(matcher.accept("Bonjour à tous l'été commence") == 5)
        #expect(matcher.words[5].line == 1)
    }
    @Test func partialRevisionsNeverRewind() {
        var matcher = SpokenWordMatcher(lines: ["bonjour les amis bienvenue ici"])
        #expect(matcher.accept("bonjour les amis") == 2)
        #expect(matcher.accept("bonjour les") == nil)
        #expect(matcher.cursor == 2)
        #expect(matcher.accept("bonjour les amis bienvenue") == 3)
        #expect(matcher.accept("bonjour les amis bienvenue") == nil)
    }
    @Test func singleWordNoiseCannotJump() {
        var matcher = SpokenWordMatcher(lines: ["un deux trois quatre cinq"])
        #expect(matcher.accept("cinq") == nil)
        #expect(matcher.accept("un") == 0)
        #expect(matcher.accept("bruit deux") == 1)
        #expect(matcher.accept("quelque chose inconnu") == nil)
        #expect(matcher.cursor == 1)
    }
    @Test func repeatedPhrasesChooseNearbyOccurrence() {
        var matcher = SpokenWordMatcher(lines: ["bonjour les amis et puis bonjour les amis encore"])
        #expect(matcher.accept("bonjour les amis") == 2)
        #expect(matcher.accept("bonjour les amis et puis") == 4)
        #expect(matcher.accept("bonjour les amis et puis bonjour les amis") == 7)
    }
    @Test func skippedWordsRequirePhrase() {
        var matcher = SpokenWordMatcher(lines: ["bonjour bienvenue à toutes et à tous aujourd'hui"])
        #expect(matcher.accept("bonjour") == 0)
        #expect(matcher.accept("bonjour à tous") == 6)
    }
    @Test func emptyAndBoundedSearch() {
        var empty = SpokenWordMatcher(lines: [])
        #expect(empty.accept("bonjour") == nil)
        var far = SpokenWordMatcher(lines: [Array(repeating: "mot", count: 50).joined(separator: " ") + " fin merci"])
        #expect(far.accept("fin merci") == nil)
    }
    @Test @MainActor func cancellationBeforePermissionsReturn() {
        let session = LocalSpeechSession.shared
        session.stop()
        // Cancelling and owner mismatches are safe without asking for microphone permissions.
        session.stop(owner: "other")
        #expect(session.owner == nil)
        #expect(!session.isRecording && !session.isStarting)
    }
    @Test @MainActor func viewModelResetsFollowingForNewOrEditedScript() throws {
        let container = try ModelContainerFactory.makeInMemory()
        let store = ScriptStore(container: container)
        let script = try store.create(title: "Paroles", text: "bonjour à tous\nbienvenue ici")
        let defaults = try #require(UserDefaults(suiteName: UUID().uuidString))
        let model = PrompterViewModel(store: store, preferences: PreferencesStore(defaults: defaults))
        model.currentScript = script
        model.acceptSpokenText("bonjour à tous")
        #expect(model.matchedWordIndex == 2)
        #expect(model.matchedWord?.line == 0)
        model.acceptSpokenText("bonjour à tous bienvenue ici")
        #expect(model.matchedWord?.line == 1)
        // Editing the displayed script cannot apply positions from an obsolete word map.
        script.text = "un nouveau texte"
        model.acceptSpokenText("bonjour à tous bienvenue ici")
        #expect(!model.isWordFollowEnabled)
        model.currentScript = try store.create(title: "Nouveau", text: "autre texte")
        #expect(model.matchedWordIndex == nil)
        #expect(model.wordProgress == "0 / 2 mots")
    }

}
