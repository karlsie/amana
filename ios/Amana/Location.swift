import CoreLocation
import UIKit

/// Finds where the app is opened so the page can work out that day's prayer times.
/// Asks every time the app opens or comes back to the front: if the user chose "Allow Once" (or hasn't
/// decided), iOS shows its permission prompt again.
final class Location: NSObject, CLLocationManagerDelegate {
    static let shared = Location()

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var wantsFix = false

    private override init() {
        super.init()
        manager.delegate = self
        // A city-level fix is plenty for prayer times and arrives quickly.
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        NotificationCenter.default.addObserver(self, selector: #selector(cameToForeground),
                                               name: UIApplication.willEnterForegroundNotification, object: nil)
    }

    /// Asks for permission if needed, then sends one location fix to the page.
    /// `openSettings`: the user tapped the page's button after turning location off, so open iOS Settings.
    func request(openSettings: Bool = false) {
        wantsFix = true
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            Bridge.shared.sendLocationDenied()
            if openSettings, let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        @unknown default:
            break
        }
    }

    @objc private func cameToForeground() { request() }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard wantsFix, manager.authorizationStatus != .notDetermined else { return }
        request()
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard wantsFix, let location = locations.last else { return }
        wantsFix = false
        let coordinate = location.coordinate
        // Send the coordinates straight away; the place name follows if it can be looked up.
        Bridge.shared.sendLocation(latitude: coordinate.latitude, longitude: coordinate.longitude, name: nil)
        geocoder.reverseGeocodeLocation(location) { placemarks, _ in
            guard let place = placemarks?.first, let name = place.locality ?? place.administrativeArea else { return }
            DispatchQueue.main.async {
                Bridge.shared.sendLocation(latitude: coordinate.latitude, longitude: coordinate.longitude, name: name)
            }
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        // With no fix the page keeps using the last known location.
        if (error as? CLError)?.code == .denied { Bridge.shared.sendLocationDenied() }
        wantsFix = false
    }
}
