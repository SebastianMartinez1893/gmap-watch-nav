import Foundation

public enum GoogleMapsError: LocalizedError, Sendable {
    case missingAPIKey
    case invalidURL
    case invalidResponse(statusCode: Int, message: String)
    case noResultsFound
    case decodingFailed

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "Falta configurar GOOGLE_MAPS_API_KEY en Secrets.xcconfig."
        case .invalidURL:
            return "URL de Google Maps inválida."
        case .invalidResponse(let statusCode, let message):
            return "Error de Google API (\(statusCode)): \(message)"
        case .noResultsFound:
            return "No se encontraron resultados o rutas para ese destino."
        case .decodingFailed:
            return "No se pudo interpretar la respuesta de Google Maps."
        }
    }
}

public final class GoogleMapsService: Sendable {
    private let session: URLSession
    private let apiKey: String
    private let bundleIdentifier: String

    public init(
        session: URLSession = .shared,
        apiKey: String? = Bundle.main.object(forInfoDictionaryKey: "GOOGLE_MAPS_API_KEY") as? String,
        bundleIdentifier: String = "com.sebastianmartinez.gmapwatchnav"
    ) {
        self.session = session
        self.apiKey = (apiKey ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.bundleIdentifier = bundleIdentifier
    }

    // MARK: - Places API (New): Autocomplete

    public func autocompletePlaces(
        query: String,
        near origin: Coordinate? = nil
    ) async throws -> [PlaceSuggestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        guard !apiKey.isEmpty, apiKey != "REEMPLAZAR_CON_TU_API_KEY" else {
            throw GoogleMapsError.missingAPIKey
        }
        guard let url = URL(string: "https://places.googleapis.com/v1/places:autocomplete") else {
            throw GoogleMapsError.invalidURL
        }

        var body = AutocompleteRequest(
            input: trimmed,
            languageCode: "es",
            locationBias: nil
        )
        if let origin {
            body.locationBias = .init(
                circle: .init(
                    center: .init(latitude: origin.latitude, longitude: origin.longitude),
                    radius: 30_000
                )
            )
        }

        var request = makeBaseRequest(
            url: url,
            method: "POST",
            fieldMask: "suggestions.placePrediction.placeId,suggestions.placePrediction.text,suggestions.placePrediction.structuredFormat"
        )
        request.httpBody = try JSONEncoder().encode(body)

        let data = try await perform(request)
        let decoded = try JSONDecoder().decode(AutocompleteResponse.self, from: data)
        return (decoded.suggestions ?? []).compactMap { suggestion in
            guard let prediction = suggestion.placePrediction else { return nil }
            let primary = prediction.structuredFormat?.mainText?.text ?? prediction.text?.text ?? ""
            let secondary = prediction.structuredFormat?.secondaryText?.text ?? ""
            let full = prediction.text?.text ?? primary
            return PlaceSuggestion(
                id: prediction.placeId,
                primaryText: primary,
                secondaryText: secondary,
                fullText: full
            )
        }
    }

    // MARK: - Places API (New): Place Details

    public func fetchPlaceCoordinate(placeId: String) async throws -> (name: String, coordinate: Coordinate) {
        guard !apiKey.isEmpty, apiKey != "REEMPLAZAR_CON_TU_API_KEY" else {
            throw GoogleMapsError.missingAPIKey
        }
        guard let encodedId = placeId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "https://places.googleapis.com/v1/places/\(encodedId)") else {
            throw GoogleMapsError.invalidURL
        }

        let request = makeBaseRequest(
            url: url,
            method: "GET",
            fieldMask: "id,displayName,location"
        )

        let data = try await perform(request)
        let details = try JSONDecoder().decode(PlaceDetailsResponse.self, from: data)
        guard let location = details.location else {
            throw GoogleMapsError.noResultsFound
        }
        let name = details.displayName?.text ?? "Destino"
        return (name, Coordinate(latitude: location.latitude, longitude: location.longitude))
    }

    // MARK: - Routes API v2: Compute Routes

    public func computeRoute(
        from origin: Coordinate,
        to destination: Coordinate,
        destinationName: String
    ) async throws -> RoutePayload {
        guard !apiKey.isEmpty, apiKey != "REEMPLAZAR_CON_TU_API_KEY" else {
            throw GoogleMapsError.missingAPIKey
        }
        guard let url = URL(string: "https://routes.googleapis.com/directions/v2:computeRoutes") else {
            throw GoogleMapsError.invalidURL
        }

        let body = ComputeRoutesRequest(
            origin: .init(location: .init(latLng: .init(latitude: origin.latitude, longitude: origin.longitude))),
            destination: .init(location: .init(latLng: .init(latitude: destination.latitude, longitude: destination.longitude))),
            travelMode: "DRIVE",
            routingPreference: "TRAFFIC_AWARE_OPTIMAL",
            computeAlternativeRoutes: false,
            languageCode: "es",
            units: "METRIC"
        )

        let fieldMask = [
            "routes.duration",
            "routes.staticDuration",
            "routes.distanceMeters",
            "routes.polyline.encodedPolyline",
            "routes.legs.steps.navigationInstruction",
            "routes.legs.steps.distanceMeters",
            "routes.legs.steps.staticDuration",
            "routes.legs.steps.startLocation",
            "routes.legs.steps.endLocation"
        ].joined(separator: ",")

        var request = makeBaseRequest(url: url, method: "POST", fieldMask: fieldMask)
        request.httpBody = try JSONEncoder().encode(body)

        let data = try await perform(request)
        return try Self.parseComputeRoutesResponse(
            data: data,
            origin: origin,
            destination: destination,
            destinationName: destinationName
        )
    }

    public static func parseComputeRoutesResponse(
        data: Data,
        origin: Coordinate,
        destination: Coordinate,
        destinationName: String
    ) throws -> RoutePayload {
        let response = try JSONDecoder().decode(ComputeRoutesResponse.self, from: data)
        guard let route = response.routes?.first else {
            throw GoogleMapsError.noResultsFound
        }

        let encoded = route.polyline?.encodedPolyline ?? ""
        let points = PolylineDecoder.decode(encoded)
        let durationSec = parseDurationSeconds(route.duration)
        let staticDurationSec = parseDurationSeconds(route.staticDuration)

        let rawSteps = route.legs?.first?.steps ?? []
        let steps: [RouteStep] = rawSteps.enumerated().compactMap { idx, step in
            guard let start = step.startLocation?.latLng,
                  let end = step.endLocation?.latLng else {
                return nil
            }
            let instruction = step.navigationInstruction?.instructions ?? "Continúa por la ruta"
            let maneuver = step.navigationInstruction?.maneuver ?? "STRAIGHT"
            return RouteStep(
                id: "step-\(idx)",
                instruction: instruction,
                maneuver: maneuver,
                distanceMeters: step.distanceMeters ?? 0,
                durationSeconds: parseDurationSeconds(step.staticDuration),
                startLocation: Coordinate(latitude: start.latitude, longitude: start.longitude),
                endLocation: Coordinate(latitude: end.latitude, longitude: end.longitude)
            )
        }

        return RoutePayload(
            destinationName: destinationName,
            origin: origin,
            destination: destination,
            distanceMeters: route.distanceMeters ?? 0,
            durationSeconds: durationSec,
            staticDurationSeconds: staticDurationSec,
            polylinePoints: points,
            steps: steps
        )
    }

    // MARK: - Helpers

    private func makeBaseRequest(url: URL, method: String, fieldMask: String) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "X-Goog-Api-Key")
        request.setValue(fieldMask, forHTTPHeaderField: "X-Goog-FieldMask")
        request.setValue(bundleIdentifier, forHTTPHeaderField: "X-Ios-Bundle-Identifier")
        return request
    }

    private func perform(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw GoogleMapsError.decodingFailed
        }
        guard (200..<300).contains(http.statusCode) else {
            let bodyText = String(data: data, encoding: .utf8) ?? "Sin detalles"
            throw GoogleMapsError.invalidResponse(statusCode: http.statusCode, message: bodyText)
        }
        return data
    }

    private static func parseDurationSeconds(_ value: String?) -> Int {
        guard let value, value.hasSuffix("s") else { return 0 }
        return Int(Double(value.dropLast()) ?? 0)
    }
}

// MARK: - Google APIs DTOs

private struct AutocompleteRequest: Encodable {
    let input: String
    let languageCode: String
    var locationBias: LocationBias?

    struct LocationBias: Encodable {
        let circle: Circle
        struct Circle: Encodable {
            let center: LatLngDTO
            let radius: Double
        }
    }
}

private struct LatLngDTO: Codable {
    let latitude: Double
    let longitude: Double
}

private struct AutocompleteResponse: Decodable {
    let suggestions: [Suggestion]?

    struct Suggestion: Decodable {
        let placePrediction: PlacePrediction?
    }

    struct PlacePrediction: Decodable {
        let placeId: String
        let text: TextValue?
        let structuredFormat: StructuredFormat?
    }

    struct StructuredFormat: Decodable {
        let mainText: TextValue?
        let secondaryText: TextValue?
    }

    struct TextValue: Decodable {
        let text: String
    }
}

private struct PlaceDetailsResponse: Decodable {
    let id: String?
    let displayName: DisplayName?
    let location: LatLngDTO?

    struct DisplayName: Decodable {
        let text: String
    }
}

private struct ComputeRoutesRequest: Encodable {
    let origin: Waypoint
    let destination: Waypoint
    let travelMode: String
    let routingPreference: String
    let computeAlternativeRoutes: Bool
    let languageCode: String
    let units: String

    struct Waypoint: Encodable {
        let location: LocationWrapper
    }

    struct LocationWrapper: Encodable {
        let latLng: LatLngDTO
    }
}

private struct ComputeRoutesResponse: Decodable {
    let routes: [RouteDTO]?

    struct RouteDTO: Decodable {
        let distanceMeters: Int?
        let duration: String?
        let staticDuration: String?
        let polyline: PolylineDTO?
        let legs: [LegDTO]?
    }

    struct PolylineDTO: Decodable {
        let encodedPolyline: String?
    }

    struct LegDTO: Decodable {
        let steps: [StepDTO]?
    }

    struct StepDTO: Decodable {
        let distanceMeters: Int?
        let staticDuration: String?
        let navigationInstruction: NavigationInstructionDTO?
        let startLocation: LocationHolder?
        let endLocation: LocationHolder?
    }

    struct NavigationInstructionDTO: Decodable {
        let maneuver: String?
        let instructions: String?
    }

    struct LocationHolder: Decodable {
        let latLng: LatLngDTO?
    }
}
