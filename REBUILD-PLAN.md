# Shooting Companion Logboek

## Invoer en navigatie in 0.2.0

De logboekknoppen openen de invoer rechtstreeks. De kaarteditor combineert de foto of tekening, losse waarden en het totaal in één scherm. Standaardwaarden zijn optioneel. Begin, einde en de nettoduur staan op de beurt. Open kaarten blijven bestaan bij afsluiten.

De belangrijkste codepaden zijn [snelle invoer](apps/mobile/lib/ui/journal/quick_add.dart), [tijdcorrectie](apps/mobile/lib/ui/journal/visit_time.dart), [kaarteditor](apps/mobile/lib/ui/review.dart), [gebaren en lagen](apps/mobile/lib/ui/board), [fotobewaring](apps/mobile/lib/media/photos.dart), [documentcamera](apps/mobile/android/app/src/main/kotlin/app/shootingcompanion/logbook/DocumentCamera.kt) en [rapportage](apps/mobile/lib/reporting/reports.dart).

De tijdregistratie gebruikt opgeslagen tijdstippen en onderbrekingen. Een geopende beurt blijft lopen na het sluiten van de app. In de CSV herhalen de beurtvelden zich op iedere regel met hetzelfde beurt-ID. Het overzicht telt de nettoduur van iedere geselecteerde beurt eenmaal. Tijdstippen worden in UTC bewaard en lokaal weergegeven. De administratieve dag blijft afzonderlijk bewaard.

Op een foto zonder schaal gebruikt de kaart genormaliseerde beeldcoördinaten. Uitlijnen hergebruikt de posities en vraagt controle. Deelfoto’s blijven buiten de trend. BR50 werkt zonder strafpunten. Automatische voorstellen zijn optioneel en standaard uit. De praktische grenzen staan in het [testverslag](docs/VALIDATIE.md).

De keuzelijst voor afstand zet 15, 25 en 50 m vooraan op verzoek van de gebruiker. De aanvullende keuzes volgen de voorbeelden op de [ISSF-wedstrijdkalender](https://www.issf-sports.org/competitions) en in het [Vlaams disciplineoverzicht](https://www.sportschieten.be/public-file-view/5269/verschillende-disciplines-met-korte-info.pdf). Typen en leeg laten blijven mogelijk.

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

## Lokale opslag

SQLite-schema 1 heeft `visits`, `cards` met een vreemde sleutel naar de beurt, `photos` en `preferences`. Een kaart bewaart het concept, de volledige profielsnapshot, de verwijzingen naar media, opeenvolgende controles, analysepogingen inclusief fouten, beslissingen en resultaatversies in één JSON-record. Het actieve resultaat is de laatste bevestiging. Deze bundeling maakt het vervangen per kaart atomair. De keerzijde is dat zeer lange geschiedenissen meer schrijfwerk en geheugen vragen. De toepassingslaag controleert fotorelaties bij het lezen. Een geroteerde werkkopie is afgeleid en heeft een eigen schaalreferentie. Zoomen en verschuiven zijn alleen weergavetoestand.

Elke kaart heeft hoogstens één bevestigd resultaat. Een nieuw concept laat dit resultaat staan tot een volgende bevestiging. Een los totaal blijft zonder noemer buiten de percentages. De gewogen trend groepeert vergelijkbare kaarten met een bekende afstand en gelijke telregels. Kaarten zonder schaal mogen als fotoposities worden opgeslagen. Een toelichting op ontbrekende gegevens staat bij het resultaat zelf.

Een volledige back-up bevat ook foto’s, instellingen, revisies en concepten. Controleer het archief voor vervanging en behoud de bestaande opslag als herstel mislukt. Zie de [gebruikershandleiding](docs/GEBRUIK.md) voor de stappen en [acceptatiecriteria](ACCEPTANCE.md) voor foutproeven.

## Profielen

Gebruik [de vastgelegde profielen](apps/mobile/lib/domain/profile.dart) voor de definitie en herkomst per versie. Een gewijzigde bibliotheek mag eerdere resultaten niet herschrijven. Het lokale BR50-profiel telt de laagste bevestigde waarde per wedstrijdvak en nooit strafpunten. Proefvakken blijven apart. De automatische analyse blijft standaard uit. Een onbekende combinatie vereist geen gok over materiaal.

## Volgende toets

Controleer eerst de dagelijkse handelingen op een fysieke telefoon in vliegtuigstand. Toon bij de bespreking een werkende invoer, een hervatbaar concept en een herstel uit een testarchief. Meet herkenning afzonderlijk, uitsluitend met onafhankelijke annotaties per kaart. De ontwikkelstatus en ontbrekende metingen staan in [HANDOFF.md](HANDOFF.md).
