# Amana for iOS

A native iPhone app around the same page as the web version (`../index.html`).
The page provides the screens, the plan and the greeting text. Native code handles
the parts a web page can't do reliably on iPhone:

- **Playback with the screen locked:** the spoken greeting, then each ayah, with lock-screen and headphone controls. It stops at the block's time limit, and bedtime fades out at the end.
- **Reminders at each block's time**, even when the app is closed. The "Bismillah ▶" button on a reminder starts that block straight away.
- **Spoken greeting** with the iPhone's built-in voices, choosing Premium or Enhanced voices first.
- **Location for prayer times:** the app asks for location access each time it opens or returns to the front, then passes the location to the page. The page works out the day's prayer times and when each block starts.

## Build and run

1. Install Xcode from the App Store. The project target is iOS 16 or newer.
2. Generate the project, which needs [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`):
   ```sh
   cd ios && xcodegen
   ```
3. Open `Amana.xcodeproj`. Under **Signing & Capabilities**, choose your team, and change the bundle ID (`com.karlsie.amana`) if needed.
4. Run on an iPhone. Background audio, reminders and the location prompt are best tested on a real device, not the simulator. In the simulator, set a location under **Features › Location**.

`index.html` is copied into the app when it's built, so after you edit it, build again.

## How the page and the app talk

| Page → app (`window.webkit.messageHandlers.amana`) | What it does |
| --- | --- |
| `ready` | The page has loaded. The app asks for notification permission on first launch, and asks for location every time. |
| `play` | Starts a block with its tracks, time limit, greeting text and voice settings |
| `control` | `toggle`, `next`, `prev` or `stop` from the page's player bar |
| `schedule` | The next 7 days of reminders, at each day's prayer-based times. These replace any already scheduled. |
| `requestPermission` | The **Allow notifications** button in Settings |
| `requestLocation({openSettings})` | The **Use my location** button; opens iOS Settings if location was turned off |

| App → page (`window.amanaNative`) | What it does |
| --- | --- |
| `state({i, elapsed, playing, greeting, done, message, error})` | Updates the player bar |
| `openBlock(index, start)` | A reminder was tapped |
| `permission("granted" \| "denied" \| "default")` | Shows the status in Settings |
| `location(lat, lng, name)` / `locationDenied()` | The device's location, for prayer times. The app asks on every launch and each time it returns to the front. |

In a normal browser none of this exists, so the page uses its own audio, reminders and `navigator.geolocation` instead.

## Limits

- Reminders are scheduled 7 days ahead and refreshed whenever the app is opened. If the app isn't opened for a week, they stop until the next launch.
- Prayer times update only when the app is opened. If you travel without opening it, reminders keep the previous location's times.
- If location access is turned off, iOS won't ask again. Turn it back on in **Settings › Amana › Location**, or tap **Use my location** in the app to go there.
- Recitation streams from everyayah.com, so it needs an internet connection.
- Saved settings live in the app's web storage. Deleting the app clears them.
