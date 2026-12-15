# Herbouw van Shooting Companion

Versie 1.0 van het ontwerp, 15 december 2026. Het product is **Shooting Companion Logboek 0.1.0**. De [acceptatiecriteria](ACCEPTANCE.md), [schermontwerpen](WIREFRAMES.md) en [testresultaten](docs/VALIDATIE.md) horen bij dit document.

## Doel

Eerst alle stilstaande foto's van papieren sportkaarten verzamelen. Daarna per kaart beslissen wat je kunt bevestigen. Je kunt later de originele foto, je beslissingen en de geldende regels terugvinden. Er is geen netwerk, account of verplichte upload. Snel registreren en behoud van gegevens wegen zwaarder dan een volledig formulier. Een onbekende waarde krijgt geen verzonnen standaard.

De belangrijkste gebruiksproef is een beurt met vijf kaarten beginnen, Android tussendoor afsluiten, alle kaarten terugzien, de controle hervatten, een resultaat corrigeren en het geheel uit een back-up herstellen.

## Audit en afbakening

De drie referenties zijn lokale Git-versies `894a914` (0.2.0), `fc7dec6` (0.8.0) en [Next b7231b5](https://github.com/Slober3/shooting-companion-next/tree/b7231b5) (0.1.0). De laatste is de technische basis voor geselecteerde onderdelen. De eerdere versies zijn referenties. De toestanden zijn niet onderling uitwisselbaar. Het is onbekend welke versie op een persoonlijk toestel geïnstalleerd is. Er is geen persoonlijke back-up als migratiebewijs gebruikt.

| Onderdeel | Aangetroffen bewijs | Besluit in deze app |
|---|---|---|
| Recente beurten en hervatten | [Logboek](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/docs/screenshots/logboek.png) en [score-editor](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/docs/screenshots/hervat-concept.png) | Herontwerpen rond een korte invoer, fotominiaturen en open kaarten |
| Automatisch bewaren en grote cijfers | [Oude validatie](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/docs/VALIDATIE.md) | Behouden als referentie. Ook per beslissing en voor de invoerwachtrij bewaren |
| Eén foto per actie | [common.dart](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/lib/ui/common.dart#L119) | Galerij met meervoudige selectie, systeemcamera en gecontroleerde lokale foto-ZIP |
| Verplichte afstand en meetgegevens | [models.dart](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/lib/domain/models.dart#L207) | Ontkoppelen van fotobewaring en bekende totaalscore |
| Foto en voorstel | [vision_service.dart](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/lib/services/vision_service.dart#L69) | Uitlijning en native code als referentie. Pogingen, fouten en besluiten afzonderlijk bewaren |
| Profielvergelijking en datum | [models.dart](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/lib/domain/models.dart#L179), [export](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/lib/services/export_service.dart#L45) | De beurtdatum geldt overal. Groepen omvatten regeleditie en meetprofiel |
| Bestaande integratieproef | [offline_flow_test.dart](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/apps/mobile/integration_test/offline_flow_test.dart#L101) | Nieuwe rasterproef start zonder hoeken en voegt geen ontbrekende markeringen toe |
| Score, profiel, geometrie, FFI | [Modules van Next](https://github.com/Slober3/shooting-companion-next/tree/b7231b5/packages) | Gericht hergebruiken onder MIT, opnieuw testen en profielen bevriezen |
| Versleutelde kopie en CSV | [Oud rapport](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/docs/VALIDATIE.md) | Nieuw stapsgewijs archief, gecontroleerd herstel, CSV op dezelfde selectie als Historiek |
| Uitgebreide bibliotheek, trainingen en timer | Oude versie 0.8.0 en [Next](https://github.com/Slober3/shooting-companion-next/blob/b7231b5/README.md) | Schrappen. Recente keuzes en kaartprofielen volstaan |
| PDF en oude import | Aanwezig in Next | Uitgesteld, geen optionele codepaden in v1 |

Het vroegere prototype telde volgens de beschrijving eerst 19 voorstellen binnen het donkere vlak. Later waren er 25 afzonderlijke voorstellen en een onzekere overlap. De precieze foto, onafhankelijke referentie en oorspronkelijke bestanden zijn niet als toetsset vastgesteld. `PROEF-01` blijft open. De vier beschreven fouttypen zijn opgenomen in VIS-04, VIS-11, VIS-12 en VIS-13. De genoemde aantallen vormen geen verwachte uitkomst.

## Productgrenzen

* Eén beurt heeft een lokale datum, optionele locatie, notitie en standaardkeuzes voor discipline, kaart, profiel, afstand en verwacht aantal. Een afwijkende kaart blijft mogelijk. Een nieuwe beurt vereist opnieuw een bewuste keuze voor automatische meting.
* Een kaart bevat nul of meer foto's. Eén eindfoto is voldoende. Opnieuw fotograferen behoudt de vorige opname. Een referentie dient als bijlage. De lokale import groepeert per opnamedag binnen de gekozen ZIP en toont de datumbron. Een dag is een suggestie voor een beurt. Dicht op elkaar gemaakte opnamen worden nooit automatisch samengevoegd.
* De drie routes zijn foto controleren, handmatig aanduiden op een geldige kaart en een bekend totaal invullen. Een foto kan ook zonder resultaat naar Historiek. Een onbeantwoord twijfelgeval blijft open. De gebruiker beoordeelt iedere onzekere markering of registreert apart een bekend totaal. Het verwachte aantal waarschuwt alleen.
* Resultaten blijven indicatief. Gemengd, onbekend of eigen profiel betekent uitsluitend handmatig resultaat en fotobewaring. Drukwerksuggesties en foto-oriëntatie staan los van alle scorekeuzes. De app identificeert geen materiaal.
* Bevestigen maakt een nieuwe versie. Alleen de laatste bevestigde versie telt mee. Een gewijzigd concept blijft ernaast staan. Een afzonderlijke handmatige bevestiging kan samengaan met een onbesliste foto.
* In Historiek kan de gebruiker binnen de actieve filters onbewerkte foto's in één keer bewaren zonder score of terugzetten in de wachtrij. De selectie bevat alleen geschikte kaarten. De app controleert alle versienummers in dezelfde transactie. Een verouderde opdracht kan daardoor geen nieuwe controle terugdraaien.
* De drie overzichten zijn scoreverloop met vergelijking per beurt, voorstel tegenover eerste overeenkomstige bevestiging en meldingen bij de eerste fotopoging. Bij de trend geldt som van scores gedeeld door som van maxima. Profiel, afstand, discipline, score-eenheid en regelversie begrenzen de groep. Zonder vergelijkbare groep blijft een resultaat in Historiek en CSV.
* Bij de beoordeling telt de eerste bijbehorende fotobevestiging. Als de correctie het maximum verandert, blijven het aantal bewerkingen en het oude en nieuwe resultaat zichtbaar. Bij de gemiddelde scoreafwijking tellen alleen voorstellen en bevestigingen met hetzelfde maximum mee.
* Buiten de versie vallen live verwerking, training, coaching, oefeningen, sociale functies, spelelementen, synchronisatie, modeltraining, automatische herkenning van materiaal, uitgebreide groepstatistieken en wedstrijdcertificering.

## Stack en onderhoud

| Keuze | Afweging |
|---|---|
| Flutter 3.50.3 en Dart 3.14.3 met Drift 2.36.0, SQLite en image_picker 1.2.4 | Hergebruik van geteste modules en een lokale systeemcamera met Android Photo Picker. De verkregen tijdelijke bestanden moeten direct worden gekopieerd. Android verzorgt oriëntatie, documentkiezer en het lezen van ZIP-bestanden. |
| Native Kotlin met Compose, Room en CameraX | Meer cameracontrole. Een omzetting van navigatie, logica en FFI naar Kotlin en JNI zou opnieuw validatie vragen. Er is geen vergelijkende snelheidsmeting die de extra omzetting voor deze stroom rechtvaardigt. |

De keuze is Flutter met [gebonden native code](https://docs.flutter.dev/platform-integration/bind-native-code). Gebruik [image_picker en herstel na procesverlies](https://pub.dev/packages/image_picker), [Drift](https://pub.dev/packages/drift) en de [Android Photo Picker](https://developer.android.com/training/data-storage/shared/photo-picker). Rechtstreeks vergeleken met [CameraX](https://developer.android.com/jetpack/androidx/releases/camera) en [Room](https://developer.android.com/jetpack/androidx/releases/room). Android 13 is de ondergrens. Bouw Java en Kotlin voor bytecode 17 met een JDK 21 voor Gradle. De Android SDK en OpenCV worden alleen tijdens ontwikkeling opgehaald. Distributie bevat de native code. Versies staan in de lockbestanden en Gradle-configuratie. Zie ook [herkomst en licenties](THIRD_PARTY_NOTICES.md).

OpenCV 4.13.0 was de referentie. 4.14.0 is gekozen na regressieproeven en een aanpassing voor de matrixinitialisatie. De afzonderlijke controle van drukwerk en opnamekwaliteit mag zonder scoreprofiel. Fotovoorstellen met posities vereisen een bewuste opt-in, een ingebouwde kaart en de expliciete keuze .22 LR. Een lokaal model komt pas aan bod als er een onafhankelijke dataset en een aantoonbaar voordeel in correctietijd en betrouwbaarheid zijn.

## Modules en contracten

| Module | Contract | Uitkomst |
|---|---|---|
| [UI](apps/mobile/lib/ui) | Logboek, Historiek, Analyse, Instellingen en Review | Eén normale weg voor invoer en correctie, donker en licht thema |
| [Opslag](apps/mobile/lib/data) | `Logbook.confirmCard` met verwachte generatie | SQLite-transactie voor één resultaatversie, behoud van het oude resultaat bij mislukking |
| [Media](apps/mobile/lib/media) | `Intake.importPhotos` en `Album.inspect/commit` | Lokale originelen op hash, miniaturen, herstelbare invoer en afzonderlijke fouten |
| [Kalibratie en analyse](apps/mobile/lib/detection) | `validatePhoto`, `manualAlignment`, `Analyzer.analyzePhoto` | Versie, waarschuwingen, registratie en voorlopige markeringen. Afzonderlijke taak per kaart, geen resultaat bij ongeldige invoer |
| [Native bibliotheek](native/vision_core) | ABI 3 en `sc_vision_paper_v1` | Drukwerksuggestie gescheiden van de scorepoging. FFI buiten de interface |
| [Scoring](apps/mobile/lib/domain/scoring.dart) | `calculateScore` en `reviewed` | Controle van schaal, regelprofiel, open vakken en expliciete missers |
| [Rapportage](apps/mobile/lib/reporting/reports.dart) | `History`, `calculateReports`, `exportCsv` | Dezelfde selectie voor alle totalen |
| [Back-up](apps/mobile/lib/backup/archive.dart) | `inspectBackup` en `restoreBackup` | Authenticatie, opslagcontrole, tijdelijke omgeving en expliciete vervanging |

## Opslag en migratie

SQLite-schema 1 heeft `visits`, `cards` met een vreemde sleutel naar de beurt, `photos` en `preferences`. Een kaart bewaart het concept, de volledige profielsnapshot, de verwijzingen naar media, opeenvolgende controles, analysepogingen inclusief fouten, beslissingen en resultaatversies in één JSON-record. Het actieve resultaat is de laatste bevestiging. Deze bundeling maakt het vervangen per kaart atomair. De keerzijde is dat zeer lange geschiedenissen meer schrijfwerk en geheugen vragen. De toepassingslaag controleert fotorelaties bij het lezen. Een geroteerde werkkopie is afgeleid en heeft een eigen schaalreferentie. Zoomen en verschuiven zijn alleen weergavetoestand.

Bewaar bij een schemawijziging een herstelbare kopie, test elke overgang met oude synthetische fixtures en behoud alle oorspronkelijke scores en profielversies. Archief `.sclog` heeft een eigen versienummer. Eerst authenticeren en controleren, pas na bevestiging vervangen. CSV is leesbaar en bevat geen herstelbare media. Een latere alleen-lezen import van `.scbackup` v1–8 en `.scnextbackup` vraagt een eigen inspectie met bron-ID, hash, media- en relatiecontrole, duplicaatbehandeling en herstelpunt. Geen van beide oude formaten wordt door deze versie geopend.

## Profielbronnen

De drie ingebouwde momentopnamen staan in [profile.dart](apps/mobile/lib/domain/profile.dart). Voor de twee ronde kaarten gelden de afmetingen uit [ISSF, editie oktober 2026, 6.3.4.4 en 6.3.4.5](https://www.issf-sports.org/rules) en de [papieren meetvoorschriften, 1.4.3](https://www.issf-sports.org/rules/amendments-and-interpretation). De meetmaat is 5,60 mm. Lijncontact telt volgens het profiel. Ringgrenzen blijven controlepunten.

Voor [WRABF](https://www.wrabf.com/WRABF%20Rules.htm) en [de kaartindeling](https://www.wrabf.com/WRABF%20Targets.htm) is de maat uit de papieren scoreregel gebruikt. Het **lokale** profiel wijkt bewust af. 25 wedstrijdvakken, tien proefroosjes, maximaal 250 punten, X apart en de laagste bevestigde waarde per vak. Geen strafpunten. Lege vakken blijven open tot beoordeling. Alle drie de profielen zijn experimenteel en per combinatie te valideren.

## Mijlpalen en risico's

| Stap | Doel | Controle |
|---|---|---|
| M0 | Referenties isoleren en bron/licenties vastleggen | Tests in aparte kopie |
| M1–M2 | Handmatige beurt, fotowachtrij en hervatten | Vijf foto's na processtop |
| M3–M4 | Review, pogingen, scoring en proefstand | Synthetische foto's, geen vooringevulde hoeken |
| M5 | Drie analyses, controle en CSV | Ongelijke maxima en filtertotalen |
| M6 | Archief en herstel | Dummyarchief, foutinjectie en bytevergelijking |
| M7 | APK en praktijkvalidatie | Zie testverslag voor het onderscheid tussen emulator en echt toestel |
| M8 | Optionele oudere import, eventueel PDF | Nieuwe scope en eigen migratietests |

Belangrijkste restrisico's zijn foutieve kaartvoorstellen bij een afwijkende uitsnede, onbeslisbare overlap, cameragedrag per fabrikant, beschikbare opslag en groei van het aantal resultaatversies. Gegevens kunnen handmatig en onvolledig worden opgeslagen. Een beschadigd archief mag de actieve database niet vervangen. De onafhankelijke toestel- en gebruikerstests blijven vrijgavevoorwaarden.
