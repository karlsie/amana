# Amana

Amana is a daily Quran listening companion for memorizing (hifz) and reviewing. It plans five short listening blocks across the day, one after each daily prayer, plays the recitation ayah by ayah, and reminds you when each block is due.

**Try it:** https://karlsie.github.io/amana/

It comes in two forms that share the same page:

- **Web app:** a single `index.html` file that runs in any modern browser, with no build step and no dependencies.
- **iOS app:** a small native iPhone wrapper (in `ios/`) that shows the same page. It adds playback with the screen locked, reliable reminders and the device's location for prayer times.

## What the app does

### The daily blocks

Each day has five blocks, one after each of the five daily prayers. You can change each block's time, length, days and reciter, or turn it off.

| Block | Default time | What it plays |
| --- | --- | --- |
| New ayat (sabaq) | 15 min after Fajr | This week's new ayat, repeated to memorize them. Thursday consolidates the week, and Friday plays Al-Kahf. |
| Recent review | 15 min after Dhuhr | Everything memorized so far in the plan |
| Older review / listen ahead | 15 min after Asr | Juz 30, alternating each day: An-Naba' to Al-Balad, then Ash-Shams to An-Nas |
| Calm and mood | 15 min after Maghrib | A four-week cycle of themed passages, such as "After hardship comes ease" and "Hope after loss" |
| Bedtime | 30 min after Isha | Ayat al-Kursi, the end of Al-Baqarah, the three Quls three times, Al-Mulk, As-Sajdah and Al-Kafirun, then today's ayat. The volume fades out at the end. |

Every listening opens with Al-Fatihah, unless the block already starts with it. A block can also be set to **My own** and given its own list of passages.

### Prayer times

By default, block times follow the prayer times where the app is opened:

- **Location:** the app asks for your location each time it opens. In the iOS app, choosing "Allow Once" means you're asked again next time. The location is only used on the device to work out prayer times.
- **Calculation:** prayer times are calculated on the device for each day, so they shift with the seasons. In **Settings**, you can choose the calculation method and the Asr convention:
  - Muslim World League (default)
  - ISNA (North America)
  - Egyptian General Authority
  - Umm al-Qura, Makkah
  - Karachi
  - Kemenag Indonesia / MUIS / JAKIM
- **Override:** setting a block's time by hand in **Schedule** replaces its prayer time. Turn on **Follow [prayer] time** to go back.
- **No location:** if no location is available, blocks use their set times: 05:15, 12:30, 15:45, 18:00 and 21:00.

Times use the phone's time zone. Far from the equator in summer, Fajr or Isha may not occur, and the block uses its set time instead.

### The 12-week plan

The plan starts from the end of the Quran and works back through Juz 30 (An-Nas, Al-Falaq, Al-Ikhlas, …), adding Ayat al-Kursi and the end of Al-Baqarah along the way. It then continues with Al-Bayyinah to Ad-Duha.

The daily total is 123 minutes, and each new ayah repeats 7 times.

### Greetings and labels

Each block starts with a short spoken greeting, read aloud by the device's text-to-speech voice. The greeting includes your name and a daily label such as an aspiration to live up to. You choose which labels to use in the **Labels** tab. The text is available in English, Bahasa Indonesia and Arabic, and the Arabic is adjusted for masculine or feminine address.

### Reciters

Recitation streams from [everyayah.com](https://everyayah.com), so an internet connection is needed. You can choose from these reciters:

- Al-Husary, teaching (slow, for memorizing)
- Al-Husary, murattal
- Mishary Alafasy
- Al-Minshawi, murattal
- Abdul Basit, murattal
- Saad Al-Ghamdi
- Maher Al-Muaiqly
- Abdullah Basfar

### Screens

| Tab | What's on it |
| --- | --- |
| **Today** | Today's prayer times, a preview of the next reminder, today's blocks with **Bismillah ▶** buttons, and plan progress. A player bar docks at the bottom. |
| **Schedule** | Each block's time (following its prayer or set by hand), length, days and what it plays |
| **Labels** | The daily labels to rotate through |
| **Settings** | Your name, plan progress, prayer time location and method, reminders and language, reciters, and reset |

Settings, including your last known location, are saved in the browser's local storage under the key `amana`. Nothing is sent to a server.

## Repository layout

```
amana/
├── index.html            The whole web app: HTML, CSS and JavaScript in one file
├── ios/                  The native iPhone app
│   ├── project.yml       XcodeGen spec the Xcode project is generated from
│   ├── Amana.xcodeproj   The generated Xcode project
│   ├── README.md         iOS build steps and the page ↔ app message reference
│   └── Amana/
│       ├── AmanaApp.swift    App entry point; handles taps on reminders
│       ├── WebView.swift     Loads index.html from the app bundle
│       ├── Bridge.swift      Passes messages between the page and native code
│       ├── Player.swift      Native playback: greeting, ayat, lock-screen controls
│       ├── Reminders.swift   Schedules local notifications for each block
│       ├── Location.swift    Gets the device's location for prayer times
│       ├── Info.plist
│       └── Assets.xcassets   App icon and launch color
└── .gitignore
```

## Code walkthrough

### `index.html`

All the code is in one file, in this order:

1. **Styles:** a single narrow column like a phone app, with a sticky header, the block list and a docked player.
2. **Data:**
   - `SURAH`: the name, Arabic name and ayah count of all 114 surahs.
   - `S`: every user-facing string in English, Indonesian and Arabic, including greetings, labels and notification text.
   - `RECITERS` and `audioUrl()`: the reciter list and the everyayah.com URLs for each ayah.
3. **Plan:** `BASE_WEEKS` and `ADULT_PLAN` (the 12 weeks), `CALM` (the four themed weeks), `PROFILE` (minutes per block and repeats), `BLOCK_DEFS` (the five blocks, each with its prayer and how many minutes after it) and `PRAYER_METHODS` (the calculation methods).
4. **State:** `st` is loaded from and saved to `localStorage`. `planWeek()` works out the current week from the start date. Each block has `time` (its own time) and `auto` (whether it follows its prayer).

   **Prayer times:**
   - `prayerTimes(date)` calculates the day's times from `st.loc`, using the sun's position for the date and the chosen method's twilight angles.
   - `blockTime(block, date)` gives a block's start time: its prayer time plus the offset, or its own `time` if it's overridden or there's no location yet.
   - Every screen, the in-page reminder and the native reminder schedule read times through `blockTime`.
5. **What plays:**
   - `blockContent(block, date)` decides what a block plays on a given day.
   - `buildQueue()` turns that into a list of ayat, adding the opening Al-Fatihah, the basmala and the repeats.
6. **Notification text:** builds each reminder's title and body in the chosen language.
7. **Player:**
   - `startBlock()` speaks the greeting with `speechSynthesis`, then plays the queue through an `<audio>` element.
   - Playback stops at the block's time limit, and bedtime fades out at the end.
8. **Screens:** `renderToday`, `renderSchedule`, `renderLabels` and `renderSettings` each redraw their tab.
9. **Location:** `requestLocation()` asks the browser for the location (`navigator.geolocation`), or the app inside iOS. `setLocation()` saves it and redraws the screen.
10. **iOS bridge:**
   - When the page runs inside the iOS app (`NATIVE` is true), it hands playback, reminders and location to native code instead.
   - Reminders for the next 7 days are sent whenever settings change.

### iOS app (`ios/`)

The app is a SwiftUI shell around a `WKWebView`:

- **`WebView.swift`** serves the bundled `index.html` from a fixed `amana://localhost` address. A fixed address means the page's saved settings persist between launches.
- **`Bridge.swift`** receives messages from the page (`ready`, `play`, `control`, `schedule`, `requestPermission`, `requestLocation`). It sends back the player state, reminder taps, permission status and location through `window.amanaNative`.
- **`Player.swift`** plays a block with `AVQueuePlayer` and `AVSpeechSynthesizer`, choosing Premium or Enhanced voices first. It keeps playing with the screen locked and works with the lock-screen and headphone controls.
- **`Reminders.swift`** schedules local notifications. A reminder's **Bismillah ▶** button opens the app and starts that block.
- **`Location.swift`** uses Core Location to ask for location access on every launch and each time the app returns to the front. It then sends a city-level location and place name to the page. If access is turned off, the page's **Use my location** button opens iOS Settings.

For the full message reference and the app's limits, see [`ios/README.md`](ios/README.md).

## Running it

### Web

- **Local preview:** from the repository root, run `python3 -m http.server 8000`, then open `http://localhost:8000/`. Serving on localhost is the recommended setup because browser geolocation and notifications require a secure context or supported browser permissions; opening `index.html` directly may not expose those features in every browser.
- **Browser permissions:** allow location and notifications in **Settings** after serving the page. The notification permission is separate from the in-page reminder timer.
- **Hosting:** the live site is published by GitHub Pages from the `main` branch.
- **Reminders:** browser reminders only fire while the page is open. A notification is shown once per block per day when the page is running and notification permission is granted.

### iOS

1. Install Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`).
2. Generate the project:
   ```sh
   cd ios && xcodegen
   ```
3. Open `Amana.xcodeproj`, then set your team under **Signing & Capabilities**.
4. Run on an iPhone. Background audio, reminders and the location prompt are best tested on a real device.

`index.html` is copied into the app at build time, so rebuild after editing it.
