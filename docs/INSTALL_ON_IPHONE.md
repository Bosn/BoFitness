# Install BoFit on your own iPhone

Use Xcode to install a development build directly on your iPhone. The app runs locally and its workout log stays in its sandbox.

1. Open `BoFit.xcodeproj` in Xcode 27.1 or later. Under **Xcode → Settings → Apple Accounts**, add your Apple Account.
2. Click the blue **BoFit** project, select the **BoFit** target, and open **Signing & Capabilities**. Enable **Automatically manage signing** and choose your team. Repeat for **BoFitActivity** using the same team. A free account appears as **Personal Team**. Xcode creates or obtains the required development certificate and provisioning profiles.
3. Connect and unlock the iPhone. Approve **Trust This Computer** if prompted. Select the **BoFit** scheme and your physical iPhone as the run destination. Wait for Xcode to finish preparing the device.
4. When prompted, open **Settings → Privacy & Security → Developer Mode** on the iPhone, enable it, restart, unlock and confirm. The setting becomes available after connecting the device for development. [Apple's Developer Mode instructions](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
5. Click **Run** or press **⌘R**. Xcode installs and opens BoFit. Use the home-screen icon for later workouts. If iOS specifically reports an untrusted developer, follow its prompt under **Settings → General → VPN & Device Management** to trust the development identity. [Run an app on a physical device](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)

A Personal Team provisioning profile expires after seven days. BoFit shows a reminder on opening when a readable development profile is within 48 hours of expiry. Reconnect the phone and run the project from Xcode again to renew the install. Use the same team and bundle identifiers for updates, and keep the existing app installed to retain its local data. **Settings → Export all workouts** creates a portable backup of finished sessions. [Apple's Personal Team limits](https://developer.apple.com/help/account/basics/about-your-developer-account/)

If Xcode reports that an identifier is unavailable, choose a unique app bundle identifier for the BoFit target, and use that identifier plus `.Activity` for the extension. Keep those identifiers for subsequent installs. Both targets must also use the same App Group for the weekly widget. If your team needs a different group identifier, set it in both the shared entitlements file and WeeklyWidgetStorage, then build both targets together.
