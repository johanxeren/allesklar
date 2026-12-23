import SwiftUI

struct WelcomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 32) {
            Spacer()
            Image(systemName: "photo.stack")
                .font(.system(size: 72))
                .foregroundStyle(.tint)
            Text("Räum deine Fotos auf")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
            VStack(alignment: .leading, spacing: 20) {
                Label("Nach links wischen zum Aussortieren", systemImage: "arrow.left")
                Label("Nach rechts wischen zum Behalten", systemImage: "arrow.right")
                Label("Gelöscht wird erst, wenn du es bestätigst", systemImage: "checkmark.shield")
                Label("Alles bleibt auf deinem Gerät", systemImage: "iphone")
            }
            Spacer()
            Button {
                Task { await model.requestAccess() }
            } label: {
                Text("Weiter").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
        }
        .padding(24)
        .frame(maxWidth: 480)
    }
}

struct AccessDeniedView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        ContentUnavailableView {
            Label("Kein Zugriff auf Fotos", systemImage: "lock")
        } description: {
            Text("Erlaube in den Einstellungen den Zugriff auf deine Fotos.")
        } actions: {
            Button("Einstellungen öffnen") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
