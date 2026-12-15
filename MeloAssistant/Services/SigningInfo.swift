import Foundation

/// Reads the expiry date of the provisioning profile Sideloadly embedded in the app,
/// so the app knows when the free 7-day signature runs out.
enum SigningInfo {
    static var profileExpiry: Date? {
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return nil }
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any] else {
            return nil
        }
        return plist["ExpirationDate"] as? Date
    }

    /// Best known expiry: the profile's own date, otherwise manual install date + 7 days.
    static var expiry: Date? {
        if let p = profileExpiry { return p }
        let manual = UserDefaults.standard.double(forKey: SettingsKey.manualInstallDate)
        if manual > 0 {
            return Date(timeIntervalSince1970: manual).addingTimeInterval(7 * 86400)
        }
        return nil
    }

    static var isAutoDetected: Bool { profileExpiry != nil }

    static var daysLeft: Int? {
        guard let e = expiry else { return nil }
        let cal = Calendar.current
        return cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: e)).day
    }
}
