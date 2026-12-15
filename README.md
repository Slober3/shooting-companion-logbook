# Shooting Companion Logboek

Een Nederlandstalig Android-logboek voor papieren sportkaarten. Verzamel eerst je foto's. Kijk ze later per kaart na, voer een bekend resultaat in of bewaar de foto zonder score. Je hebt geen internetverbinding of account nodig.

**0.1.0 · testversie voor Android 13 en hoger, ARM64.** De app heet op je telefoon **SC Logboek**. Ze heeft een eigen opslag en pakketnaam `app.shootingcompanion.logbook`. Eerdere versies van Shooting Companion kunnen blijven staan.

[Installatiebestand en controlehash](https://github.com/Slober3/shooting-companion-logbook/releases/tag/v0.1.0-alpha.1) · [Korte handleiding](docs/GEBRUIK.md) · [Testverslag en beperkingen](docs/VALIDATIE.md)

![Vijf Android-schermen met de stappen van logboek tot analyse](docs/screenshots/overzicht.png)

[Bekijk de schermen en het detail van een kaart](WIREFRAMES.md) · [Volledige afbeelding](docs/screenshots/overzicht.png)

## Wat je kunt doen

- Maak een beurt met alleen een datum. Voeg foto's toe via de systeemcamera of de galerij. Je kunt meerdere kaarten kiezen en onderbreken. De open controles blijven in je logboek staan.
- Haal bestaande foto's uit een ZIP. Bekijk de voorgestelde opnamedagen, sla duplicaten over en koppel twee opnamen desgewenst aan dezelfde kaart.
- Filter de open kaarten per datum of afdruk. Bewaar een hele selectie als losse foto’s of controleer ze op volgorde. Je kunt de selectie later weer openen.
- Bewaar een handmatige score, met of zonder foto. Je kunt later een correctie bevestigen. De vorige versie blijft zichtbaar in de kaartgeschiedenis.
- Zoek in Historiek en exporteer de selectie als CSV. Vergelijk alleen passende kaarten, bekijk hoeveel je corrigeerde en vind de foto's met een kwaliteitsmelding terug.
- Maak zelf een volledige, versleutelde `.sclog`-back-up met de originele foto's. Herstel vervangt het logboek na controle en bevestiging. Bewaar je wachtwoord apart. Maak een kopie buiten de app voordat je de app verwijdert.

<p>
  <img src="docs/screenshots/kaartkeuze.png" width="228" alt="Een voorstel voor het kaarttype bij een onbekend scoreprofiel">
  <img src="docs/screenshots/controle-donker.png" width="228" alt="Een voorstel controleren vóór bevestiging">
  <img src="docs/screenshots/vakdetail.png" width="228" alt="Detail van één BR50-vak en de beschikbare correcties">
</p>

## Wat de proefstand betekent

De app kan het **drukwerk** van een kaart voorstellen en een melding geven over de fotokwaliteit. Het scoreprofiel blijft een eigen keuze. Alle invoer uit een foto-ZIP begint gemengd of onbekend. Je kunt verder zonder berekende score.

De experimentele scorevoorstellen staan standaard uit. Ze zijn beperkt tot de ingebouwde profielen ISSF Precision, ISSF Rapid Fire en WRABF BR50 met een expliciete keuze voor .22 LR. Ieder voorstel vraagt controle. Een verwacht aantal verandert de markeringen nooit. Scores zijn indicatief. Op BR50 telt de laagste bevestigde waarde per wedstrijdvak, zonder strafpunten.

Er is nog geen onafhankelijke nauwkeurigheidsmeting op echte kaarten en er zijn geen prestaties op een fysieke telefoon aangetoond. Gebruik voor belangrijke resultaten je eigen gecontroleerde registratie. Import uit oudere appback-ups en PDF-export zijn uitgesteld.

## Voor ontwikkelaars

[Opzet en herkomst](REBUILD-PLAN.md) · [Schermen](WIREFRAMES.md) · [Acceptatiecriteria](ACCEPTANCE.md) · [Overdracht](OVERDRACHT-ASTRA-6.3-PERSISTENT.md) · [Voortgang](HANDOFF.md)

De interface, opslag, rapportage en back-up staan in [apps/mobile](apps/mobile). Zelfstandige Dart-pakketten staan in [packages](packages), de lokale C++-module in [native/vision_core](native/vision_core). De app gebruikt Flutter 3.50.3 met Dart 3.14.3, Drift 2.36.0, SQLite, image_picker 1.2.4 en de Android-SDK van OpenCV 4.14.0. Dependencies zijn vastgezet in de lockbestanden.

### Lokale bouw op Windows

Gebruik PowerShell 7 met Git, Flutter, een JDK 21 voor Gradle en de Android SDK. Installeer Android platform 36, build-tools 36.0.0, NDK 28.2.13676358, CMake 3.22.1 en platform-tools. Zet `ANDROID_HOME` en `JAVA_HOME` voor je eigen omgeving. De eerste ontwikkelbuild haalt afhankelijkheden op. Tijdens gebruik downloadt de app niets.

```powershell
$env:GRADLE_OPTS = "-Dorg.gradle.java.home=`"$env:JAVA_HOME`" -Dorg.gradle.workers.max=2"
$env:OPENCV_ANDROID_SDK = ./tools/setup_opencv_android.ps1
./tools/notices.ps1
./tools/test.ps1
Push-Location apps/mobile
flutter build apk --debug --target-platform android-x64
Pop-Location
```

Gebruik een lege Android-testemulator voor de integratieproef. Vervang `emulator-5554` door het eigen testnummer. De Flutter-testrunner kan de testapp en de bijbehorende testgegevens verwijderen.

```powershell
./tools/test.ps1 -Emulator emulator-5554
# Afzonderlijke proef met ruim 2 GiB en voldoende vrije opslag
./tools/test.ps1 -LargeArchive
```

### Een fictief logboek voor een extra toestelproef

Voer vanuit `apps/mobile` de opdracht `flutter test test_support/demo_test.dart` uit. Het bestand `build/demo/Voorbeeld.sclog` bevat alleen fictieve registraties. Open het via *Back-up herstellen* in een leeg testlogboek. Gebruik uitsluitend voor dit voorbeeld het testwachtwoord `Testlogboek2026`. Herstel vervangt alle gegevens van het testlogboek.

Exporteer zonder verdere wijzigingen een nieuwe volledige back-up met hetzelfde testwachtwoord. Kopieer deze als `build/demo/Terug.sclog` terug naar de ontwikkelcomputer. De opdracht `flutter test test_support/verify_demo_test.dart` controleert de kaartgegevens, het totaal van 311/350 en alle zes foto’s. Bewaar geen van beide archieven in Git.

### ARM64 voor een eigen installatie

Gebruik een korte neutrale bouwmap buiten de gebruikersmap voor een gedeelde APK. Flutter kan het pad van zijn gegenereerde pluginbestand opnemen in de programmabibliotheek. De controle hieronder weigert een pad naar je eigen gebruikersmap. De Android-app opent de systeemcamera via [de Android-fotoactie](https://developer.android.com/privacy-and-security/minimize-permission-requests) en vraagt zelf geen rechtstreekse cameratoegang.

Bewaar een eigen ondertekeningssleutel en een Java-propertiesbestand met `storeFile`, `storePassword`, `keyAlias` en `keyPassword` buiten de projectmap. Gebruik voor `storeFile` het absolute pad met gewone schuine strepen. Laat `LOGBOOK_SIGNING_PROPERTIES` naar het propertiesbestand wijzen. Een eigen sleutel kan de gepubliceerde installatie niet bijwerken.

```powershell
Push-Location apps/mobile
flutter build apk --release --target-platform android-arm64 --split-debug-info=../../.private/symbols
Pop-Location
./tools/check-apk.ps1 -Apk apps/mobile/build/app/outputs/flutter-apk/app-release.apk
```

De controle omvat onder meer ondertekening, ABI, rechten, 16 KiB-uitlijning, meegeleverde licenties en FFI-symbolen. Controleer het gedrag van de APK ook op het beoogde toestel.

## Licentie en gegevens

[MIT](LICENSE) en [herkomst van de gebruikte onderdelen](THIRD_PARTY_NOTICES.md). De screenshots tonen fictieve registraties. Houd persoonlijke beelden, exports, archieven, databases, debuggegevens en sleutels buiten Git.
