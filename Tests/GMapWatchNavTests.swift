import XCTest

final class GMapWatchNavTests: XCTestCase {
    func testPolylineDecoderOfficialExample() {
        // Polilínea de ejemplo oficial de Google Maps Documentation
        let encoded = "_p~iF~ps|U_ulLnnqC_mqNvxq`@"
        let points = PolylineDecoder.decode(encoded)

        XCTAssertEqual(points.count, 3)
        XCTAssertEqual(points[0].latitude, 38.5, accuracy: 0.00001)
        XCTAssertEqual(points[0].longitude, -120.2, accuracy: 0.00001)
        XCTAssertEqual(points[1].latitude, 40.7, accuracy: 0.00001)
        XCTAssertEqual(points[1].longitude, -120.95, accuracy: 0.00001)
        XCTAssertEqual(points[2].latitude, 43.252, accuracy: 0.00001)
        XCTAssertEqual(points[2].longitude, -126.453, accuracy: 0.00001)
    }

    func testRoutePayloadFormattingAndCodableRoundTrip() throws {
        let payload = RoutePayload(
            destinationName: "Parque de la 93, Bogotá",
            origin: Coordinate(latitude: 4.6097, longitude: -74.0817),
            destination: Coordinate(latitude: 4.6767, longitude: -74.0483),
            distanceMeters: 9460,
            durationSeconds: 1620,
            staticDurationSeconds: 1200,
            polylinePoints: [
                Coordinate(latitude: 4.6097, longitude: -74.0817),
                Coordinate(latitude: 4.6767, longitude: -74.0483)
            ],
            steps: [
                RouteStep(
                    id: "step-0",
                    instruction: "Gira a la derecha hacia Cra. 7",
                    maneuver: "TURN_RIGHT",
                    distanceMeters: 450,
                    durationSeconds: 60,
                    startLocation: Coordinate(latitude: 4.6097, longitude: -74.0817),
                    endLocation: Coordinate(latitude: 4.6150, longitude: -74.0800)
                )
            ]
        )

        XCTAssertEqual(payload.formattedDistance, "9.5 km")
        XCTAssertEqual(payload.formattedDuration, "27 min")
        XCTAssertEqual(payload.trafficDelayMinutes, 7)

        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(RoutePayload.self, from: data)
        XCTAssertEqual(decoded, payload)
    }

    func testParseComputeRoutesResponse() throws {
        let json = """
        {
          "routes": [
            {
              "distanceMeters": 3200,
              "duration": "600s",
              "staticDuration": "480s",
              "polyline": {
                "encodedPolyline": "_p~iF~ps|U_ulLnnqC"
              },
              "legs": [
                {
                  "steps": [
                    {
                      "distanceMeters": 320,
                      "staticDuration": "45s",
                      "navigationInstruction": {
                        "maneuver": "TURN_LEFT",
                        "instructions": "Gira a la izquierda en Calle 72"
                      },
                      "startLocation": { "latLng": { "latitude": 4.655, "longitude": -74.061 } },
                      "endLocation": { "latLng": { "latitude": 4.658, "longitude": -74.063 } }
                    }
                  ]
                }
              ]
            }
          ]
        }
        """
        let data = try XCTUnwrap(json.data(using: .utf8))
        let payload = try GoogleMapsService.parseComputeRoutesResponse(
            data: data,
            origin: Coordinate(latitude: 4.655, longitude: -74.061),
            destination: Coordinate(latitude: 4.676, longitude: -74.048),
            destinationName: "Chapinero"
        )

        XCTAssertEqual(payload.distanceMeters, 3200)
        XCTAssertEqual(payload.durationSeconds, 600)
        XCTAssertEqual(payload.trafficDelayMinutes, 2)
        XCTAssertEqual(payload.polylinePoints.count, 2)
        XCTAssertEqual(payload.steps.first?.maneuver, "TURN_LEFT")
    }
}
