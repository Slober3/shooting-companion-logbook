# Overdracht aan Astra 6.3 Persistent

## Start

Lees [HANDOFF](HANDOFF.md), [de laatste testresultaten](docs/VALIDATIE.md), [het ontwerp](REBUILD-PLAN.md), [de schermen](WIREFRAMES.md) en [de vrijgavevoorwaarden](ACCEPTANCE.md). Controleer eerst `git status` en `git rev-parse --short HEAD`. Gebruik uitsluitend deze aparte checkout. Is een Graphify-graaf lokaal aanwezig, gebruik dan eerst `graphify query` en controleer bevindingen in de bron. Werk de graaf na wijzigingen bij met `graphify update .`. Houd sleutel-, build- en privémappen buiten versiebeheer en indexering.

Start bij `apps/mobile/lib/main.dart`. De routes staan in `ui/app.dart`. Volg een opname van `media/photos.dart` via `detection/analysis.dart` naar `ui/review.dart` en `data/logbook.dart`. Voor rapportage is `reporting/reports.dart` leidend. Reproduceer de tests met [de ontwikkelinstructies](README.md) op een wegwerpemulator. Een integratietest kan de app verwijderen en daarmee het lokale logboek wissen.

## Besluiten die vaststaan

Android 13+, eigen app-ID en lege start, offline Nederlands logboek. Eerst alle foto's vastleggen, daarna controleren. Drie hoofdbestemmingen en een tandwiel. Drukwerk mag een suggestie zijn. Een scoreprofiel komt van de gebruiker. Alleen de drie ingebouwde profielen met expliciet .22 LR in de optionele proefstand. Gemengd of onbekend blijft handmatig. BR50 hanteert het laagste resultaat per wedstrijdvak en nooit strafpunten. Lege vakken blijven open. Beoordeling en bevestigd totaal zijn zelfstandig. Eerdere versies behouden, één actieve score. Geen coaching, materiaalherkenning, sociale functies, PDF of oude import in v1.

## Vervolg

1. Reproduceer de open toestelproeven op een ARM64-middenklasser met Android 13 en op een recenter toestel. Controleer cameraonderbreking, offline galerij, archieven, p95, 200% tekst en het terugvinden van een kaart na processtop.
2. Voer de zes taken met vijf gebruikers uit en schrijf alle blokkades op. Bewaar geen privébeelden in issues of Git.
3. Scheid vooraf ontwikkeling en toetsing per fysieke kaart. Vraag onafhankelijk beoordeelde gegevens per profiel. Gebruik de oude prototypeaantallen nooit als invoer of toetsnorm.
4. Houd automatische beoordeling experimenteel tot alle profielgrenzen aantoonbaar gehaald zijn. De benoeming van een nieuwe versie overschrijft geen bestaande score.
5. Voeg aan `HANDOFF.md` per checkpoint de commit, testopdracht, resultaat, fouten, nog ontbrekend bewijs, eerstvolgende taak en eventuele beslissing toe. Maak geen onbekende uitkomst groen.

Er is geen productbeslissing nodig om de huidige v1 te testen. Uitbreiding naar oude archieven of PDF vergt een aparte opdracht. Het ontbreken van onafhankelijke labels of toestellen is een bewijsbeperking.
