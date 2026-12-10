import MapKit
import SwiftUI

struct ContentView: View {
    @State private var store = NavigationStore.shared
    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        ZStack(alignment: .top) {
            mapLayer
                .ignoresSafeArea(edges: .bottom)

            VStack(spacing: 10) {
                searchBar
                suggestionsList
                Spacer()
                if let errorMessage = store.errorMessage {
                    errorBanner(errorMessage)
                }
                if let route = store.activeRoute {
                    routeCard(route)
                }
            }
            .padding()
        }
        .onAppear {
            store.locationManager.requestPermissionsAndStart()
        }
        .onChange(of: store.activeRoute?.id) { _, _ in
            focusCameraOnRoute()
        }
    }

    private var mapLayer: some View {
        Map(position: $cameraPosition) {
            UserAnnotation()

            if let route = store.activeRoute {
                if route.polylinePoints.count >= 2 {
                    MapPolyline(coordinates: route.polylinePoints.map(\.clCoordinate))
                        .stroke(.blue, lineWidth: 6)
                }

                Marker(route.destinationName, coordinate: route.destination.clCoordinate)
                    .tint(.red)
            }
        }
        .mapControls {
            MapUserLocationButton()
            MapCompass()
            MapScaleView()
        }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField("Buscar destino en Google...", text: $store.searchQuery)
                .textInputAutocapitalization(.words)
                .submitLabel(.search)
                .onSubmit {
                    Task { await store.startNavigation(toQuery: store.searchQuery) }
                }
                .onChange(of: store.searchQuery) { _, _ in
                    Task { await store.searchPlaces() }
                }

            if store.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else if !store.searchQuery.isEmpty {
                Button {
                    store.searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(radius: 4, y: 2)
    }

    @ViewBuilder
    private var suggestionsList: some View {
        if !store.suggestions.isEmpty {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(store.suggestions) { suggestion in
                        Button {
                            Task { await store.selectSuggestion(suggestion) }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(suggestion.primaryText)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                if !suggestion.secondaryText.isEmpty {
                                    Text(suggestion.secondaryText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 12)
                        }
                        Divider()
                    }
                }
            }
            .frame(maxHeight: 220)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .shadow(radius: 4, y: 2)
        }
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(.white)
            .padding(10)
            .frame(maxWidth: .infinity)
            .background(.red.opacity(0.9), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func routeCard(_ route: RoutePayload) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(route.destinationName)
                        .font(.headline)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text(route.formattedDuration)
                            .font(.title3.bold())
                            .foregroundStyle(.green)
                        Text("• \(route.formattedDistance)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        if route.trafficDelayMinutes > 0 {
                            Text("+\(route.trafficDelayMinutes) min tráfico")
                                .font(.caption.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.orange.opacity(0.2), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                    }
                }
                Spacer()
            }

            if let firstStep = route.steps.first {
                Label(firstStep.instruction, systemImage: "arrow.turn.up.right")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Text(store.watchSync.lastSyncStatus)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button {
                    store.sendCurrentRouteToWatch()
                } label: {
                    Label("Iniciar y enviar al Watch", systemImage: "applewatch.radiowaves.left.and.right")
                        .font(.subheadline.bold())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    store.openInGoogleMapsApp()
                } label: {
                    Image(systemName: "arrow.triangle.turn.up.right.diamond.fill")
                        .font(.headline)
                }
                .buttonStyle(.bordered)
                .accessibilityLabel("Abrir en Google Maps")
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(radius: 8, y: 4)
    }

    private func focusCameraOnRoute() {
        guard let route = store.activeRoute, !route.polylinePoints.isEmpty else { return }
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
