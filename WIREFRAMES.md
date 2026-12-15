# Schermontwerp

De schermen gebruiken petrolgroen, gebroken wit, mint en amber. Het donkere thema volgt dezelfde hiërarchie. Een tekst en icoon maken de status leesbaar zonder de kleur. Stabiele cijferbreedte, grote acties en omloop bij grotere tekst gaan voor een vast aantal kolommen.

De beelden hieronder zijn Android-emulatoropnamen met fictieve kaarten. Kleine verschillen tussen de schermen en de uiteindelijke versie zijn mogelijk. De wireframes beschrijven ook de uitzonderingen.

## 1. Logboek

<img src="docs/screenshots/home.png" width="245" alt="Startscherm zonder gegevens"> <img src="docs/screenshots/resumed.png" width="245" alt="Vijf synthetische kaarten na een herstart">

```text
Logboek                                  ⚙
Vandaag
╭────────────────────────────────────────╮
│ ACTIEVE BEURT                15 dec    │
│ Sportcentrum                           │
│ [01 ✓] [02 ?] [03 ◷] [04 ✓] [+]       │
│ 4 kaarten · 2 bevestigd                │
│ 2 open · 1 onbeslist                   │
│ ▰▰▰▰▱▱▱▱                              │
│          Verder controleren            │
│           Foto’s toevoegen             │
╰────────────────────────────────────────╯
              + Nieuwe beurt
Recente beurten               Alles bekijken
[foto] 10 dec · 2 kaarten           181/200
[foto]  3 dec · 1 kaart               42/50
Logboek         Historiek          Analyse
```

* Leeg. Eén grote actie voor de eerste beurt en een aparte ingang voor oude foto-ZIP's.
* Geen actieve beurt met wel open kaarten. Een fotostrook toont de volgende controles met de aantallen per wachtrij. Verder controleren loopt over de geselecteerde beurten.
* Fout. De laatst ingevulde gegevens blijven in beeld en de melding over de mislukte opslag biedt opnieuw proberen.
* Twijfel. Een open kaart verschijnt naast de bevestigde score. Een opgeslagen foto zonder resultaat kan uit de wachtrij.

## 2. Beurt aanmaken en verzamelen

<img src="docs/screenshots/new.png" width="235" alt="Nieuwe beurt"> <img src="docs/screenshots/batch2.png" width="235" alt="Lijst van synthetische kaarten"> <img src="docs/screenshots/zip.png" width="235" alt="Lokale foto-ZIP kiezen">

```text
‹ Nieuwe beurt                            ⋮
Kaarten toevoegen                        ▣
Dinsdag 15 december 2026
[      Camera     ] [      Galerij       ]
             Handmatig invoeren
Gegevens van de beurt                     ▾
  Datum · Locatie
  Kaarttype                  Later kiezen ›
  Scoreprofiel                   Onbekend ›
  Afstand           Verwacht aantal
  Discipline        Notities
         Automatisch lokaal bewaren
```

Na de eerste foto blijft de verzamelmodus open. Een rooster is handig met herkenbare foto's. Een lijst laat meer tekst en een mogelijke bijlage zien. De primaire knop onderaan start de controle. Eerdere keuzes kunnen lege velden van nog onaangeroerde kaarten aanvullen. Een kaartspecifieke instelling blijft staan.

* Leeg. Vandaag is ingevuld. Alle overige gegevens mogen later volgen.
* Fout. Een ontbrekend of onleesbaar beeld krijgt een eigen melding. De andere kaarten blijven beschikbaar. Hervat een onderbroken fotokeuze bij terugkeer.
* Twijfel. Een hashduplicaat in de galerij vraagt om bevestiging. De archiefimport negeert identieke originelen. Dicht op elkaar gemaakte foto's verschijnen afzonderlijk met een voorstel om ze te koppelen. Geen automatische samenvoeging.
* ZIP. Bekijk datums en miniaturen, selecteer per dag of foto en controleer het aantal nieuwe beurten. Zonder herleidbare dag wacht de opname op een expliciete datum.

## 3. Kaartreview

<img src="docs/screenshots/review.png" width="235" alt="Voorbeeld van een voorlopige controle met twijfelpunten"> <img src="docs/screenshots/controle-donker.png" width="235" alt="Voorlopig resultaat in donkere weergave">

```text
‹ Kaart 2 van 4                     ↶    ⋮
  15 dec 2026
◷ Voorlopig                       87 / 100
ISSF Precision          Indicatieve score
╭────────────────────────────────────────╮
│                                        │
│                ①    ②                  │
│            ③    ?④                     │
│                 ⑤        ◇⑥            │
│                                        │
╰────────────────────────────────────────╯
      ↶ Links     Draaien    Rechts ↷
 + Punt    Zoom     Passend    Ringlijnen
 7 gekozen · 2 open                 Misser
 Controleer wat op de foto zichtbaar is
 Kaart en scoreprofiel                   ▾
 Foto’s en referentie                    ▾
 Pogingen en resultaten                  ›
          Bekijk volgende twijfel
               Later bekijken
```

Tik op een markering of de bijbehorende regel om het detail te vergroten. De keuzes zijn bevestigen, een zeker aantal invullen, verplaatsen, onbeslist laten of uitsluiten. Een nog onzekere overlap of grens verhindert bevestiging van een berekende score. De vaste actiebalk wisselt tussen de volgende twijfel en bevestigen. Een apart bekend resultaat kan ook bij een onbesliste foto.

* Leeg. Een foto kan aan een kaart zonder voorstellen worden toegevoegd. Een handmatig totaal vereist alleen score en maximum. Bij BR50 is het maximum 250.
* Fout. Een mislukte uitlijning laat de foto staan en biedt handmatige hoeken, een nieuwe opname of een apart resultaat. Een ontbrekende werkkopie kan opnieuw worden aangemaakt uit het origineel.
* Twijfel. Een onzeker type of meetprofiel heeft geen berekende totaalscore. Een verwacht aantal verandert de kaart nooit. Een foto zonder beslissingen mag met *Alleen foto bewaren* naar Historiek. Een profielvoorstel is geen gekozen profiel.
* Uitlijning. Kies vier papierhoeken in de aangegeven volgorde en controleer de geprojecteerde ringlijnen. Draaien of veranderen van de kaart vraagt aandacht voor bestaande posities.

### BR50

<img src="docs/screenshots/br50.png" width="226" alt="Voorlopige score met 25 genummerde vakken"> <img src="docs/screenshots/vakken.png" width="226" alt="Dezelfde 25 vakken in het rooster"> <img src="docs/screenshots/vakdetail.png" width="226" alt="Uitvergroot eerste vak met correctiemenu">

De schermen tonen een synthetische proef met ingevulde vakken. Het schema hieronder toont de andere mogelijke toestanden.

```text
23 / 25 vakken ingevuld
01 ✓    02 ✓    03 ?    04 ✓    05 ✓
06 ✓    07 ×    08 ✓    09 ✓    10 ✓
11 ✓    12 ✓    13 ○    14 ✓    15 ✓
16 ✓    17 ✓    18 ✓    19 ✓    20 ✓
21 ✓    22 ✓    23 ✓    24 ✓    25 ✓
○ open     ✓ gekozen     ? twijfel    × meer
                Misser in vak 13
    Laagste per vak · geen strafpunten
```

Een vak selecteren vergroot het juiste deel van de kaart. De nummers op de foto, in de lijst en in het rooster horen bij dezelfde wedstrijdvakken. Proefroosjes blijven afzonderlijk. Een leeg vak blijft open tot je het zelf beoordeelt.

## 4. Historiek

<img src="docs/screenshots/historiek.png" width="245" alt="Gegevens na herstel van het testarchief">

```text
Historiek                          ZIP    ⚙
[ Zoek locatie, kaart of notitie          ]
[Periode] [Kaarttype] [Meer] [Open kaarten]
3 beurten · 5 kaarten     CSV · 4 bevestigd
December 2026
[foto] 15 dec · Sportcentrum
       ISSF Precision · 15 m
       2 kaarten · 1 open          87/100 ›
[foto] 10 dec · 2 kaarten         181/200 ›
[foto] 03 dec · 1 kaart             42/50 ›
Logboek         Historiek          Analyse
```

* Leeg. Maak een eerste beurt. Zonder zoekresultaten zijn de filters nog zichtbaar en in één actie te wissen.
* Fout. Een ontbrekende afbeelding laat een pictogram zien. Andere gegevens en bevestigde resultaten blijven bereikbaar.
* Twijfel. Zoek op vermoedelijk kaarttype via Meer. Dit staat los van een bevestigd kaartprofiel. Open kaarten zijn als selectie achter elkaar te bekijken.
* Export. De knop geeft het aantal actieve resultaten in de selectie. Zonder resultaten verschijnt er geen lege exportactie.
* Open kaarten. Kies *Selectie controleren* of archiveer de losse foto's na controle van het getoonde aantal. De voortgang telt over beurten heen. De actie *Ongedaan maken* verschijnt direct na archivering. Het filter *Alleen foto* laat toe om later één of meer kaarten weer in de wachtrij te zetten.

## 5. Analyse en instellingen

<img src="docs/screenshots/analyse.png" width="245" alt="Gewogen verloop met drie synthetische kaarten"> <img src="docs/screenshots/herstel.png" width="245" alt="Controle van de inhoud voor herstel van het testarchief">

```text
Analyse                                   ⚙
[Periode] [Kaarttype] [Meer]
SCOREVERLOOP
ISSF Precision · 15 m · gekozen meetprofiel
88,9%          311 / 350 · 3 kaarten
100 ──────────────────────────────────
 90 ───────────────●─────────●────────
 80 ───●──────────────────────────────
       3 dec                15 dec
             Bekijk kaarten
Beurten vergelijken                       ▾
Fotocontrole
  Voorstel en controle                    ▾
  Fotoproblemen                           ▾
```

Eén resultaat heeft nog geen lijn. Zonder vergelijkbare groep staat er wat ontbreekt. De fotomeldingen blijven bruikbaar zonder score. Via de grafiek of lijst kom je bij de bijbehorende kaart. Bij grote tekst verschuiven gekoppelde velden onder elkaar.

Instellingen groeperen de experimentele optie, kaartprofielen met bron en teststatus, recente keuzes, back-up met wachtwoord en herstel met voorvertoning, ZIP-import, thema en licenties. Fout of annuleren bij herstel laat het actieve logboek staan.
