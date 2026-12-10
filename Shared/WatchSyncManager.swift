import Foundation
import Observation
import WatchConnectivity

@MainActor
@Observable
public final class WatchSyncManager: NSObject {
    public static let shared = WatchSyncManager()

    public private(set) var latestRoute: RoutePayload?
    public private(set) var isReachable: Bool = false
    public private(set) var lastSyncStatus: String = "Sin sincronizar"

    /// Callback ejecutado en iOS cuando el Watch solicita calcular una ruta por voz.
    public var onRouteQueryFromWatch: (@MainActor @Sendable (String) async -> Void)?

    private override init() {
        super.init()
        activateIfSupported()
    }

    public func activateIfSupported() {
        guard WCSession.isSupported() else {
            lastSyncStatus = "WatchConnectivity no soportado"
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        isReachable = session.isReachable
    }

    public func sendRouteToWatch(_ route: RoutePayload) {
        latestRoute = route
        guard WCSession.isSupported() else { return }

        do {
            let data = try JSONEncoder().encode(route)
            let payload: [String: Any] = ["routeData": data]
            let session = WCSession.default

            try session.updateApplicationContext(payload)

            if session.isReachable {
                session.sendMessage(payload, replyHandler: nil) { [weak self] error in
                    Task { @MainActor in
                        self?.lastSyncStatus = "Enviado en segundo plano (\(error.localizedDescription))"
                    }
                }
            }
            lastSyncStatus = "Ruta enviada al Apple Watch"
        } catch {
            lastSyncStatus = "Error sincronizando: \(error.localizedDescription)"
        }
    }

    public func requestRouteFromPhone(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, WCSession.isSupported() else { return }

        let session = WCSession.default
        guard session.isReachable else {
            lastSyncStatus = "iPhone no disponible cerca"
            return
        }

        lastSyncStatus = "Calculando ruta en iPhone..."
        session.sendMessage(
            ["action": "requestRoute", "query": trimmed],
            replyHandler: nil
        ) { [weak self] error in
            Task { @MainActor in
                self?.lastSyncStatus = "Error al pedir ruta: \(error.localizedDescription)"
            }
        }
    }

    private func handleIncomingPayload(routeData: Data?) {
        guard let routeData,
              let route = try? JSONDecoder().decode(RoutePayload.self, from: routeData) else {
            return
        }
        latestRoute = route
        lastSyncStatus = "Ruta recibida: \(route.destinationName)"
    }
}

extension WatchSyncManager: WCSessionDelegate {
    nonisolated public func session(
        _ session: WCSession,
        activationDidCompleteWith activationState: WCSessionActivationState,
        error: Error?
    ) {
        let reachable = session.isReachable
        let contextData = session.receivedApplicationContext["routeData"] as? Data
        let errorText = error?.localizedDescription
        Task { @MainActor in
            self.isReachable = reachable
            if let errorText {
                self.lastSyncStatus = "Error sesión: \(errorText)"
            }
            if let contextData {
                self.handleIncomingPayload(routeData: contextData)
            }
        }
    }

    nonisolated public func sessionReachabilityDidChange(_ session: WCSession) {
        let reachable = session.isReachable
        Task { @MainActor in
            self.isReachable = reachable
        }
    }

    nonisolated public func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        let routeData = applicationContext["routeData"] as? Data
        Task { @MainActor in
            self.handleIncomingPayload(routeData: routeData)
        }
    }

    nonisolated public func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        let routeData = message["routeData"] as? Data
        let action = message["action"] as? String
        let query = message["query"] as? String

        Task { @MainActor in
            if let routeData {
                self.handleIncomingPayload(routeData: routeData)
            }
            if action == "requestRoute", let query {
                await self.onRouteQueryFromWatch?(query)
            }
        }
    }

    #if os(iOS)
    nonisolated public func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated public func sessionDidDeactivate(_ session: WCSession) {
        WCSession.default.activate()
    }
    #endif
}
