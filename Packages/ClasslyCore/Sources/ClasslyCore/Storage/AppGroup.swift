import Foundation

/// The App Group shared by the app and the widget.
///
/// Normally the identifier comes from each target's Info.plist
/// (`ClasslyAppGroup = group.$(CLASSLY_BUNDLE_PREFIX).classly`, filled in from
/// project.yml). Sideloading tools (Sideloadly, AltStore, SideStore) re-sign the
/// app with the user's own Apple ID and usually rename the App Group, so the
/// Info.plist value no longer matches. To keep the widget working after
/// re-signing, the group actually granted by the installed provisioning profile
/// is preferred when one is present.
public enum AppGroup {
    public static let infoPlistKey = "ClasslyAppGroup"

    /// The group from Info.plist (what the project was built with).
    public static var configuredIdentifier: String? {
        (Bundle.main.object(forInfoDictionaryKey: infoPlistKey) as? String)?.nonEmpty
    }

    /// The group to use: one granted by the installed profile, else the configured one.
    public static var identifier: String? {
        let granted = ProvisioningProfile.applicationGroups(bundle: .main)
        if let match = bestMatch(configured: configuredIdentifier, granted: granted) {
            return match
        }
        return configuredIdentifier
    }

    /// Picks the granted group that corresponds to the configured one.
    /// Exact match first, then a renamed variant (e.g. `group.x.classly.ABCDE12345`),
    /// then any group mentioning "classly", then the only granted group.
    public static func bestMatch(configured: String?, granted: [String]) -> String? {
        guard !granted.isEmpty else { return nil }
        if let configured {
            if granted.contains(configured) { return configured }
            if let renamed = granted.first(where: { $0.hasPrefix(configured) || configured.hasPrefix($0) }) {
                return renamed
            }
        }
        if let named = granted.first(where: { $0.lowercased().contains("classly") }) { return named }
        return granted.count == 1 ? granted[0] : nil
    }

    /// The store both targets read and write.
    public static func store() -> SharedStore {
        SharedStore.shared(appGroupIdentifier: identifier)
    }
}

/// Reads the entitlements of the profile embedded in a development / ad-hoc
/// build (`embedded.mobileprovision`). App Store builds have no such file.
public enum ProvisioningProfile {
    public static func applicationGroups(bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return applicationGroups(profileData: data)
    }

    /// The profile is a signed CMS blob with a plain XML plist inside; the plist
    /// can be cut out without verifying the signature.
    public static func applicationGroups(profileData data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return [] }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let plist = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else { return [] }
        return groups
    }
}
