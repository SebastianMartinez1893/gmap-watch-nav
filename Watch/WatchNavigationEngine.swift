import CoreLocation
import Foundation
import Observation
import WatchKit

@MainActor
@Observable
public final class WatchNavigationEngine: NSObject {
    public private(set) var currentCoordinate: Coordinate?
    public private(set) var currentStepIndex: Int = 0
    public private(set) var distanceToNextTurnMeters: Int?
    public private(set) var hasArrived: Bool = false

    private let locationManager = CLLocationManager()
    private var updatesTask: Task<Void, Never>?
    private var alertedStepIDs: Set<String> = []
    private var activeRouteID: UUID?

    public override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
    }

    public func startTracking(route: RoutePayload?) {
        if let route, route.id != activeRouteID {
            activeRouteID = route.id
            currentStepIndex = 0
            hasArrived = false
            alertedStepIDs.removeAll()
            WKInterfaceDevice.current().play(.notification)
        }

        if locationManager.authorizationStatus == .notDetermined {
            locationManager.requestWhenInUseAuthorization()
        } else if locationManager.authorizationStatus == .authorizedWhenInUse ||
                  locationManager.authorizationStatus == .authorizedAlways {
            startLiveUpdates()
        }
    }

    public func evaluateProgress(for route: RoutePayload) {
        guard let currentCoordinate, !route.steps.isEmpty else { return }

        let totalDistToDest = currentCoordinate.distance(to: route.destination)
        if totalDistToDest <= 35, !hasArrived {
            hasArrived = true
            WKInterfaceDevice.current().play(.success)
            return
        }

        let safeIndex = min(currentStepIndex, route.steps.count - 1)
        let step = route.steps[safeIndex]
        let distToEnd = Int(currentCoordinate.distance(to: step.endLocation))
        distanceToNextTurnMeters = distToEnd

        // Alerta háptica anticipada al acercarse al giro (<= 80 m)
        if distToEnd <= 80, !alertedStepIDs.contains(step.id) {
            alertedStepIDs.insert(step.id)
            playHaptic(for: step.maneuver)
        }

        // Avanzar al siguiente paso al superar la intersección (<= 25 m)
        if distToEnd <= 25, safeIndex + 1 < route.steps.count {
            currentStepIndex = safeIndex + 1
            WKInterfaceDevice.current().play(.click)
        }
    }

    private func playHaptic(for maneuver: String) {
        if maneuver.contains("LEFT") || maneuver.contains("RIGHT") || maneuver.contains("UTURN") {
            WKInterfaceDevice.current().play(.directionUp)
        } else {
            WKInterfaceDevice.current().play(.notification)
        }
    }

    private func startLiveUpdates() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            do {
                let updates = CLLocationUpdate.liveUpdates(.automotiveNavigation)
                for try await update in updates {
                    if Task.isCancelled { break }
                    if let location = update.location {
                        self?.currentCoordinate = Coordinate(location.coordinate)
                        if let route = WatchSyncManager.shared.latestRoute {
                            self?.evaluateProgress(for: route)
                        }
                    }
                }
            } catch {
                // Ignorar cancelaciones
            }
        }
    }
}

extension WatchNavigationEngine: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startLiveUpdates()
            }
        }
    }
}
