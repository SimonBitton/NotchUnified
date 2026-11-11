import SwiftUI
import AVFoundation

struct CameraModuleView: View {
    @ObservedObject private var camera = WebcamManager.shared
    var body: some View {
        HStack(spacing: 20) {
            CameraPreviewView(webcamManager: camera).frame(width: 120, height: 120)
            VStack(alignment: .leading, spacing: 10) {
                Label("Aperçu de ma caméra", systemImage: "web.camera").font(.headline)
                Text(camera.isSessionRunning ? "Caméra active · image en miroir" : message).font(.caption)
                if camera.authorizationStatus == .denied || camera.authorizationStatus == .restricted {
                    Button("Autoriser dans Réglages système") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") { NSWorkspace.shared.open(url) }
                    }
                } else if !camera.isSessionRunning {
                    Button("Activer la caméra") { activate() }
                }
                Text("Cliquez à nouveau sur l’icône caméra pour revenir à l’accueil. La caméra s’arrête lorsque cet aperçu est fermé.")
                    .font(.caption).foregroundStyle(.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.foregroundStyle(.white)
        .onAppear { activate() }
        .onChange(of: camera.authorizationStatus) { _, status in if status == .authorized { camera.startSession() } }
        .onDisappear { camera.stopSession() }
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
