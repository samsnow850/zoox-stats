# Zoox Stats

Zoox Stats is an unofficial, open-source iPhone app for exploring your Zoox ride history. See how far you’ve traveled, how much time you’ve spent riding, and which routes you take most often. Tap a trip to see its stops, route, timing, and fare.

Built with SwiftUI for **iOS 17 and later**. This independent project is unaffiliated with Zoox. Version 1.0 is a source release you build in Xcode.

## Explore your rides

- **Overview** shows your totals for a day, a custom date range, or your entire history. Save favorite ranges to revisit them in Stats.
- **Rides** lets you search individual trips, inspect pickup and drop-off details, and share a ride card or text summary.
- **Map** plots routes, frequently visited places, and service areas on Apple Maps. Switch between street and satellite views, jump to a city, or filter by year and account.
- **Stats** breaks down mileage, ride time, fares, streaks, and personal records. Explore monthly trends or open a Wrapped recap. Estimates are marked where trip data is incomplete.
- **Widgets** bring ride totals and goals to your Home Screen. Export your history as a CSV or a PDF recap from **Settings → Rides**.

## Try it without an account

On a Mac with Xcode and an iPhone simulator installed, run these commands in Terminal. The example configuration leaves real Zoox sign-in disabled.

```sh
git clone https://github.com/samsnow850/zoox-stats.git
cd zoox-stats
cp -n ZooxSecrets.swift.example "ios/Zoox Stats/Core/ZooxSecrets.swift"
open "ios/Zoox Stats.xcodeproj"
```

1. Select the **Zoox Stats** scheme, choose an iPhone simulator, and press **⌘R**.
2. Choose **Demo sign-in → Fill demo credentials → Sign in to demo** on Overview or in Settings. Explore 120 fictional rides without SMS or a Zoox account. **Settings → Sign out of demo** discards demo ride edits and returns to your library. The demo uses no live sync and leaves your widgets unchanged.
3. To test file imports separately, drag [examples/rides.csv](examples/rides.csv) into the simulator and save it in Files. On Overview, choose **Import a ride file** and select the CSV.
4. Open **Rides** to inspect two fictional Las Vegas trips. Select **All time** if a date filter hides them. You can also explore **Map → Areas** with an empty library.

To import your own data, use a CSV with a header row like the sample or a JSON array of trip objects. Include coordinates to place stops on the map. You can remove a single trip from its actions menu or clear local history in Settings. A later import or sync can restore a deleted trip.

### Run on an iPhone

In Xcode, choose your signing team and unique bundle identifiers for the app and widget targets. Use the app’s bundle identifier as the prefix for the widget identifier. Set the same App Group on both targets under **Signing & Capabilities** and update `groupId` in [WidgetData.swift](ios/WidgetShared/WidgetData.swift) to match. Select your connected iPhone and run the app.

### Optional account sync

Account sync depends on an undocumented Zoox service that may change or become unavailable. The repository does not include a working service configuration. If you have authorized access, enter the four Firebase values in your local, Git-ignored `ZooxSecrets.swift`. Phone verification and a compatible backend are required. A personal Firebase project alone does not grant access to Zoox ride history.

Under **Settings → Zoox accounts**, connect accounts, sync recent updates, or rescan full histories. File imports, stats, maps, and widgets work without this setup.

## Privacy

Ride history stays in the app’s local library. Session tokens are stored in Keychain. Widgets read shared data through the App Group. When you connect an account, Firebase handles phone verification and Zoox supplies trip data. Apple Maps handles map display, place lookups, and route estimates. During an active ride, location helps calculate speed and remaining distance.

Exports, screenshots, and diagnostics can reveal personal details and locations. Keep credentials, ride histories, and unredacted logs out of commits and issues.

## Contributing

Build the app with the blank configuration above. Run `./ios/Tests/all.sh` from the repository root in a macOS desktop session with Xcode installed. The suite uses local fixtures and mock services for ride calculations, time zones, imports, exports, storage, account sync, live tracking, sign-in forms, and widget rendering. It sends no verification texts.

For UI changes, include reproducible steps and screenshots using fictional data. Describe which simulator or device you tested in your pull request.

## License

The original source code is available under the [MIT License](LICENSE). Bundled fonts have their own [SIL Open Font Licenses](ios/Zoox%20Stats/Fonts). Third-party artwork, trademarks, and map data remain subject to their respective owners’ rights.
