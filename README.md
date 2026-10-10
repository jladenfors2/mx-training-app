# MX Training

Tidtagningsapp för iPhone för motocross- och enduroträning. Den är gratis, saknar reklam och är till för att stödja tävlande.

## Funktioner

- **Tidtagning** för flera åkare samtidigt: START/STOPP, mellantider med jämförelse live mot bästa varvet, DNF och ångra. Det finns också ett helskärmsläge där du sveper mellan åkarna.
- **Plats och förhållanden:** du fotar platsen, och appen läser av position och väder (Open-Meteo) och tolkar bilden med Vision. Därifrån föreslås förhållanden och en titel.
- **Banor** med bild och beskrivning. Banorna känns igen nästa gång ni tränar på samma plats.
- **Resultat:** varvtider, bästa och snitt, jämförelse mot förra gången, sektortider och idealvarv.
- **Beskrivning av passet** skrivs automatiskt när träningen avslutas, med Apple Intelligence när det finns och annars med en inbyggd mall.
- **Dela** som PDF, som CSV eller som en `.mxtraining`-fil som andra med appen kan öppna.
- **MX-ikoner** för åkarna, rörlig bakgrund och språkstöd för svenska och engelska.

All data sparas lokalt på telefonen, och det finns inget konto.

## Bygga

- Xcode 26 eller senare. Appen kräver iOS 17 och fungerar bara på iPhone.
- Öppna `MXTraining.xcodeproj` och kör schemat **MXTraining**.

## Struktur

| Sökväg | Innehåll |
|---|---|
| `MXTraining/` | Källkod i SwiftUI, assets, bakgrundsfilmer, översättningar (`*.xcstrings`) och `PrivacyInfo.xcprivacy` |
| `MXTraining/Views/` | Skärmarna |
| `MXTraining-Info.plist` | Filtyp för delade pass (`.mxtraining`) |
| `AppStore/` | App Store-texter, integritetspolicy, checklista och skärmbilder (sv/en) |

## Skärmbildsläge (endast Debug)

Startargument som öppnar en viss vy direkt, för att kunna ta skärmbilder:

- `-demoRoute results|compare`
- `-demoTrack <index>`
- `-demoFocus <åkare>`

Väderdata: [Open-Meteo.com](https://open-meteo.com/) (CC BY 4.0).
