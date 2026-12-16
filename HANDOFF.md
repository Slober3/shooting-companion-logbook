# Voortgang · 16 december 2026

**Versie** · [v0.2.0-alpha.2](https://github.com/Slober3/shooting-companion-logbook/tree/v0.2.0-alpha.2) vanaf commit `82b01df`. De bron voor de releasebuild is gecontroleerd tegen de gepubliceerde code in apps/mobile, packages en native. SHA-256 van het installatiebestand staat in het [testverslag](docs/VALIDATIE.md).

## Stand van zaken

De eerste actie opent de invoer. Kaarten kunnen losse waarden, één totaal, een tekening of een foto bevatten. Volgende gaat door in dezelfde modus. Beurten hebben corrigeerbare tijdregistratie. Een foto kan zonder schaal worden bewaard. Historiek en Analyse blijven bereikbaar bij ontbrekende velden. Automatische voorstellen staan standaard uit.

De controle omvatte 90 pakkettests, 117 app-tests, drie native testprogramma’s, twee Android-integratietests en een installatie in vliegtuigstand. De 2 GiB-hosttest was in deze ronde overgeslagen. Zie [testverslag](docs/VALIDATIE.md) en [schermen](WIREFRAMES.md).

## Volgende toets

1. Controleer de dagelijkse invoer, afsluiten, heropenen en herstel met vijf kaarten op een fysieke Android 13-telefoon en een recenter toestel. Controleer verlies van cameratoegang en het onderbreken van een opname.
2. Meet taaktijden en toets 200% tekst en schermlezers op het toestel. Meet ook de grote herstelproef met dummybestanden.
3. Valideer automatische voorstellen afzonderlijk met de [onafhankelijke toetsset](ACCEPTANCE.md). Houd Rapid Fire-uitsneden handmatig. Er is geen onderbouwing voor brede herkenningsclaims.

Er staat geen productbesluit open voor de handmatige invoer. De ontbrekende praktijkmetingen blijven voorwaarden voor algemene vrijgave.
