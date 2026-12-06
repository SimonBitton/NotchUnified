import SwiftUI
import AppKit

/// The original library, renderer, playback and voice engine hosted by Boring Notch.
@MainActor
public struct NotchTeleprompterView: View {
    @Bindable private var speech = LocalSpeechSession.shared
    private let module: TeleprompterModule
    private let viewportHeight: CGFloat
    public init(module: TeleprompterModule = .shared, viewportHeight: CGFloat = 80) {
        self.module = module
        self.viewportHeight = max(80, viewportHeight)
    }

    public var body: some View {
        VStack(spacing: 6) {
            HStack {
                Menu {
                    ForEach(module.libraryViewModel?.scripts ?? []) { script in
                        Button(script.title) { module.showPrompter(script) }
                    }
                    Divider()
                    Button("Bibliothèque et éditeur…") { module.openLibrary() }
                } label: {
                    Label(module.prompterController?.viewModel.currentScript?.title ?? "Choisir un texte", systemImage: "doc.text")
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Button("Éditeur", systemImage: "square.and.pencil") { module.openLibrary() }
                Button("Réglages", systemImage: "gearshape") { module.showPreferences() }
                Button("Fermer", systemImage: "xmark") { module.dismiss() }
            }
            if let controller = module.prompterController {
                let vm = controller.viewModel
                HStack(spacing: 12) {
                    Button(vm.scrollEngine.state == .playing ? "Pause" : "Lire", systemImage: vm.scrollEngine.state == .playing ? "pause.fill" : "play.fill") { vm.playPause() }
                    Button("Recommencer", systemImage: "arrow.counterclockwise") { vm.restart() }
                    Button("Ralentir", systemImage: "tortoise") { vm.decreaseSpeed() }
                    Text("\(Int(vm.wordsPerMinute)) mots/min").font(.caption).monospacedDigit()
                    Button("Accélérer", systemImage: "hare") { vm.increaseSpeed() }
                    Button("Suivre les mots", systemImage: vm.isWordFollowEnabled ? "text.badge.checkmark" : "text.word.spacing") { vm.toggleWordFollow() }
                        .foregroundStyle(vm.isWordFollowEnabled ? .orange : .white)
                        .help("Suivre et surligner les mots prononcés (local)")
                    Button("Voix", systemImage: vm.isVoiceModeEnabled ? "mic.fill" : "mic.slash") { vm.toggleVoiceMode() }
                        .foregroundStyle(vm.isVoiceModeEnabled ? .green : .white)
                    Button("Petite police", systemImage: "textformat.size.smaller") { vm.decreaseFontSize() }
                    Button("Grande police", systemImage: "textformat.size.larger") { vm.increaseFontSize() }
                    Button("Séquences", systemImage: "list.number") { module.setNavigatorController?.toggle() }
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                HStack {
                    Button(vm.isWordFollowEnabled ? "Arrêter le suivi" : "Suivre les mots", systemImage: "mic") { vm.toggleWordFollow() }
                        .buttonStyle(.plain).foregroundStyle(vm.isWordFollowEnabled ? .orange : .white)
                    Text(vm.wordProgress).monospacedDigit()
                    Picker("Langue", selection: $speech.localeIdentifier) {
                        Text("FR").tag("fr-FR")
                        Text("EN").tag("en-US")
                    }.labelsHidden().frame(width: 65).disabled(vm.isWordFollowEnabled)
                    Spacer()
                    Text(vm.speechStatus).lineLimit(1).help(vm.speechStatus)
                }.font(.system(size: 10))
                EmbeddedPrompterCanvas(viewModel: vm)
                .frame(height: viewportHeight)
            }
        }
        .foregroundStyle(.white)
        .onAppear {
            module.libraryViewModel?.refresh()
            if module.prompterController?.lastScript == nil,
               let script = module.libraryViewModel?.selectedScript ?? module.environment.scriptStore.mostRecentScript {
                module.showPrompter(script)
            }
            module.prompterController?.viewModel.setOverlayVisible(true)
        }
        .onDisappear { module.prompterController?.hide() }
    }
}

// Separate native hosts keep the scroll catcher and reading veil inside the text viewport.
// AppKit composites NSViewRepresentable children above SwiftUI siblings in a single host.
private struct EmbeddedPrompterCanvas: NSViewRepresentable {
    let viewModel: PrompterViewModel
    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 500, height: 80))
        container.wantsLayer = true
        container.layer?.masksToBounds = true
        let text = PrompterHostingView(rootView: PrompterContentView(viewModel: viewModel))
        text.sizingOptions = []
        text.frame = container.bounds
        text.autoresizingMask = [.width, .height]
        container.addSubview(text)
        let chrome = PrompterHostingView(rootView: PrompterChromeView(viewModel: viewModel))
        chrome.sizingOptions = []
        chrome.frame = container.bounds
        chrome.autoresizingMask = [.width, .height]
        container.addSubview(chrome)
        return container
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}
