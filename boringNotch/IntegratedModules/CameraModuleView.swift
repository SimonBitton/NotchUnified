import SwiftUI
import AVFoundation

struct CameraModuleView: View {
    @Environment(\.notchModuleHeight) private var moduleHeight
    @ObservedObject private var camera = WebcamManager.shared
    @State private var visible = false
    var body: some View {
        HStack(spacing: 20) {
            CameraPreviewView(webcamManager: camera).frame(width: min(320, moduleHeight - 2), height: min(320, moduleHeight - 2))
            VStack(alignment: .leading, spacing: 10) {
                Label("Aperçu de ma caméra", systemImage: "web.camera").font(.headline)
                Text(camera.isSessionRunning ? "Caméra active · image en miroir" : message).font(.caption)
                NotchCameraSourcePicker()
                if camera.isSessionRunning {
                    Text(camera.activeCameraName).font(.caption).foregroundStyle(.secondary)
                    Button("Arrêter la caméra") { camera.stopSession() }
                }
                if camera.authorizationStatus == .denied || camera.authorizationStatus == .restricted {
                    Button("Autoriser dans Réglages système") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") { NSWorkspace.shared.open(url) }
                    }
                } else if !camera.isSessionRunning {
                    Button("Activer la caméra") { activate() }
                }
                Text("Utilisez la barre en bas pour agrandir l’aperçu. La caméra s’arrête à la fermeture ou au changement d’onglet.")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.frame(height: moduleHeight).foregroundStyle(.white)
        .onAppear { visible = true; activate() }
        .onChange(of: camera.authorizationStatus) { _, status in if visible && status == .authorized { camera.startSession() } }
        .onDisappear { visible = false; camera.stopSession() }
    }
    private var message: String {
        switch camera.authorizationStatus {
        case .denied, .restricted: "Accès caméra refusé."
        case .notDetermined: "Autorisez l’accès à la caméra pour afficher l’aperçu."
        default: camera.cameraAvailable ? "Préparation de la caméra…" : "Aucune caméra détectée."
        }
    }
    private func activate() {
        camera.checkAndRequestVideoAuthorization()
        if camera.authorizationStatus == .authorized { camera.startSession() }
    }
}

struct NotchCameraSourcePicker: View {
    @ObservedObject private var camera = WebcamManager.shared

    var body: some View {
        Picker("Caméra de Notch", selection: Binding(get: { camera.selectedCameraID }, set: { camera.selectCamera($0) })) {
            Text("Automatique").tag("")
            ForEach(camera.sources) { source in Text(source.name).tag(source.id) }
            if !camera.selectedCameraID.isEmpty && !camera.sources.contains(where: { $0.id == camera.selectedCameraID }) {
                Text("Caméra mémorisée indisponible").tag(camera.selectedCameraID)
            }
        }
        .pickerStyle(.menu)
        .onAppear { camera.checkCameraAvailability() }
    }
}
