# MX Training – App Store Connect metadata

Copy the fields into *App Information* and *Version* in App Store Connect. Character limits are given in parentheses and have been checked. The Swedish listing copy is kept in Swedish on purpose.

## Shared

| Field | Value |
|---|---|
| Name | MX Training |
| Bundle ID | se.ladenfors.mxtraining |
| SKU | mxtraining-001 |
| Primary category | Sports |
| Secondary category | Health & Fitness |
| Price | Free |
| Age rating | 4+ (answer "No/None" to every question in the questionnaire) |
| Copyright | © 2026 [your name] |
| Privacy policy URL | https://jladenfors2.github.io/mx-training/ |
| Support-URL | https://jladenfors2.github.io/mx-training/ |

---

## Swedish (sv)

**Subtitle** (max 30)
Tidtagning för MX och enduro

**Promotional text** (max 170)
Ta tid på hela gänget på crossbanan. Mellantider, DNF, idealvarv och resultat som PDF till gruppchatten – och se hur tiderna sjunker från pass till pass.

**Keywords** (max 100)
enduro,motocross,mx,tidtagning,varvtid,stoppur,mellantid,crossbana,träning,sektortid,cross,mc

**Description** (max 4000)
MX Training är appen för dig som vill utveckla din körning. Att köra mot klockan med kompisarna gör träningen roligare – pusha varandra och hitta var tiderna kan plockas ner.

TA TID PÅ ALLA SAMTIDIGT
• Ett stort kort per åkare: tryck för START, tryck igen för STOPP
• Flera åkare ute samtidigt på olika banor
• Mellantider med direkt jämförelse mot åkarens bästa varv
• DNF när någon bryter, ångra om du trycker fel
• Helskärmsläge med jättestora knappar – svep mellan åkarna
• Klockan fortsätter gå även om appen stängs, och skärmen hålls tänd

FOTA PLATSEN – APPEN GÖR RESTEN
• Appen läser av position och väder och tolkar bilden: blött eller torrt, lera, sand, skog, sten, dag eller kväll
• Förslag på titel till dagens pass
• Fota och beskriv varje bana – banorna känns igen nästa gång ni kör på samma plats

RESULTAT SOM GÖR DIG SNABBARE
• Varvtider, bästa och snitt per åkare och bana
• Jämförelse mot förra gången på samma bana
• Sektortider och idealvarv – summan av dina bästa sektorer
• Automatisk beskrivning av passet med platsens historik och banrekord (med Apple Intelligence på enheter som stöder det)
• Graf och rekordlista som visar utvecklingen över tid

DELA MED GÄNGET
• Resultat som PDF med bilder och beskrivningar – perfekt för gruppchatten
• Skicka tiderna till kompisar som har MX Training, så hamnar de direkt i deras app
• Exportera till CSV för Excel eller Numbers

DINA DATA STANNAR HOS DIG
Inget konto, ingen reklam, ingen spårning. Allt sparas på din telefon. Bara en ungefärlig position skickas för att hämta vädret.

Varje åkare får en egen MX-ikon – däck, kolv, avgasrör, styre och fler.

Väderdata: Open-Meteo.com

**What's New**
Första versionen av MX Training.

---

## English (en-US / en-GB)

**Subtitle** (max 30)
Lap timer for MX and enduro

**Promotional text** (max 170)
Time the whole crew at the track. Splits, DNF, ideal laps and results as a PDF for the group chat – and watch the times drop from session to session.

**Keywords** (max 100)
enduro,motocross,mx,lap timer,stopwatch,split times,dirt bike,practice,track,sector,moto,timing

**Description** (max 4000)
MX Training is the app for anyone who wants to develop their riding. Racing the clock with your friends makes training more fun – push each other and find where the times can come down.

TIME EVERYONE AT ONCE
• One big card per rider: tap for START, tap again for STOP
• Several riders out at the same time on different tracks
• Split times with an instant comparison against the rider's best lap
• DNF when someone doesn't finish, undo if you tap by mistake
• Full-screen mode with huge buttons – swipe between riders
• The clock keeps running even if the app is closed, and the screen stays on

PHOTOGRAPH THE PLACE – THE APP DOES THE REST
• The app reads your location and the weather and interprets the photo: wet or dry, mud, sand, forest, rocks, day or evening
• A suggested title for today's session
• Photograph and describe each track – tracks are recognised the next time you ride at the same place

RESULTS THAT MAKE YOU FASTER
• Lap times, best and average per rider and track
• Comparison with last time on the same track
• Sector times and ideal lap – the sum of your best sectors
• An automatic description of the session with the place's history and track records (with Apple Intelligence on supported devices)
• Charts and a record list that show progress over time

SHARE WITH THE CREW
• Results as a PDF with photos and descriptions – perfect for the group chat
• Send the times to friends who have MX Training and they land straight in their app
• Export to CSV for Excel or Numbers

YOUR DATA STAYS WITH YOU
No account, no ads, no tracking. Everything is stored on your phone. Only an approximate location is sent to fetch the weather.

Every rider gets their own MX icon – tire, piston, exhaust, handlebar and more.

Weather data: Open-Meteo.com

**What's New**
First release of MX Training.

---

## App Privacy (privacy details in App Store Connect)

Answer as follows under *App Privacy → Get Started*:

1. **Do you or your third-party partners collect data from this app?** → **Yes**
2. Choose the data type: **Location → Coarse Location** (nothing else)
3. For Coarse Location:
   - Used for: **App Functionality**
   - **Linked to the user's identity?** → **No**
   - **Used for tracking?** → **No**

The result is *"Data Not Linked to You: Location"*, which matches `PrivacyInfo.xcprivacy` in the app.

---

## Notes for the reviewer (App Review Information → Notes)

MX Training is a stopwatch app for motocross/enduro practice sessions. No account or login is required.

How to test:
1. Tap "New session", add one or two rider names and tap "Skip the photo" (or take/choose a photo).
2. Tap "Start". Tap a rider card to START, use "Split" during the lap, then tap again to STOP.
3. Tap "Finish session" to see the results, then try "Share results as PDF".

Camera and location are optional. Location is only used to fetch weather from Open-Meteo (rounded to ~1 km) and to recognise previous tracks. The automatic session description uses Apple Intelligence on-device when available and otherwise a built-in template. All data is stored locally on the device.

You fill in the contact details for the reviewer (name, phone, email) yourself in the same form.

---

## Screenshots

Two sizes are available. Apple now requires the **6.3" (iPhone with Dynamic Island, medium)** size, 1206 × 2622 px, which is in `screenshots/sv-6.3/` and `screenshots/en-6.3/`. The 6.9" size (1320 × 2868 px) is in `screenshots/sv/` and `screenshots/en/`. Upload them in this order:

1. `01-timing.png` – several riders out at once, split with comparison
2. `02-single-rider.png` – full screen with big buttons
3. `03-results.png` – photo, weather, conditions and results table
4. `04-history.png` – previous sessions
5. `05-compare.png` – progress over time
6. `06-welcome.png` – feature overview

Header images for the product page are in `header/` (5244 × 2950 and 3840 × 1646 px, sv and en).
