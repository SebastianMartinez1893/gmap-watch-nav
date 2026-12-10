import MapKit
import SwiftUI

struct WatchContentView: View {
    @State private var syncManager = WatchSyncManager.shared
    @State private var engine = WatchNavigationEngine()
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        ZStack(alignment: .top) {
            if let route = syncManager.latestRoute {
                mapView(route: route)
                turnBanner(route: route)
                voiceButtonOverlay
            } else {
                emptyStateView
            }
        }
        .onAppear {
            engine.startTracking(route: syncManager.latestRoute)
        }
        .onChange(of: syncManager.latestRoute?.id) { _, _ in
            engine.startTracking(route: syncManager.latestRoute)
            focusCameraOnRoute()
        }
    }

    private func mapView(route: RoutePayload) -> some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if route.polylinePoints.count >= 2 {
                MapPolyline(coordinates: route.polylinePoints.map(\.clCoordinate))
                    .stroke(.cyan, lineWidth: 4)
            }

            Marker(route.destinationName, coordinate: route.destination.clCoordinate)
                .tint(.red)
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func turnBanner(route: RoutePayload) -> some View {
        let step = route.steps.indices.contains(engine.currentStepIndex)
            ? route.steps[engine.currentStepIndex]
            : nil

        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: maneuverIcon(step?.maneuver ?? "STRAIGHT"))
                    .font(.headline)
                    .foregroundStyle(.cyan)

                if let meters = engine.distanceToNextTurnMeters {
                    Text(meters >= 1000 ? String(format: "%.1f km", Double(meters) / 1000.0) : "\(meters) m")
                        .font(.headline.bold())
                } else {
                    Text(route.formattedDuration)
                        .font(.headline.bold())
                }
                Spacer()
            }

            Text(engine.hasArrived ? "¡Has llegado a \(route.destinationName)!" : (step?.instruction ?? route.destinationName))
                .font(.caption2)
                .lineLimit(2)
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 4)
        .padding(.top, 2)
    }

    private var voiceButtonOverlay: some View {
        VStack {
            Spacer()
            HStack {
                Spacer()
                TextFieldLink(prompt: Text("Nuevo destino por voz")) {
                    Image(systemName: "mic.fill")
                        .font(.body.bold())
                        .padding(10)
                        .background(.blue, in: Circle())
                        .foregroundStyle(.white)
                } onSubmit: { query in
                    syncManager.requestRouteFromPhone(query: query)
                }
                .buttonStyle(.plain)
            }
            .padding(6)
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Image(systemName: "map.fill")
                .font(.title2)
                .foregroundStyle(.cyan)

            Text("GMapWatchNav")
                .font(.headline)

            Text("Envía una ruta desde tu iPhone o díctala aquí.")
                .font(.caption2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)

            TextFieldLink(prompt: Text("Dictar destino")) {
                Label("Dictar destino", systemImage: "mic.fill")
                    .font(.caption.bold())
            } onSubmit: { query in
                syncManager.requestRouteFromPhone(query: query)
            }
            .buttonStyle(.borderedProminent)

            Text(syncManager.lastSyncStatus)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding()
    }

    private func maneuverIcon(_ maneuver: String) -> String {
        if maneuver.contains("LEFT") { return "arrow.turn.up.left" }
        if maneuver.contains("RIGHT") { return "arrow.turn.up.right" }
        if maneuver.contains("UTURN") { return "arrow.uturn.down" }
        return "arrow.up"
    }

    private func focusCameraOnRoute() {
        guard let route = syncManager.latestRoute, !route.polylinePoints.isEmpty else { return }
        let coords = route.polylinePoints.map(\.clCoordinate)
        let lats = coords.map(\.latitude)
        let lngs = coords.map(\.longitude)
        guard let minLat = lats.min(), let maxLat = lats.max(),
              let minLng = lngs.min(), let maxLng = lngs.max() else { return }

        let center = CLLocationCoordinate2D(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLng + maxLng) / 2
        )
        let span = MKCoordinateSpan(
            latitudeDelta: max(0.01, (maxLat - minLat) * 1.4),
            longitudeDelta: max(0.01, (maxLng - minLng) * 1.4)
        )
        cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
    }
}
