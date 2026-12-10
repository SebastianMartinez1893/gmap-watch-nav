import AppIntents
import Foundation

public struct NavigateWithGoogleIntent: AppIntent {
    public static let title: LocalizedStringResource = "Navegar con Google en GMapWatchNav"
    public static let description = IntentDescription(
        "Calcula una ruta con tráfico en vivo usando Google Maps y la envía a tu Apple Watch."
    )
    public static let openAppWhenRun: Bool = true

    @Parameter(title: "Destino", requestValueDialog: "¿A qué destino quieres ir?")
    public var destination: String

    public init() {}

    public init(destination: String) {
        self.destination = destination
    }

    @MainActor
    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let route = await NavigationStore.shared.startNavigation(toQuery: destination)
        if let route {
            return .result(
                dialog: "Ruta hacia \(route.destinationName) lista: \(route.formattedDuration) (\(route.formattedDistance)) y enviada a tu Apple Watch."
            )
        }
        return .result(
            dialog: "No pude calcular la ruta hacia \(destination). Revisa tu conexión o clave de API."
        )
    }
}

public struct GMapWatchNavShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: NavigateWithGoogleIntent(),
            phrases: [
                "Navegar con Google en \(.applicationName)",
                "Ir a \(\.$destination) con \(.applicationName)",
                "Navegar a \(\.$destination) con Google en \(.applicationName)"
            ],
            shortTitle: "Navegar con Google",
            systemImageName: "map.fill"
        )
    }
}
