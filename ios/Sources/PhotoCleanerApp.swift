import SwiftUI

@main
struct PhotoCleanerApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .task { await model.start() }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        Group {
            switch model.phase {
            case .loading:
                ProgressView("Fotos werden geladen …")
            case .needsPermission:
                WelcomeView()
            case .denied:
                AccessDeniedView()
            case .ready:
                MonthListView()
            case .failed(let message):
                ContentUnavailableView(
                    "Etwas ist schiefgelaufen",
                    systemImage: "exclamationmark.triangle",
                    description: Text(message)
                )
            }
        }
        .alert("Das hat nicht geklappt", isPresented: $model.hasError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            // Access may have been changed in the system settings.
            if phase == .active {
                Task { await model.refreshAccess() }
            }
        }
    }
}
