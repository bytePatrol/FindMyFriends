import Foundation

enum Haversine {
    static func distance(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadius = 6371000.0

        let dLat = (lat2 - lat1) * .pi / 180
        let dLon = (lon2 - lon1) * .pi / 180

        let a = sin(dLat / 2) * sin(dLat / 2) +
                cos(lat1 * .pi / 180) * cos(lat2 * .pi / 180) *
                sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(1 - a))

        return earthRadius * c
    }

    static func determineState(latitude: Double, longitude: Double, zones: [KnownLocation]) -> String {
        for zone in zones {
            let d = distance(lat1: latitude, lon1: longitude, lat2: zone.latitude, lon2: zone.longitude)
            if d <= zone.radiusMeters {
                return zone.name.lowercased().replacingOccurrences(of: " ", with: "_")
            }
        }
        return "not_home"
    }
}
