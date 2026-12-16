# Shooting Companion Logboek

Een Nederlandstalig logboek voor papieren sportkaarten op Android 13 en hoger. Gegevens en foto's blijven lokaal. De app werkt zonder account of internet.

**[Download 0.2.0 voor ARM64](https://github.com/Slober3/shooting-companion-logbook/releases/tag/v0.2.0-alpha.2)** · [Handleiding](docs/GEBRUIK.md) · [Testverslag](docs/VALIDATIE.md) · [Schermen](WIREFRAMES.md)

![Vijf schermen van SC Logboek met fictieve gegevens](docs/screenshots/overzicht.png)

## In één tik beginnen

- **Aanduiden** opent de kaart. Tik op een vrije plek, sleep een punt of houd het vast om het aan te passen. Je kunt inzoomen en de markeringen groter maken.
- **Score** opent een toetsenblok. Tik de waarden aan of kies **Totaal** voor één getal. Het aantal groeit mee met je invoer. **Volgende** bewaart de kaart en opent een nieuwe in dezelfde beurt.
- **Camera** heeft een optioneel kader voor het hele papier of een uitsnede. Maak meerdere opnamen en kies daarna Klaar. **Foto’s** biedt meervoudige selectie.
- **Beurt afsluiten** bewaart ook open kaarten. De nettoduur telt geen tijd tussen afsluiten en heropenen. Voor invoer achteraf kun je de tijden aanpassen of leeg laten.

De eerste tekening is ISSF Precision. De kaartkeuze zegt niets over het materiaal. Onder Instellingen kun je de standaardkaart en afstand aanpassen. De afstand is ook vrij in te voeren. Het logboek vraagt geen verplichte stand, discipline, materiaal of meetprofiel.

## Werken met foto's

Tik meteen op een foto voor losse posities. Zonder schaal kun je de punten bewaren en de groepering bekijken in verhouding tot de fotobreedte. Een uitgelijnde foto of tekening gebruikt de gekozen kaartgeometrie. De lokale middelpuntregel is beschikbaar zonder kaliberkeuze. Alle berekende scores blijven indicatief. BR50 telt de laagste bevestigde waarde per wedstrijdvak en kent geen strafpunten toe.

Automatische fotovoorstellen staan standaard uit. Er is geen onafhankelijke nauwkeurigheidsmeting op echte kaarten. Ook na inschakelen blijft Rapid Fire bij een deelfoto volledig handmatig. De app leidt geen kaliber af uit papier.

**Historiek** zoekt en filtert resultaten. CSV bevat één regel per bevestigd kaartresultaat. Alleen de versleutelde back-up bevat het volledige logboek met originelen, concepten en eerdere resultaten. Bewaar een kopie buiten de app voordat je een update installeert. Verwijderen van de app wist de lokale gegevens.

## Voor ontwikkelaars

[Architectuur](REBUILD-PLAN.md) · [Schermen](WIREFRAMES.md) · [Acceptatiecriteria](ACCEPTANCE.md) · [Overdracht](OVERDRACHT-ASTRA-6.3-PERSISTENT.md) · [Voortgang](HANDOFF.md)

De interface, opslag, rapportage en back-up staan in [apps/mobile](apps/mobile). Zelfstandige Dart-pakketten staan in [packages](packages), de lokale C++-module in [native/vision_core](native/vision_core). De app gebruikt Flutter 3.50.3 met Dart 3.14.3, Drift 2.36.0, SQLite, image_picker 1.2.4, CameraX 1.7.0 en de Android-SDK van OpenCV 4.14.0. Afhankelijkheden zijn vastgezet in de lockbestanden en de Android-bouwconfiguratie.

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

Gebruik een korte neutrale bouwmap buiten de gebruikersmap voor een gedeelde APK. Flutter kan het pad van zijn gegenereerde pluginbestand opnemen in de programmabibliotheek. De controle hieronder weigert een pad naar je eigen gebruikersmap. Bij de eerste tik op Camera vraagt de app om cameratoegang voor een documentkader. Galerij en handmatige registratie blijven zonder die toestemming werken.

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
