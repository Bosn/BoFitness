import SwiftUI

/// Reflects the expiry of the installed development build on each opening.
struct ProvisioningReminder: ViewModifier {
    @State private var showReminder = false

    func body(content: Content) -> some View {
        content
            .task { checkExpiration() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                checkExpiration()
            }
            .alert(L("Development signing expires soon"), isPresented: $showReminder) {
                Button(L("OK")) {}
            } message: {
                if let expiry = DevelopmentProvisioning.expiry {
                    Text(verbatim: String(format: L("BoFit expires on %@. Install it again from Xcode to renew signing."),
                                          displayDate(expiry)))
                }
            }
    }

    private func checkExpiration() {
        guard let expiry = DevelopmentProvisioning.expiry else { return }
        showReminder = (0...(48 * 60 * 60)).contains(expiry.timeIntervalSinceNow)
    }
}

private enum DevelopmentProvisioning {
    static let expiry: Date? = {
        #if targetEnvironment(simulator)
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-BoFitUITesting"),
           let option = arguments.firstIndex(of: "-BoFitProvisioningHours"),
           arguments.indices.contains(option + 1), let hours = Double(arguments[option + 1]),
           let plist = try? PropertyListSerialization.data(fromPropertyList: [
               "Entitlements": ["get-task-allow": true],
               "ExpirationDate": Date.now.addingTimeInterval(hours * 60 * 60)
           ], format: .xml, options: 0) {
            return profileExpiry(in: Data([0x30, 0x82]) + plist + Data([0x00]))
        }
        #endif
        let bundle = Bundle.main
        guard let main = profileExpiry(in: bundle.bundleURL) else { return nil }
        let folders = [bundle.builtInPlugInsURL, bundle.bundleURL.appendingPathComponent("Watch")]
        let embedded = folders.compactMap { $0 }.flatMap {
            (try? FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil)) ?? []
        }
        return ([main] + embedded.filter { ["appex", "app"].contains($0.pathExtension) }
            .compactMap(profileExpiry(in:))).min()
    }()

    private static func profileExpiry(in bundle: URL) -> Date? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")) else { return nil }
        return profileExpiry(in: data)
    }

    // Xcode development profiles currently embed an XML plist in the signed envelope.
    // This is informational. iOS handles enforcement, and an unavailable date simply hides the reminder.
    private static func profileExpiry(in profile: Data) -> Date? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.upperBound..<profile.endIndex),
              let plist = try? PropertyListSerialization.propertyList(from: profile.subdata(in: start.lowerBound..<end.upperBound),
                                                                       options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              entitlements["get-task-allow"] as? Bool == true else { return nil }
        return plist["ExpirationDate"] as? Date
    }
}
