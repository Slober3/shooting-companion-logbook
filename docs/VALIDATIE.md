# Testverslag · Shooting Companion Logboek 0.1.0

**Status van de ontwikkelversie** — geschikt voor een beperkte proef met een afzonderlijk logboek. De formele vrijgavecriteria uit [ACCEPTANCE.md](../ACCEPTANCE.md) zijn nog niet volledig aangetoond. Automatische scores zijn indicatief. Geen van de drie profielen is praktijkgevalideerd.

## Referentie en gereedschap

De referentie van Next is `b7231b5`. De tests zijn eerst in een tijdelijke kopie gedraaid met Flutter 3.44.8. Geslaagd waren 10 domein-, 42 score-, 6 profiel-, 24 fotogeometrie-, 6 vision-API-, 2 FFI-, 30 analyse- en 39 app/opslagtests. Een aparte oude reeks van 40 tests slaagde na LF-normalisatie van drie synthetische JSON-bestanden in de kopie. De oude trainingsmodule komt niet mee.

De nieuwe checkout gebruikt Flutter 3.50.3, Dart 3.14.3, Drift 2.36.0, image_picker 1.2.4, Android SDK 36, NDK 28.2.13676358 en OpenCV 4.14.0. Gradle draait op JDK 21, met Java/Kotlin-doel 17. Gradle met Java 17 liep eerder vast in Android Lint. De oudere vergrendeling van de FFI-testafhankelijkheden is ververst voor deze Flutter-versie. De instructies staan in [README.md](../README.md).

## Uitgevoerde controles

| Onderdeel | Resultaat |
|---|---|
| Dart-pakketten | 90 geslaagd. Domein 10, profielen 6, scoring 42, fotogeometrie 24, API 6, FFI 2 |
| Flutter-app | 59 geslaagd. De grote archieftest staat uit tijdens de gewone run en is afzonderlijk uitgevoerd |
| Statische analyse | Geen bevindingen in app, tests, testhulpen en integratieproef |
| Native Android | Kernprogramma, C-interface en negen OpenCV-regressies geslaagd |
| Android-integratie | Zes synthetische rasterproeven, verkeerd profiel, back-up en heropenen. Zie de afzonderlijke cijfers verderop |

De aantallen per categorie staan los van de referentietests. [Testcommando’s en testgegevens](../README.md#lokale-bouw-op-windows) zijn beschikbaar om de controles te herhalen. De screenshots in deze repository tonen synthetische gegevens van verschillende ontwikkelfasen.

## Offline op Android

De Android-proeven gebruikten een afzonderlijke Android 14-emulator, API 34, x86_64 in vliegtuigstand. Er was geen fysieke telefoon aangesloten.

* **Vóór integratie van de voorstellen** zijn vijf synthetische afbeeldingen in één actie via de echte Android-fotokiezer opgeslagen. Na gedwongen processtop en koude start kwamen de vier tabellen overeen, alle vijf kaart-ID's bleven uniek, alle vijf originelen hadden dezelfde SHA-256 als de bron en de SQLite-integriteitscontrole slaagde. De eerste poging wees de geselecteerde paden af. Na normalisatie van de Android-appmappen is de proef opnieuw uitgevoerd.
* **Tijdens review** zijn twee afzonderlijke pogingen en twee beslissingen op een synthetische kaart na processtop teruggevonden. Er was geen stilzwijgende bevestiging. Een fotopoging die later klaar is dan de gebruiker kan een gewijzigd concept niet vervangen.
* **Fotoarchief** is via de Android-bestandskiezer met meervoudige import, herhaalde selectie, onderbreking en hervatting beproefd. Er zijn geen foto's of persoonlijke resultaten aan de repository toegevoegd. Bij onbekende of gemengde gegevens bleef de beoordeling beperkt tot de afdruk en opnamekwaliteit.
* **Open kaarten** zijn in een gefilterde groep bewaard als foto, heropend en opnieuw ingelezen. De opslagtests controleerden de oorspronkelijke hashes en de afwezigheid van scores. Een verouderde selectie of herstelactie na nieuwe invoer werd geweigerd. De schermtest toont het aantal voor de bevestiging en slaat onbesliste kaarten over.
* **Geen wettelijke of officiële wedstrijdvalidatie.** Het woord bevestigd betekent dat de gebruiker een registratie heeft geaccepteerd. De app beoordeelt achteraf ingevoerde gegevens.

## Resultaten en bediening

De [schermtests](../apps/mobile/test/layout_test.dart) omvatten weergave op 340 × 700 logische pixels met normale en dubbele tekstgrootte, licht en donker, toetsenbord, de drie tabbladen, instellingen, visuele controle en het BR50-rooster. Een overloop van de koptekst bij grote letters is verholpen. De tests controleren ook de voortgang van een selectie en de laatste bevestigingsknop. De interactieve proef van verplaatsen, verwijderen en ongedaan maken gebruikt een gesimuleerde opslagopdracht. De echte opslag is afzonderlijk beproefd met SQLite en Android.

Bij de [rapportagetests](../apps/mobile/test/reporting_test.dart) gaven 42/50, 181/200 en 88/100 samen 311/350, afgerond 88,9%. Dezelfde drie resultaten stonden na herstel in Historiek en Analyse. Via de locatiezoekopdracht en de Android-bestandskiezer zijn de drie bijbehorende actieve resultaten als CSV opgeslagen en ingelezen. De datums, methode en totalen kwamen overeen. Andere afstanden en regels zijn in de eenheidstests gescheiden. Als de eerste controle het maximum wijzigt, tellen de bewerkingen mee en blijven de percentages buiten de vergelijking. Een latere wijziging kan de oorspronkelijke controle niet vervangen.

## Native en synthetische beeldproeven

De oorspronkelijke zes OpenCV-regressies plus de kern- en C-interfaceproeven slaagden op Android voor 4.13.0 en 4.14.0. De uiteindelijke native reeks voor 4.14.0 omvat negen functies en de twee andere testprogramma's. [Bron van de rasterproeven](../native/vision_core/tests/opencv_candidate_detector_test.cpp).

| Geval | Waarneming |
|---|---|
| VIS-02/03/04/11 | Zichtbare synthetische markeringen in lichte en donkere delen en bij een ringlijn worden in de gecontroleerde voorbeelden teruggevonden |
| VIS-05/06/07 | Een eerdere proef gaf negen valse voorstellen. Na correctie gaf de vaste combinatie van drukwerk, schaduw en artefacten nul |
| VIS-08/09 | De scheve blanco kaart werd geregistreerd zonder voorstel. De variant met een lichtvlek gaf een kwaliteitsmelding |
| VIS-10/14 | Bij de geteste uitsnede en sterke onscherpte werd de automatische route geweigerd |
| VIS-12/13 | Verdachte gecombineerde vorm als twijfel, zonder ingevulde tweede markering. Onzichtbare overlap heeft geen verifieerbare tweede positie |
| VIS-15 | De verwisselde ronde kaart werd afgewezen in de Android-integratieproef |
| VIS-16/17/18 | Afzonderlijke reken- en controletests voor open vakken, meerdere waarden, proefroosjes, grenswaarden en expliciete missers |

### Volledige route in de Android-debugbuild

De [integratieproef](../apps/mobile/integration_test/offline_test.dart) genereert de beelden uit een [synthetische fixture](../apps/mobile/test_support/fixture.dart). Eén blanco en één gemarkeerd raster per profiel. De gewone invoerroute maakt een tijdelijke werkkopie voor het drukwerk en een aparte werkkopie voor de berekening. Er zijn geen hoeken, aantallen of posities aan de detector doorgegeven. De controle bevestigt de al gevonden voorstellen. De proef voegt geen ontbrekende markeringen toe.

| Profiel | Gemarkeerd, gevonden binnen 2 mm | Blanco, voorstellen | Grootste afwijking | Eerste volledige som | Na controle |
|---|---:|---:|---:|---:|---:|
| ISSF Precision | 1 van 1 | 0 | 0,195 mm | 9/10 | 9/10 |
| ISSF Rapid Fire | 1 van 1 | 0 | 0,195 mm | 10/10 | 10/10 |
| WRABF BR50, lokaal | 35 van 35 incl. 10 proefroosjes | 0 | 0,533 mm | 250/250 | 250/250 |

Bij de eerste BR50-regressie voldeden slechts 29 van 35 posities aan de testtolerantie. Na correctie van dubbele voorstellen is de hele proef herhaald. De zes voorbeelden leverden het verwachte drukwerkprofiel. De afwijkingen in de tabel zijn naar boven afgerond op 0,001 mm. De instelbare proefstand blijft standaard uit. Er is geen strafpuntenaftrek.

Bij een eerdere proef op de ondertekende ARM64-versie vielen alle 25 ingevulde vakken van de synthetische BR50-kaart onder *Scoregrens*. Het drukwerk alleen veroorzaakte die meldingen. De scoremotor toetst nu of de onzekerheid de waarde of X-telling kan veranderen. De herhaalde Android-proef gaf op precies deze kaart 0 open grensgevallen. Een voorstel wordt nooit automatisch bevestigd. Afzonderlijke rekenproeven controleren ook de omgekeerde situatie bij een werkelijk onzekere grens.

De integratieproef is na de grenscorrectie tweemaal geslaagd. Dezelfde zes afbeeldingen gaven bij herhaling dezelfde aantallen en scores. Onderstaande tijden omvatten de eerste afdrukcontrole, de scorepoging en het beschikbaar maken van de werkkopie. De initiële selectie en interactieve review vallen erbuiten. Dit zijn afzonderlijke ontwikkelmetingen, zonder p95 of claim over snelheid op een telefoon. Hetzelfde integratiescenario controleerde een verkeerd profiel, back-up, herstel en heropenen met gelijke inhoud.

| Wachtrij op de emulator | Gemarkeerd, proef 1 | Blanco, proef 1 | Gemarkeerd, herhaling | Blanco, herhaling |
|---|---:|---:|---:|---:|
| Precision | 4.988 ms | 2.771 ms | 3.491 ms | 3.035 ms |
| Rapid Fire | 3.236 ms | 3.041 ms | 3.052 ms | 2.656 ms |
| BR50 | 3.113 ms | 3.118 ms | 3.476 ms | 2.784 ms |

## Back-up en herstel

[BKP-01 t/m 06](../apps/mobile/test/backup_test.dart) slaagden op de ontwikkelcomputer. Het proefarchief bevat 25 beurten, 100 kaarten, 120 originelen, 10 concepten en 5 onbesliste beoordelingen. Daarbij zitten meerdere profielen, eerdere resultaatversies, Unicode en meerregelige tekst. Na herhaald herstel waren de gegevens en 120 hashes gelijk. Verkeerd wachtwoord, beschadiging, afkapping, extra bytes, onjuiste versie, gesimuleerd opslagtekort en een geïnjecteerde fout voor het vastleggen van de transactie lieten de actieve inhoud intact. Een gewijzigd origineel blokkeerde export. Procesverlies op een werkelijk toestel tijdens een grote herstelactie is nog niet beproefd.

[BKP-07](../apps/mobile/test/large_archive_test.dart) is afzonderlijk ingeschakeld op Windows. Het archief was 2.147.612.485 bytes. De proef gebruikte 32 kleine PNG's met deterministische vulling van de bestanden tot 64 MiB per stuk. Herstel en verificatie van de 32 hashes slaagden in een totale proefduur van 712 seconden. Hoogste gemelde procesgeheugen 211 MiB. Dit test doorvoer van fotobytes. Het aantal kaarten en de hoeveelheid metadata bleven klein. Er is geen Android-geheugenmeting voor deze archiefgrootte.

De [extra uitwisselingsproef](../apps/mobile/test_support/verify_demo_test.dart) gebruikte een afzonderlijk fictief logboek met vier beurten, zes kaarten en zes originelen. De eerste invoer van het wachtwoord op Android werd geweigerd. De ingevoerde tekens waren niet zichtbaar, de precieze oorzaak kon niet worden vastgesteld en er is toen niets vervangen. Met het gecontroleerde testwachtwoord verscheen de voorvertoning van hetzelfde bestand. Na bevestiging is op Android een nieuw archief gemaakt. Het op de computer herstelde archief had dezelfde volledige gegevens en zes identieke fotohashes als het bronarchief. De herhaling via een nieuw herstel na een verwijdering slaagde ook.

## Ondertekende testversie

De gedeelde APK heeft pakketnaam `app.shootingcompanion.logbook`, versie `0.1.0+1`, minimum-API 33 en doel-API 36. Het bestand is 32.950.203 bytes. [De controle](../tools/check-apk.ps1) verifieerde de v2-handtekening, ARM64, het manifest, uitgeschakelde automatische back-up, ZIP-uitlijning, de vijf ELF-bibliotheken met minimaal 16 KiB-uitlijning, de native symbolen en licentiebijlage. Het pakket vraagt geen internet-, netwerkstatus-, directe camera- of brede mediarechten. De systeemcamera en de systeembestandskiezer geven de gekozen bestanden door. De controle op uitlijning is statisch. Het laden op een 16 KiB-toestel moet nog worden beproefd.

| Controle | SHA-256 |
|---|---|
| APK | `efe84de5992a1b544e98495801ae3b0343ad0ace6eba41482313f209b41e974e` |
| Ondertekeningscertificaat | `5161867b920736b3fae980902321980110f345db73a59aea63e13b3c8de1f63c` |

De ARM64-proeven gebruikten de vertaalfunctie van de x86_64-emulator. Op een eerdere ondertekende kandidaat werkten de virtuele camera en de bestandsoverdrachten. Op de daaropvolgende build zijn een voorstel van 9/10, een handmatige toevoeging, verplaatsing bij zoom, verwijdering en herstel gecontroleerd. De bewerkte 15/20 stond na een processtop nog als concept en pas na bevestiging als resultaat. Een koude start onder belasting liep een keer tegen de wachttijd van het testcommando aan. Een latere meting met `am start -W` gaf 7.996 ms. Dit is geen representatieve startmeting voor ARM64-hardware.

Op de voorlaatste ARM64-kandidaat duurde een koude start met dezelfde meetmethode 10.393 ms. Na herstel van het testarchief telde een selectie drie open kaarten. *Alleen als foto bewaren* verplaatste twee losse foto's uit de wachtrij en liet de onbesliste kaart staan. *Ongedaan maken* bracht alle drie de kaarten terug. Na het expliciet inschakelen van de proefstand leverde de synthetische BR50-kaart een voorstel van 250/250 met 25 X en nul open meldingen. De foto nummerde de voorstellen toen inclusief de proefroosjes. In de interface horen de nummers nu bij de 25 wedstrijdvakken. De markeringen houden hun eigen unieke ID.

### Controle van het gedeelde installatiebestand

De ondertekende update is met behoud van het testlogboek op de emulator geïnstalleerd. De uit Android teruggelezen APK had dezelfde SHA-256 als het installatiebestand. Vliegtuigstand stond aan. Het eerder opgeslagen concept met 250/250 en 25 X stond nog klaar. Na openen van de kaart en het rooster kwamen de vaknummers 1 t/m 25 overeen, ook bij het openen van het detail van vak 1. Na *Bevestigen & volgende* verscheen de derde kaart met onbekend scoreprofiel. Na een geforceerde processtop toonden Logboek en Historiek één bevestigd resultaat van 250/250 en twee open kaarten voor de testbeurt. De drie eerdere resultaten bleven afzonderlijk beschikbaar. [Foto](screenshots/br50.png) · [Rooster](screenshots/vakken.png) · [Detail](screenshots/vakdetail.png) · [Hervat logboek](screenshots/voortgang.png) · [Historiek](screenshots/groepen.png)

De eerste koude start van deze APK gaf 8.686 ms. Tijdens de herstart liep het meetcommando na 12.039 ms tegen de tijdslimiet aan. De daaropvolgende schermcontrole vond de app geopend met de verwachte resultaten. De virtuele omgeving gebruikte ARM64-vertaling en draaide naast andere tests. De gewenste opstarttijd is hiermee niet aangetoond.

## Nog te bewijzen

- Twee fysieke ARM64-toestellen, waaronder een Android 13-middenklasser met 6 GB. Echte camera, afgebroken opname, galerij en oriëntatie per fabrikant, temperatuur, opslagtekort, betrouwbare procesherstart en grote archieven.
- P95, tijd tot eerste interactie en correctietijd. Bij losse hostproeven met 5.000 kaarten liep de selectietijd uiteen van 45 tot 396 ms en de totale tijd inclusief berekeningen van 103 tot 684 ms. Dit omvat geen schermweergave of inlezen van de database.
- Vijf gebruikers en zes taken zonder instructie. Grote letterweergave en toegankelijkheid moeten ook op een telefoon worden nagekeken.
- Per profiel minstens twintig onafhankelijke fysieke kaarten en tweehonderd afzonderlijk zichtbare markeringen, twee onafhankelijke annotaties, kaartgebonden splitsing en vooraf vastgelegde meetregels. De oude prototypefoto ontbreekt als controleerbare referentie. Er is geen bewijs voor 95% precisie of recall, foutieve vaktoewijzing, scoreafwijking of automatische dekking in de praktijk.
- De officiële wedstrijdstatus is niet vastgesteld. De lokale BR50-afspraak is een expliciete gebruikerskeuze.
