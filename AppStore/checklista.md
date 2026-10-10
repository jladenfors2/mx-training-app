# MX Training – checklista inför App Store

Kostnadsfri app, utan reklam och utan köp i appen, för att stödja tävlande inom motocross och enduro.

## Klart i appen

- [x] **Privacy manifest** (`PrivacyInfo.xcprivacy`): ingen spårning, ungefärlig position för appens funktion, UserDefaults med skäl CA92.1
- [x] **Källhänvisning för väder**: "Väderdata: Open-Meteo.com" där vädret visas (krav i Open-Meteos licens CC BY 4.0)
- [x] **Bara iPhone**: inga iPad-skärmbilder behövs
- [x] **Kryptering**: `ITSAppUsesNonExemptEncryption = NO`, så exportfrågan slipper besvaras vid varje uppladdning
- [x] **Kategori**: Sport (`LSApplicationCategoryType`)
- [x] **Behörighetstexter** för kamera och position, på svenska och engelska
- [x] **Svenska och engelska** i hela appen
- [x] **App-ikon** i 1024 × 1024 px utan transparens. Rättigheterna är dina (skapad av dig i Grok).
- [x] **Bakgrundsfilmer och bilder** är dina egna. Personen går inte att identifiera, och GPS och annan metadata är borttagen.
- [x] **Release-versionen** bygger utan fel eller varningar.
- [x] **Ingen krasch-risk** i form av påtvingade uppackningar, bara fasta webbadresser. Bara HTTPS används.
- [x] **Skärmbildsläget för demodata** finns bara i Debug-versionen och följer inte med till App Store.

## Open-Meteo (väder)

Gratisnivån gäller **icke-kommersiell** användning, vilket en kostnadsfri app utan reklam och utan köp i appen uppfyller. Gränsen är 10 000 anrop per dag, och appen gör ett anrop per träningspass. Börjar du ta betalt, visa reklam eller få sponsorintäkter via appen behövs ett API-abonnemang hos Open-Meteo, eller ett byte till Apples WeatherKit, som ingår i det betalda utvecklarkontot.

## Det här gör du

1. **Gå med i Apple Developer Program**, 99 USD per år, via appen *Apple Developer* eller developer.apple.com.
2. **Byt team i Xcode**: öppna `MXTraining.xcodeproj` → *Signing & Capabilities* → *Team* och välj ditt betalda team i stället för *Personal Team*.
3. **Lägg upp integritetspolicyn** på en publik adress, till exempel GitHub Pages, Google Sites eller en egen domän.
   - Fyll först i din e-postadress i `integritetspolicy.html`. Det finns två ställen: `[din e-postadress]` och `[your email address]`.
4. **Skapa appen i App Store Connect** (appstoreconnect.apple.com → *Appar* → *+* → *Ny app*):
   - Plattform iOS, namn **MX Training**, primärt språk **svenska**, bundle-id `se.ladenfors.mxtraining`, SKU `mxtraining-001`
   - Är namnet upptaget, välj en variant, till exempel "MX Training – Lap Timer". Namnet under ikonen på hemskärmen påverkas inte.
5. **Fyll i texterna** från `appstore-texter.md`, på svenska och engelska. Lägg till engelska under *Lokalisering*.
6. **Ladda upp skärmbilderna** från `skarmbilder/sv` och `skarmbilder/en` (6,9"-storleken).
7. **Fyll i App Privacy** enligt `appstore-texter.md`: bara *Coarse Location*, inte kopplad till användaren och inte använd för spårning.
8. **Ålder och pris**: svara "Nej/None" på alla frågor i åldersformuläret, vilket ger 4+. Sätt priset till *Gratis* och välj alla länder, eller bara de du vill.
9. **Ladda upp bygget**: i Xcode, välj *Any iOS Device (arm64)* → *Product* → *Archive* → *Distribute App* → *App Store Connect* → *Upload*.
10. **Testa med TestFlight** gärna först. Bjud in några i klubben och kör ett riktigt träningspass.
11. **Skicka in för granskning**: välj bygget under versionen, klistra in anteckningen till granskaren och tryck *Skicka för granskning*. Svar kommer oftast inom ett till två dygn.

## Bra att veta

- **Lägsta iOS-version är 17.** Kompilatorn har kontrollerat att alla funktioner finns i iOS 17, men appen är bara provkörd på iOS 27. Vill du vara helt säker, testa på en äldre telefon via TestFlight, eller höj kravet till iOS 18.
- **Apple Intelligence är valfritt.** På telefoner utan Apple Intelligence skrivs beskrivningen med en inbyggd mall.
- **Versionsnummer**: 1.0 (bygge 1). Höj byggnumret (*Build*) inför varje ny uppladdning.
