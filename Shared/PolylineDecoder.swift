import Foundation

public enum PolylineDecoder: Sendable {
    /// Decodifica una polilínea codificada de Google Maps (precisión 1e-5) en coordenadas.
    public static func decode(_ encodedPolyline: String) -> [Coordinate] {
        guard !encodedPolyline.isEmpty else { return [] }

        let bytes = Array(encodedPolyline.utf8)
        var index = 0
        var lat: Int32 = 0
        var lng: Int32 = 0
        var coordinates: [Coordinate] = []

        while index < bytes.count {
            guard let deltaLat = nextSignedValue(bytes: bytes, index: &index),
                  let deltaLng = nextSignedValue(bytes: bytes, index: &index) else {
                break
            }

            lat &+= deltaLat
            lng &+= deltaLng

            coordinates.append(
                Coordinate(
                    latitude: Double(lat) / 1e5,
                    longitude: Double(lng) / 1e5
                )
            )
        }

        return coordinates
    }

    private static func nextSignedValue(bytes: [UInt8], index: inout Int) -> Int32? {
        var result: Int32 = 0
        var shift: Int32 = 0

        while index < bytes.count {
            let byte = Int32(bytes[index]) - 63
            index += 1
            result |= (byte & 0x1F) << shift
            shift += 5

            if byte < 0x20 {
                let delta = (result & 1) != 0 ? ~(result >> 1) : (result >> 1)
                return delta
            }
        }

        return nil
    }
}
