# Scorelog

Een klein Nederlandstalig Android-logboek voor 2D-scoreberekening op concentrische ringdiagrammen, statistische clusteranalyse en handmatige cijferregistratie. Alles blijft in de privéopslag van de app. Er zijn geen netwerkrechten, accounts of externe diensten.

- **BR50 (25 sub-diagrammen)** ondersteunt zowel interactieve 2D-plaatsing van `(x, y)`-coördinaten per vak (50×50 mm, ringen 5–10 + X + 4-puntenzone, laagste score per vak zonder strafpunten, max. 250) als directe cijferinvoer.
- **ISSF (één groot diagram)** ondersteunt ISSF Precision (ringen 1–10 + X) en ISSF Rapid Fire (ringen 5–10 + X) met directe 2D-coördinaatinvoer of handmatige eindscore.
- **Exacte cirkelranddetectie** gebruikt exacte decimale kwadraatafstanden (`BigDecimal`, zonder floating-point afrondingsfouten) voor zowel **binnenwaartse** (`d ≤ R + r`) als **buitenwaartse** (`d + r ≤ R`) randdetectie met instelbare puntdiameter.
- **2D-clusteranalyse** berekent rechtstreeks uit de `(x, y)`-coördinaten: Extreme Spread (hart-op-hart én inclusief puntdiameter), Mean Radius, horizontale (X) en verticale (Y) variantie en standaardafwijking, zwaartepunt (Centroid) t.o.v. `(0, 0)`, automatische outlier-detectie (met cijfers *inclusief* én *exclusief* uitschieters) en aandachtspunten. Voor BR50 worden statistieken zowel per individueel sub-diagram als geaggregeerd over het volledige vel getoond.
- **Historiek & Evolutie** bewaren alle sessies (inclusief exacte coördinaten in SQLite) en tonen score-evolutie én terugkerende 2D-clusterpatronen over sessies heen.

## Betekenis van de cijfers

Elk vak bevat één decimaal getal of blijft open. Een nieuwe waarde vervangt de vorige. Een ingevoerde nul telt mee. Een deel van de ingevulde vakken geeft een deelsom. Als alle vakken ingevuld zijn, geldt hun som als totaal. Een eigen eindscore heeft voorrang, ook bij nul. Bij een 2D-diagram worden de vak- en totaalscores automatisch uit de geplaatste `(x, y)`-punten berekend.

Zonder bekend maximum blijft een totaal apart. De grafiek combineert uitsluitend vergelijkbare reeksen. Open en onvolledige sessies staan apart van berekende gemiddelden.

## Lokaal bouwen en controleren

Gebruik Linux, Bash, zip, Python 3 en een JDK met ondersteuning voor Java 17. Installeer vooraf Android SDK Platform 36 en Build Tools (35.0.0 of 36.0.0) en stel `ANDROID_HOME` in op die SDK. Na installatie van deze vereisten werkt de bouw offline.

```bash
bash tests/run.sh
bash build.sh
```

De lokale test-APK staat in `build/Scorelog-1.1.0.apk`. Het pakket is `org.scorelog.manual` voor Android 9 en hoger. Het bouwscript maakt bij de eerste uitvoering een lokale testsleutel aan. Houd de volledige map `build/` privé. Deze testondertekening is uitsluitend bedoeld voor lokale ontwikkeling.

## Bronindeling

De Java-bestanden staan in `app/src/org/scorelog/manual/`.

| Onderdeel | Bestanden |
|---|---|
| Schermen en navigatie | `MainActivity` en `Ui` |
| 2D-scoregeometrie | `TargetGeometry` |
| 2D-clusteranalyse | `ClusterAnalyzer`, `ClusterPlotView`, `ClusterPanel` |
| 2D-diagraminvoer | `TargetDiagramView`, `DiagramSheet` |
| Invoer en totalen | `Logbook`, `Ledger`, `ScoreSheet` |
| Geordende vakwaarden | `BoxReport` en `BoxTable` |
| Opslag in SQLite | `Archive` |
| Beschrijvende tijdlijn | `Journal`, `Analysis` en `ScoreChart` |

De tests in `tests/` gebruiken fictieve getallen. Het logboek kent geen online reservekopie. Verwijderde sessies of gewiste appgegevens kunnen niet door de app worden teruggezet.
