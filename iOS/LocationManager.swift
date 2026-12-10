import CoreLocation
import Foundation
import Observation

@MainActor
@Observable
public final class LocationManager: NSObject {
    public private(set) var currentCoordinate: Coordinate?
    public private(set) var authorizationStatus: CLAuthorizationStatus

    private let manager: CLLocationManager
    private var updatesTask: Task<Void, Never>?

    public override init() {
        let manager = CLLocationManager()
        self.manager = manager
        self.authorizationStatus = manager.authorizationStatus
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
    }

    public func requestPermissionsAndStart() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
            startLiveUpdates()
        case .authorizedAlways:
            startLiveUpdates()
        default:
            break
        }
    }

    public func startLiveUpdates() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            do {
                let updates = CLLocationUpdate.liveUpdates(.automotiveNavigation)
                for try await update in updates {
                    if Task.isCancelled { break }
                    if let location = update.location {
                        self?.currentCoordinate = Coordinate(location.coordinate)
                    }
                }
            } catch {
                // Silencioso si se cancela o no hay permiso aún
            }
        }
    }

    public func stopLiveUpdates() {
        updatesTask?.cancel()
        updatesTask = nil
    }
}

extension LocationManager: CLLocationManagerDelegate {
    nonisolated public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
                self.startLiveUpdates()
            }
        }
    }
}
