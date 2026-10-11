# MX Training

A lap timer for iPhone for motocross and enduro practice. It is free, has no ads and is made to support riders.

## Features

- **Timing** for several riders at once: START/STOP, split times with a live comparison against the best lap, DNF and undo. There is also a full-screen mode where you swipe between riders.
- **Place and conditions:** you take a photo of the place, and the app reads the location and the weather (Open-Meteo) and interprets the photo with Vision. From that it suggests conditions and a title.
- **Tracks** with a photo and a description. Tracks are recognised the next time you ride at the same place.
- **Results:** lap times, best and average, comparison with last time, sector times and ideal lap.
- **Session description** written automatically when the session ends, with Apple Intelligence where available and a built-in template otherwise.
- **Sharing** as a PDF, as a CSV or as an `.mxtraining` file that others with the app can open.
- **MX icons** for the riders, a moving background, and Swedish and English localization.

All data is stored locally on the phone, and there is no account.

## Building

- Xcode 26 or later. The app requires iOS 17 and runs on iPhone only.
- Open `MXTraining.xcodeproj` and run the **MXTraining** scheme.

## Localization

The source language is English. Swedish is a translation in the String Catalogs (`Localizable.xcstrings` and `InfoPlist.xcstrings`). Devices set to any language other than Swedish get English.

## Structure

| Path | Contents |
|---|---|
| `MXTraining/` | SwiftUI source, assets, background videos, translations (`*.xcstrings`) and `PrivacyInfo.xcprivacy` |
| `MXTraining/Views/` | The screens |
| `MXTraining-Info.plist` | File type for shared sessions (`.mxtraining`) |
| `AppStore/` | App Store metadata, privacy policy, checklist, App Review reply, screenshots and header images (sv/en) |

## Screenshot mode (Debug only)

Launch arguments that open a specific view directly, for taking screenshots:

- `-demoRoute results|compare`
- `-demoTrack <index>`
- `-demoFocus <rider>`

Weather data: [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0).
