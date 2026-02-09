import Foundation

struct KnownLocation: Codable, Identifiable {
    var id: UUID = UUID()
    var name: String
    var latitude: Double
    var longitude: Double
    var radiusMeters: Double = 100

    init(name: String, latitude: Double, longitude: Double, radiusMeters: Double = 100) {
        self.id = UUID()
        self.name = name
        self.latitude = latitude
        self.longitude = longitude
        self.radiusMeters = radiusMeters
    }
}
