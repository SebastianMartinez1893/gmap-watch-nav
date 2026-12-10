import Foundation
import Observation
import UIKit

@MainActor
@Observable
public final class NavigationStore {
    public static let shared = NavigationStore()

    public let locationManager = LocationManager()
    public let watchSync = WatchSyncManager.shared
    private let googleMapsService = GoogleMapsService()

    public var searchQuery: String = ""
    public private(set) var suggestions: [PlaceSuggestion] = []
    public private(set) var activeRoute: RoutePayload?
    public private(set) var isLoading: Bool = false
    public private(set) var errorMessage: String?

    /// Ubicación de respaldo (Centro de Bogotá) si el simulador o dispositivo aún no entrega GPS.
    private var effectiveOrigin: Coordinate {
        locationManager.currentCoordinate ?? Coordinate(latitude: 4.6097, longitude: -74.0817)
    }

    private init() {
        watchSync.onRouteQueryFromWatch = { [weak self] query in
            await self?.startNavigation(toQuery: query)
        }
    }

    public func searchPlaces() async {
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            suggestions = []
            return
        }

        do {
            errorMessage = nil
            suggestions = try await googleMapsService.autocompletePlaces(
                query: trimmed,
                near: effectiveOrigin
            )
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func selectSuggestion(_ suggestion: PlaceSuggestion) async {
        isLoading = true
        errorMessage = nil
        suggestions = []
        searchQuery = suggestion.primaryText

        defer { isLoading = false }

        do {
            let details = try await googleMapsService.fetchPlaceCoordinate(placeId: suggestion.id)
            let route = try await googleMapsService.computeRoute(
                from: effectiveOrigin,
                to: details.coordinate,
                destinationName: details.name
            )
            activeRoute = route
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @discardableResult
    public func startNavigation(toQuery query: String) async -> RoutePayload? {
        isLoading = true
        errorMessage = nil
        searchQuery = query
        suggestions = []

        defer { isLoading = false }

        do {
            let results = try await googleMapsService.autocompletePlaces(
                query: query,
                near: effectiveOrigin
            )
            guard let first = results.first else {
                errorMessage = "No se encontró ningún destino para \"\(query)\"."
                return nil
            }
            let details = try await googleMapsService.fetchPlaceCoordinate(placeId: first.id)
            let route = try await googleMapsService.computeRoute(
                from: effectiveOrigin,
                to: details.coordinate,
                destinationName: details.name
            )
            activeRoute = route
            watchSync.sendRouteToWatch(route)
            return route
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    public func sendCurrentRouteToWatch() {
        guard let activeRoute else { return }
        watchSync.sendRouteToWatch(activeRoute)
    }

    public func openInGoogleMapsApp() {
        guard let route = activeRoute else { return }
        let dest = "\(route.destination.latitude),\(route.destination.longitude)"
        guard let appURL = URL(string: "comgooglemaps://?daddr=\(dest)&directionsmode=driving"),
              let webURL = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(dest)&travelmode=driving") else {
            return
        }

        if UIApplication.shared.canOpenURL(appURL) {
            UIApplication.shared.open(appURL)
        } else {
            UIApplication.shared.open(webURL)
        }
    }
}
