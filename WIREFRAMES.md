# De app in beeld

De schermen zijn opgenomen op een Android-emulator met fictieve kaarten tijdens de bouw van 0.2.0. Tik op een schermafbeelding voor het volledige formaat.

![Logboek, waarden, totaal, kaart en foto](docs/screenshots/overzicht.png)

| Scherm | Handeling |
| --- | --- |
| [Logboek](docs/screenshots/s2restart.png) | Begin meteen of open de kaart waarmee je bezig was. |
| [Per punt](docs/screenshots/s2values.png) | Tik de waarden aan. Aantal, score en maximum groeien mee. |
| [Alleen het totaal](docs/screenshots/s2darkone.png) | 87 blijft 87 punten als het maximum onbekend is. |
| [Aanduiden](docs/screenshots/s2kaart.png) | Een tik plaatst een punt. Sleep om het te corrigeren. |
| [Op een foto](docs/screenshots/s2photorestore.png) | Bewaar posities ook als de schaal ontbreekt. |
| [Analyse](docs/screenshots/s2analyse.png) | Bekijk de nieuwste kaarten en zie wanneer een percentage ontbreekt. |
| [Vergroten](docs/screenshots/s2close.png) | Zoom in op de punten. De opgeslagen plaatsen veranderen niet. |
| [Eén getal](docs/screenshots/s2one.png) | Bevestig of ga meteen door met een volgende kaart. |
| [In één beurt](docs/screenshots/s2home.png) | Bewaar een reeks waarden en een los totaal naast elkaar. |
| [Kaartgegevens](docs/screenshots/s2more.png) | Kies een afstand of vul die zelf in als je die wilt bijhouden. |
| [Beurt afsluiten](docs/screenshots/s2result.png) | Stop de tijd direct vanuit het logboek. Bewaarde kaarten blijven bereikbaar. |

## Wat gebeurt er bij ontbrekende gegevens?

- Een lege kaart sluit zonder extra concept. Een bewerking blijft bewaard.
- Onbekend maximum laat het totaal intact. De app berekent pas een percentage als er een geldige noemer is.
- Bij een onduidelijke foto kun je de foto of de losse punten bewaren. De app verzint geen ontbrekende waarden.
- Een onbekende afstand sluit de kaart uit van het vergelijkbare verloop. Het resultaat blijft terug te vinden.
- Ontbrekende beelden en mislukte opslag vragen apart aandacht. Verwijder bij een opslagfout de app niet. Probeer opnieuw en controleer het resultaat.

[Handleiding](docs/GEBRUIK.md) · [Testverslag](docs/VALIDATIE.md)
