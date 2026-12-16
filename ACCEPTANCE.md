# Acceptatie van Shooting Companion Logboek

## Invoer en interactie voor 0.2.0

| Test | Vereiste |
|---|---|
| INV-01 | Eén tik op Aanduiden opent een kaart zonder vraag naar een profiel. Terug vanuit een onaangeraakte kaart laat geen lege beurt achter. |
| INV-02 | Per punt telt iedere waarde één keer. Een correctie vervangt het actieve resultaat. |
| BEU-01 | Start, einde, onderbreking en heropenen blijven behouden. Oude records zonder begin krijgen geen fictieve duur. |
| BEU-02 | De klok kan over middernacht lopen. Een wijziging van de administratieve dag wist een onjuiste automatische tijd. |
| UI-01 | Geen boven- of onderrand bij de uitgeklapte opties. Minimaal 8 logische pixels vrije ruimte rond Discipline in licht en donker bij 100% en 200%. |
| UI-02 | Zoomen en scrollen voegen geen punt toe. Posities zonder schaal mogen met lege score bewaard worden. |
| IMG-06 | Camera vraagt pas toestemming na keuze. Kader Kaart, Deel en Uit veranderen geen opgeslagen pixels. Een onderbroken reeks behoudt afgeronde opnamen. |
| UI-03 | Beurt afsluiten en direct een kaart starten | De melding sluit bij navigatie en verdwijnt ook vanzelf na zes seconden |
| VIS-19 | Automatische voorstellen standaard uit. Deelfoto van Rapid Fire blijft handmatig, ook na opt-in. |
| EXP-02 | CSV bevat start, einde, nettoduur en pauzes per beurt. Elke bevestigde kaart krijgt één regel. |

De [uitvoering en resterende toestelproeven](docs/VALIDATIE.md) worden apart bijgehouden.

## Vrijgavecriteria

Deze grenzen zijn vooraf gekozen voor een volgende vrijgave. De kolom met bewijs hoort in [VALIDATIE.md](docs/VALIDATIE.md). De aanwezigheid van een test betekent op zichzelf geen goedkeuring. Een ontwikkel-APK kan voor evaluatie worden gedeeld met expliciete beperkingen.

## Functionele matrix

| ID | Proef | Vereist |
|---|---|---|
| LOG-01 | Beurt zonder optionele velden | Bewaarbaar, ontbrekende waarden onbekend |
| LOG-02 | Vijf kaarten | Vijf unieke relaties binnen dezelfde beurt |
| LOG-03 | Verander beurtdatum | Historiek, selectie, trend en CSV gebruiken dezelfde lokale dag |
| LOG-04 | Bewerk, annuleer, corrigeer en bevestig tweemaal | Originele revisie intact, maximaal één actieve score |
| LOG-05 | Verwijder kaart en beurt met gedeelde afbeelding | Aantallen in bevestiging en behoud gedeelde bytes |
| DRF-01/02 | Stop Android tijdens invoer en tijdens review | Laatste duurzame concept, media en besluiten hervatbaar |
| IMG-01/02 | Tien foto's en een duplicaat | Individuele opslag, expliciete keuze voor dubbel in galerij |
| IMG-03 | Onleesbare of alleen-extern beschikbare foto | Begrijpelijke afzonderlijke fout, andere foto's behouden |
| IMG-04 | Gedraaide EXIF en handmatig links/rechts | Geen wijziging aan bron, coördinaten horen bij de gekozen draaiing |
| IMG-05 | Onderbroken systeemcamera | Android levert bestand terug of de app toont een herstelbare melding |
| ZIP-01 | Ongeldige dagen, ontbrekende datums en dubbele media | Voorvertoning, uitstel of expliciete datum, geen stilzwijgende duplicaten |
| ZIP-02/03 | Fout voor commit, overgeslagen opname, herhaalde import | Geen half logboek, andere beurten intact, herhaling telt niets dubbel |
| ZIP-04/05 | Alleen de geselecteerde open foto’s archiveren, ongedaan maken en heropenen | Geen score, verlies of duplicaat. Latere wijzigingen blokkeren een achterhaalde opdracht voor de hele selectie |
| REV-01 | Toevoegen, verplaatsen, uitsluiten, undo en inzoomen | Eenduidige posities, terugkeer na herstart |
| REV-02/03 | Overlap en lege vakken | Geen vooraf opgegeven aantal, geen verzonnen punten, missers of multipliciteit |
| REV-04 | Handmatig resultaat bij onbesliste foto | Eén bevestigd totaal met onafhankelijke fotostatus |
| REV-05 | Heranalyse, late taak en profielwijziging | Vroegere resultaten leesbaar, geen overschrijving van recentere wijzigingen |
| REV-06 | Alleen foto bewaren, heropenen en dan resultaat bevestigen | Eerst geen CSV-regel, vervolgens één |
| SCO-01 | Onbekend profiel, ongeldige schaal of verkeerde versie | Geen berekende score |
| SCO-02 | Lijncontact, X, expliciete misser en herberekening na profielwijziging | Vaste referentie-uitkomsten blijven gelijk |
| SCO-03 | BR50 open vak, proefroos, dubbele waarde, multipliciteit | Open betekent onbekend, laagste per wedstrijdvak, nul strafpunten, maximum 250 |
| ANA-01/02 | Reeksen van verschillende lengte, afstand of regels | Som van scores / som van maxima per juiste groep |
| ANA-03 | Mislukte of herhaalde fotopoging, wijziging na beoordeling | Eerste fotocontrole telt eenmaal, originele vergelijking blijft bestaan |
| ANA-04 | De eerste fotobevestiging heeft een ander maximum dan het voorstel | Correcties blijven zichtbaar, de twee scores blijven buiten de gemiddelde afwijking. Een latere revisie wordt geen vervangende vergelijking |
| EXP-01 | Zoekopdracht en actieve filters | Eén veilige CSV-regel per passend actief resultaat. Unicode, aanhalingstekens, regeleinden en formuletekens correct |
| OFF-01 | Vliegtuigstand vanaf de eerste start | Geen account, downloads, telemetrie of netwerkvereiste |
| BKP-01 t/m 07 | Zie herstelmatrix | Integriteit en herstel aantoonbaar, foutpaden behouden geldige toestand |

## Fotomatrix

Gebruik neutrale synthetische rasters met vaste invoer, apart van echte foto's. Handmatige hoeken mogen alleen in afzonderlijke kalibratieproeven voorkomen. Beelden voor automatische registratie krijgen geen invulhulp. Toon het meetresultaat voor de eerste poging ook bij een fout.

| ID | Afbeelding | Verwachte behandeling |
|---|---|---|
| VIS-01 | Blanco varianten van alle drie profielen | Nul voorstellen |
| VIS-02/03 | Donkere en lichte drukzone | Afzonderlijk zichtbare markeringen meenemen |
| VIS-04 | Ringlijn onder de markering in beide zones | Geen blinde strook rond drukwerk |
| VIS-05 | Cijfers en lijnen zonder beschadiging | Geen voorstel |
| VIS-06 | Sticker en nietje | Geen zelfstandige markering |
| VIS-07 | Plaatselijke schaduw, ook over de gedrukte rand | Geen fictieve markeringen |
| VIS-08 | Reflectie of uitgebleekt vlak | Zichtbare waarschuwing |
| VIS-09 | Mild scheve foto | Automatisch registreren met correcte oriëntatie |
| VIS-10 | Afgesneden papierrand | Geen betrouwbare schaal of automatische score |
| VIS-11 | Beschadiging buiten de zwarte zone, nabij buitenring | Niet wegfilteren |
| VIS-12 | Deels overlappend | Expliciet twijfelgeval |
| VIS-13 | Identieke, geheel samengevallen pixels | Geen tweede punt afleiden. Een onzichtbare overlap blijft mogelijk |
| VIS-14 | Sterke onscherpte of te weinig pixels | Handmatige uitweg, geen berekende totaalscore |
| VIS-15 | Verkeerd ingebouwd profiel | Afwijzing of handmatige controle |
| VIS-16 | BR50 met lege en meervoudige vakken | Open vakken en laagste waarde afzonderlijk controleren |
| VIS-17 | BR50 met proefroosjes | Proefroosjes buiten score houden |
| VIS-18 | Grensgeval | Twijfel en bewuste controle van lijncontact |

`PROEF-01` is een ontbrekende oude proef. VIS-04, VIS-11, VIS-12 en VIS-13 dekken de gemelde fouttypen. Resultaten van een nieuwe dataset mogen de ontbrekende referentie niet stilzwijgend vervangen.

## Onafhankelijke praktijkmeting

Voor elk van ISSF Precision, ISSF Rapid Fire en WRABF BR50 afzonderlijk gelden minimaal **20 fysieke toetskaarten en 200 afzonderlijk zichtbare referentiemarkeringen**. Ontwikkelbeelden komen daar bovenop. Bewaar bestanden en annotaties privé. Maak de splitsing op fysieke kaart vóór enige afstelling. Verdeel meerdere opnamen van dezelfde fysieke kaart nooit over beide verzamelingen. Is de toetsset gebruikt om de software aan te passen, kies dan voor de nieuwe versie een verse toetsset.

Twee menselijke beoordelaars werken onafhankelijk. Laat verschilpunten afzonderlijk beoordelen. Leg echte onzekerheid apart vast. Voor een geldig resultaat moeten drukwerk, afmetingen, toepasselijke regels en scoreprofiel expliciet bekend zijn. Onbekend en gemengd leveren geen referentie voor automatische scoring.

Ken bij een vaste tolerantie van **2,0 mm** maximaal één voorstel per zichtbare referentie toe, met maximaal aantal koppelingen en op BR50 hetzelfde vak. Tel extra voorstellen als fout-positieven. Laat mislukte registratie van een geschikte foto meetellen met alle gemiste punten. Gebruik één vooraf gekozen primaire opname per fysieke kaart. Rapporteer herkenning van overlap, uitsneden, randgevallen en ongeschikte opnamen daarnaast apart. Meld aantallen, spreiding, plaatsingsfout en 95%-intervallen met de fysieke kaart als eenheid.

| Maatstaf per profiel | Grens |
|---|---:|
| Precisie `TP / (TP + FP)` | ≥ 95% |
| Recall `TP / (TP + FN)` | ≥ 95% |
| Geslaagde automatische registratie op bruikbare kaarten | ≥ 95% |
| Verkeerd toegewezen wedstrijdvak BR50 | ≤ 1% |
| Volledige eerste voorlopige score op geschikte kaarten | ≥ 90% |
| Gemiddelde absolute afwijking bij volledige scores, in procentpunt van het referentiemaximum | ≤ 2 |
| Onterecht bevestigde twijfelgevallen | 0 |
| Automatisch aangevulde ontbrekende markeringen | 0 |
| Vastgelegde deterministische scoretests | 100% |

Zonder geldige noemer blijft een maat onbekend. Vermeld scoredekking steeds naast scoreafwijking. Voorstel tegenover eigen bevestiging is een maat voor correctiewerk en geldt niet als onafhankelijke nauwkeurigheid.

## Gebruik op een fysiek toestel

Meet in een ondertekende ARM64-release op Android 13 met 6 GB werkgeheugen en op een recenter toestel. Minimaal dertig verwerkingen per profiel en toestel, met resoluties, koude en warme runs gescheiden. Meet reviewtijd vanaf verschijnen tot bewaren en rapporteer bewust uitgestelde controles apart.

| Taak | Grens |
|---|---:|
| Start tot bruikbaar logboek | p95 ≤ 2,5 s |
| Camera bereikbaar | ≤ 2 tikken |
| Bekend resultaat met recente keuzes | mediaan ≤ 20 s |
| Vijf galerijfoto's importeren | mediaan ≤ 25 s |
| Voorstel inclusief uitlijning ISSF / BR50 | p95 ≤ 5 / 10 s |
| Controle ISSF / BR50 | mediaan ≤ 30 / 60 s |
| Historiek met 5.000 kaarten | p95 ≤ 1,5 s |
| 25 foto's na elkaar | Geen crash of verloren kaart |
| 200% tekst, klein scherm en toetsenbord | Alle primaire acties bereikbaar |

Vijf personen maken zonder uitleg een beurt, kiezen drie foto's, corrigeren een voorstel, bewaren een onbesliste kaart, zoeken een eerdere beurt en exporteren een CSV. Minstens vier van vijf slagen per taak zonder hulp. Onderzoek alle blokkades.

## Herstelmatrix

Gebruik 25 beurten, 100 kaarten, 120 originelen, tien concepten en vijf onbesliste beoordelingen. Neem meerdere edities, handmatig en berekend, eerdere versies, Unicode, aanhalingstekens en regeleinden op.

| Proef | Grens |
|---|---|
| Normaal en opnieuw herstellen | Alle aantallen, relaties, instellingengegevens, historische scores en SHA-256-hashes identiek |
| Verkeerd wachtwoord, beschadigd blok, ontbrekend einde of extra bytes | Geen actieve vervanging |
| Ontbrekende media of ongeldige relatie | Afwijzen vóór omschakeling |
| Geen ruimte, fout of procesonderbreking tijdens voorbereiding en commit | Vorig geldig logboek bereikbaar, geen gedeeltelijke import |
| Archief ≥ 2 GiB | Geen uitputting op het referentietoestel. Hostproef afzonderlijk vermelden |

## Vrijgave

De emulator dekt navigatie, synthetische fixtures, formulieren, SQLite, procesherstart, foutinjectie en vliegtuigstand. Een echte camera, fabrikantgedrag, galerij en oriëntatie, ARM64-snelheid, geheugen, temperatuur en onafhankelijke echte kaartvalidatie vragen fysieke toestellen. Controleer de werkelijke APK op versie, ondertekening, ABI, permissions, native koppeling, back-upinstellingen en [16 KiB-pagina's](https://developer.android.com/guide/practices/page-sizes).

Het logboek krijgt pas een algemene vrijgave nadat offline registratie, bewaren, bewerken, volledig herstel, kloppende exports, gebruikerstests en de verplichte toestelproeven zijn geslaagd. Er mag geen bekend gegevensverlies zijn. Fotovoorstellen blijven per profiel **handmatig**, **experimenteel met opt-in** of **praktijkgevalideerd**. De laatste status vereist alle onafhankelijke metingen. Scores blijven indicatief zolang officiële certificering ontbreekt.
