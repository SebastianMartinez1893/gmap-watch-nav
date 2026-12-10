import CoreLocation
import Foundation

public struct Coordinate: Codable, Sendable, Equatable, Hashable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public init(_ coordinate: CLLocationCoordinate2D) {
        self.latitude = coordinate.latitude
        self.longitude = coordinate.longitude
    }

    public var clCoordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    public func distance(to other: Coordinate) -> CLLocationDistance {
        let a = CLLocation(latitude: latitude, longitude: longitude)
        let b = CLLocation(latitude: other.latitude, longitude: other.longitude)
        return a.distance(from: b)
    }
}

public struct PlaceSuggestion: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let primaryText: String
    public let secondaryText: String
    public let fullText: String

    public init(id: String, primaryText: String, secondaryText: String, fullText: String) {
        self.id = id
        self.primaryText = primaryText
        self.secondaryText = secondaryText
        self.fullText = fullText
    }
}

public struct RouteStep: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let instruction: String
    public let maneuver: String
    public let distanceMeters: Int
    public let durationSeconds: Int
    public let startLocation: Coordinate
    public let endLocation: Coordinate

    public init(
        id: String,
        instruction: String,
        maneuver: String,
        distanceMeters: Int,
        durationSeconds: Int,
        startLocation: Coordinate,
        endLocation: Coordinate
    ) {
        self.id = id
        self.instruction = instruction
        self.maneuver = maneuver
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.startLocation = startLocation
        self.endLocation = endLocation
    }

    public var formattedDistance: String {
        if distanceMeters >= 1000 {
            return String(format: "%.1f km", Double(distanceMeters) / 1000.0)
        }
        return "\(distanceMeters) m"
    }
}

public struct RoutePayload: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let destinationName: String
    public let origin: Coordinate
    public let destination: Coordinate
    public let distanceMeters: Int
    public let durationSeconds: Int
    public let staticDurationSeconds: Int
    public let polylinePoints: [Coordinate]
    public let steps: [RouteStep]
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        destinationName: String,
        origin: Coordinate,
        destination: Coordinate,
        distanceMeters: Int,
        durationSeconds: Int,
        staticDurationSeconds: Int,
        polylinePoints: [Coordinate],
        steps: [RouteStep],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.destinationName = destinationName
        self.origin = origin
        self.destination = destination
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.staticDurationSeconds = staticDurationSeconds
        self.polylinePoints = polylinePoints
        self.steps = steps
        self.createdAt = createdAt
    }

    public var formattedDistance: String {
        if distanceMeters >= 1000 {
            return String(format: "%.1f km", Double(distanceMeters) / 1000.0)
        }
        return "\(distanceMeters) m"
    }

    public var formattedDuration: String {
        let totalMinutes = max(1, Int(round(Double(durationSeconds) / 60.0)))
        if totalMinutes >= 60 {
            let hours = totalMinutes / 60
            let mins = totalMinutes % 60
            return mins == 0 ? "\(hours) h" : "\(hours) h \(mins) min"
        }
        return "\(totalMinutes) min"
    }

    public var trafficDelayMinutes: Int {
        let diff = durationSeconds - staticDurationSeconds
        return max(0, Int(round(Double(diff) / 60.0)))
    }
}
