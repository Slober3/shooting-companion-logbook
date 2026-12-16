# Testverslag 0.2.0 · 16 december 2026

**Status** · Android-alpha voor evaluatie. De handmatige invoer en lokale opslag zijn getest op de ontwikkelcomputer en emulator. Een vrijgave voor algemeen gebruik vereist de resterende toestel- en gebruiksproeven uit [ACCEPTANCE.md](../ACCEPTANCE.md).

## Ondertekende app

| Controle | Uitkomst |
| --- | --- |
| App-ID | `app.shootingcompanion.logbook`, versie 0.2.0, versiecode 2 |
| Platform | Android 13 en hoger, minimaal API 33, doel-API 36, alleen arm64-v8a |
| Bestandsomvang | 34.754.975 bytes |
| SHA-256 van APK | `c8dc17decf856e8c31ee12e42be4b719ae09dab91eca0fc7b5db12d45ecefb54` |
| Certificaat SHA-256 | `5161867b920736b3fae980902321980110f345db73a59aea63e13b3c8de1f63c` |
| Controle | APK Signature Scheme v2 geldig. Alle zeven native bibliotheken hebben minimaal 16 KiB uitlijning. |
| Rechten | Camera en app-eigen ontvangerbeveiliging. Geen internettoestemming. |
| Installatie | Vliegtuigstand aan, geïnstalleerde APK teruggelezen en vergeleken. SHA-256 identiek. |

## Invoer en gegevensbehoud

Met fictieve gegevens op een Android-emulator met ARM64-vertaling zijn de volgende routes uitgevoerd.

- **Score** opende meteen het toetsenblok. De invoer 9, 8, 10, 7, X en 0 gaf 44/60, zes waarden en één X. **Volgende** opende een lege tweede kaart. Bij **Totaal** bleef 87 een los getal, ook in Analyse. Beide resultaten bleven in de beurt staan.
- **Aanduiden** opende een tekening zonder verplichte velden. Na vier tikken, zoomen, geforceerd afsluiten en hervatten bleven de vier punten en 32/40 beschikbaar.
- Bij een geïmporteerde synthetische foto kwamen vier handmatige posities zonder schaal na procesherstart terug. Er verscheen geen gefingeerde score. Een afgebroken camerasessie behield een afgeronde emulatoropname in de juiste beurt.
- De uitstap van **Beurt afsluiten** naar **Score** liet tijdens de proef een melding over het volgende scherm staan. In de definitieve APK is dezelfde overgang gecontroleerd. De melding verdwijnt nu zodra een nieuwe invoer opent. Een regressietest controleert ook het vervallen na zes seconden.
- De schermen zijn tijdens de ontwikkeling van 0.2.0 vastgelegd. De laatste installatieproef controleerde het behoud van het logboek, de fotoposities en de herstelde overgang na afsluiten. De testversie voor de automatische integratietests heeft een afzonderlijke debughandtekening en draaide daarna op de wegwerpemulator.

## Geautomatiseerde controles

| Onderdeel | Resultaat |
| --- | --- |
| Dart-analyse van app, tests, integratie en testondersteuning | Geen meldingen |
| Zes gedeelde pakketten | 90 geslaagd, verdeeld over 10, 6, 42, 24, 6 en 2 tests |
| Flutter op de ontwikkelcomputer | 117 geslaagd. Eén aparte 2 GiB-test overgeslagen |
| Opmaak | Vier pixelcontroles op ongewenste lijnen, licht en donker, 100% en 200% tekst. Ook tests voor gebaren, concepten, heropenen, tijdcorrectie en ongedaan maken |
| Herstel | De herhaaltest met 25 beurten, 100 kaarten en 120 originelen slaagde. Foutproeven omvatten onder meer gewijzigd bronmateriaal en verweesde relaties |
| Historiek | Test met 5.000 kaarten geslaagd. Geen p95-meting op een fysiek toestel |
| Native tests op Android x86_64 | vision_core_tests, vision_c_abi_smoke en opencv_candidate_detector_tests geslaagd |
| Android-integratie | Volledige kaarten, hervatten, back-up en aparte proef voor uitsneden geslaagd |

De pakketten en native tests zijn vóór de laatste interfacecorrecties uitgevoerd. De 117 Flutter-tests, beide integratietests en de statische controle zijn daarna gedraaid. De afzonderlijke grote archiefproef is voor deze build niet herhaald. De [bouwinstructies](../README.md) beschrijven de testcommando’s.

## Synthetische foto's

Per profiel is één synthetisch voorbeeld met markeringen gebruikt, plus één blanco voorbeeld. De tabel toont de laatste debugrun op de emulator. De overeenkomsttolerantie was 2 mm. Tijd geldt voor één uitvoering per gemarkeerde kaart, inclusief uitlijning. Dit is geen prestatiebenchmark.

| Profiel | Gevonden / referentie | Voorstellen op blanco | Grootste afwijking | Voorstel | Tijd |
| --- | ---: | ---: | ---: | ---: | ---: |
| Precision | 1 / 1 | 0 | 0,195 mm | 9/10 | 6.814 ms |
| Rapid Fire | 1 / 1 | 0 | 0,195 mm | 10/10 | 5.521 ms |
| BR50 | 35 / 35 | 0 | 0,533 mm | 250/250 | 3.887 ms |

De BR50-test bevat tien proefvakken. Ze dragen niet bij aan de score. De Precision-uitsnede met handmatig aangegeven uitlijning leverde één voorstel en 9/10 op. Bij een eerdere Rapid Fire-uitsnede met één testmarkering ontstonden veertien voorstellen. Deze route is uitgeschakeld. De regressietest bewaart een handmatig beoordeelde uitsnede.

## Wat nog ontbreekt

- Geen onafhankelijke precisie, recall of scoreafwijking voor echte kaarten. De vereiste toetssets met minimaal twintig verschillende fysieke kaarten per profiel ontbreken. De herkenning blijft uit bij installatie. Alle berekende scores blijven indicatief.
- Geen fysieke Android-camera, geen test op een middenklassetelefoon, geen meting van geheugendruk of batterijverbruik op ARM64. De emulator gebruikt vertaling en een gesimuleerde camera.
- Nog geen gebruikstest met vijf deelnemers, tijdmeting per taak, praktijkcontrole van alle toestelvarianten of officiële wedstrijdvalidatie. De offline proef is geen garantie dat externe mediaproviders ook zonder internet bestanden kunnen leveren.
