// SPDX-License-Identifier: GPL-3.0-or-later
import CoreLocation
import Observation

/// One position when asked, and the compass while a view shows it. Nothing is stored or sent from here.
@MainActor @Observable
final class Locator: NSObject, @preconcurrency CLLocationManagerDelegate {
    private(set) var busy = false
    private(set) var problem: String?
    /// Device direction in degrees from true north.
    private(set) var heading: Double?
    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private var found: ((Double, Double) -> Void)?

    override init() { super.init(); manager.delegate = self; manager.desiredAccuracy = kCLLocationAccuracyKilometer }

    func locate(_ done: @escaping (Double, Double) -> Void) {
        found = done; problem = nil; busy = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: fail("Location access is off. Turn it on in Settings, or type the coordinates.")
        default: manager.requestLocation()
        }
    }
    private func fail(_ s: String) { busy = false; found = nil; problem = s }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard busy else { return }
        switch m.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: fail("Location access is off. Turn it on in Settings, or type the coordinates.")
        default: m.requestLocation()
        }
    }
    func locationManager(_ m: CLLocationManager, didUpdateLocations l: [CLLocation]) {
        guard let c = l.last?.coordinate, busy else { return }
        busy = false; found?(c.latitude, c.longitude); found = nil
    }
    func locationManager(_ m: CLLocationManager, didFailWithError e: Error) { if busy { fail("No position found. Try again outdoors, or type the coordinates.") } }

    #if os(iOS)
    var hasCompass: Bool { CLLocationManager.headingAvailable() }
    func startCompass() { manager.startUpdatingHeading() }
    func stopCompass() { manager.stopUpdatingHeading(); heading = nil }
    /// True north needs a position; without one the reading is refused instead of showing magnetic north.
    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) { heading = h.trueHeading >= 0 && h.headingAccuracy >= 0 ? h.trueHeading : nil }
    #endif
}
