# Privacy

HeliosFlow collects nothing.

- **No accounts, analytics, advertising, crash reporting or trackers.** The app contains no third-party code.
- **Your designs stay on your device.** The Apple app keeps them in SwiftData without iCloud. The web app keeps them in the browser's IndexedDB. Deleting the app, or clearing the browser's data for the site, deletes them.
- **Location** is read only when you press "Use my location" or open the compass, and is used on the device to find sunshine, voltage and wiring rules in data that ships with the app. The coordinates are saved in your design, so they are also in files you export.
- **Network.** The Apple app connects only when you press Connect, only to the address of the Victron GX device you typed, and only to read. The web app loads its own files from the site that hosts it and then works offline. The public copy is on GitHub Pages, so GitHub sees ordinary web requests, including your IP address, under its own privacy statement. You can also host the files yourself.
- **Apple's privacy manifest** (`App/PrivacyInfo.xcprivacy`) declares no tracking, no tracking domains and no collected data. It lists one system interface, UserDefaults, for the app's own settings.
