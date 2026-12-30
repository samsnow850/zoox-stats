# Zoox Stats

An unofficial SwiftUI app for exploring Zoox ride history.

Open `ios/Zoox Stats.xcodeproj` in Xcode and select the **Zoox Stats** scheme.

On **Overview** or **Stats**, tap **All time** to choose a year, a single day, a date range, or **UNR Winter Break** (December 14, 2026 through January 18, 2027). Both tabs share the selection until you quit the app. Each ride counts on its local pickup date, including the first and last days of the range. The preset dates live in `ios/Zoox Stats/Core/RidePeriod.swift`.

To try the map without signing in, open **Map → Zones** or **Map → Live → See a demo**. For history and stats, use **Import a ride file** on an empty Overview. Run `ios/Tests/run.sh` to check ride calculations in Pacific and Eastern time.

Before building, restore your private `ios/Zoox Stats/Core/ZooxSecrets.swift` or copy `ZooxSecrets.swift.example` to that path. The file is ignored by Git. Fill in the four Firebase values for sign-in and a public Mapbox token (`pk.`) for maps. Keep secret Mapbox tokens out of distributed app builds.

Open **Settings → Open Zoox** to preview simulated trips.

**Help → Call us → Call** opens the phone dialer for a real call to Zoox support at 1-888-477-5055.

Use **Help → Ride preview** to jump between stages or pause the simulation. Tap **SS → Settings → Return to Zoox Stats** to leave. Payment choices and wheelchair preferences last only for the preview session. Maps render with Mapbox; place searches and route estimates use Apple MapKit.

### Preview photo sources

The emergency call button and door handle photos come from pages 23 and 28 of the [Zoox Rider Manual](https://zoox.com/common/files/global-202612-3-zoox-rider-manual.pdf). Additional Zoox photos illustrate [ZooxCast](https://zoox.com/assets/1790804148-lv-202503-zoox-riders-evening-interior-4x5.png), [Find My Zoox](https://zoox.com/assets/1772498632-sf-202603-zoox-woman-man-hailing-robotaxi-1x1-png.png), [riding with children](https://zoox.com/assets/1740162696-d1_ext-family-freestyle_152263_alt.png), and [the cabin](https://zoox.com/assets/1738796925-23_05_17_shot-10-8747_150dpi.png).

Rider mode uses two static instances of [DM Sans](https://github.com/google/fonts/tree/main/ofl/dmsans) under the SIL Open Font License. The bundled Rider Sans fonts use weight 425 at optical size 14 and weight 650 at optical size 32. The license is in `ios/Zoox Stats/Fonts/OFL-DMSans.txt`.
