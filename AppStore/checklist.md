# MX Training – App Store checklist

A free app, with no ads and no in-app purchases, made to support motocross and enduro riders.

## Done in the app

- [x] **Privacy manifest** (`PrivacyInfo.xcprivacy`): no tracking, coarse location for app functionality, UserDefaults with reason CA92.1
- [x] **Weather attribution**: "Weather data: Open-Meteo.com" wherever the weather is shown (required by Open-Meteo's CC BY 4.0 licence)
- [x] **iPhone only**: no iPad screenshots needed
- [x] **Encryption**: `ITSAppUsesNonExemptEncryption = NO`, so the export compliance question doesn't have to be answered on every upload
- [x] **Category**: Sports (`LSApplicationCategoryType`)
- [x] **Permission texts** for camera and location, in English and Swedish
- [x] **English and Swedish** throughout the app (English is the source language)
- [x] **App icon** at 1024 × 1024 px without transparency. The rights are the developer's (created by the developer in Grok).
- [x] **Background videos and photos** are the developer's own. The person in them can't be identified, and GPS and other metadata have been removed.
- [x] **The Release build** builds without errors or warnings.
- [x] **No crash risk** from forced unwrapping, only fixed URLs. Only HTTPS is used.
- [x] **The demo-data screenshot mode** exists only in the Debug build and is not shipped to the App Store.

## Open-Meteo (weather)

The free tier covers **non-commercial** use, which a free app with no ads and no in-app purchases meets. The limit is 10,000 calls per day, and the app makes one call per session. If you start charging, show ads or earn sponsorship revenue through the app, you need an API subscription with Open-Meteo, or a switch to Apple's WeatherKit, which is included in the paid developer account.

## Your steps

1. **Join the Apple Developer Program**, USD 99 per year, via the *Apple Developer* app or developer.apple.com.
2. **Switch team in Xcode**: open `MXTraining.xcodeproj` → *Signing & Capabilities* → *Team* and choose your paid team instead of *Personal Team*.
3. **Publish the privacy policy** at a public address, for example GitHub Pages, Google Sites or your own domain.
   - First fill in your email address in `privacy-policy.html`. There are two places: `[din e-postadress]` and `[your email address]`.
4. **Create the app in App Store Connect** (appstoreconnect.apple.com → *Apps* → *+* → *New App*):
   - Platform iOS, name **MX Training**, primary language **Swedish**, bundle ID `se.ladenfors.mxtraining`, SKU `mxtraining-001`
   - If the name is taken, pick a variant, for example "MX Training – Lap Timer". The name under the icon on the Home Screen is not affected.
5. **Fill in the texts** from `appstore-metadata.md`, in Swedish and English. Add English under *Localization*.
6. **Upload the screenshots** from `screenshots/sv` and `screenshots/en` (the 6.9" size).
7. **Fill in App Privacy** as described in `appstore-metadata.md`: *Coarse Location*, plus *Fitness*, *Other User Content*, *Email Address* and *Name* for MX Training Planner.
8. **Age and price**: answer "No/None" to every question in the age rating form, which gives 4+. Set the price to *Free* and choose all countries, or just the ones you want.
9. **Upload the build**: in Xcode, choose *Any iOS Device (arm64)* → *Product* → *Archive* → *Distribute App* → *App Store Connect* → *Upload*.
10. **Test with TestFlight** first if you can. Invite a few people from the club and run a real practice session.
11. **Submit for review**: choose the build under the version, paste the notes for the reviewer and tap *Submit for Review*. The answer usually comes within one to two days.

## Good to know

- **The minimum iOS version is 17.** The compiler has checked that every API exists in iOS 17, but the app has only been run on iOS 27. To be completely sure, test on an older phone via TestFlight, or raise the requirement to iOS 18.
- **Apple Intelligence is optional.** On phones without Apple Intelligence the description is written with a built-in template.
- **Version number**: 1.2 (build 4). Increase the build number (*Build*) before every new upload.
