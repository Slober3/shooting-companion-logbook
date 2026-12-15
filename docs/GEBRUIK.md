# Van eerste beurt tot herstel

## Installeren

1. Download de [ondertekende ARM64-APK](https://github.com/Slober3/shooting-companion-logbook/releases/download/v0.1.0-alpha.1/Shooting-Companion-Logboek-0.1.0-arm64.apk) van **Shooting Companion Logboek**. De proefversie heeft minimaal Android 13 nodig.
2. Open de APK op je toestel en volg de Android-installatiestappen. Zoek daarna **SC Logboek**. De app heeft een eigen pakketnaam `app.shootingcompanion.logbook` en gebruikt een nieuw lokaal logboek. Het pictogram toont twee papieren kaarten en een vinkje.
3. Bewaar je oude app en je bestaande back-ups. Verwijderen van een app kan ook alle eigen lokale gegevens verwijderen. Een update van dit logboek hoort met dezelfde sleutel ondertekend te zijn.

## Snel beginnen

**Nieuwe foto's.** Tik in Logboek op *Mijn eerste beurt* of *Nieuwe beurt*. Kies *Camera* voor een opname of *Galerij* voor meerdere kaarten. Je kunt onmiddellijk meer foto's toevoegen. Datum, locatie en andere keuzes kun je later aanpassen. Gebruik lokale afbeeldingen wanneer je offline bent. Een foto die alleen bij een externe aanbieder staat is mogelijk niet beschikbaar.

**Bestaande foto-ZIP.** Op het startscherm, in Historiek of via Instellingen kies je *Foto’s uit ZIP*. Kies het archief en controleer de voorgestelde opnamedagen. Vink dagen of foto's uit als je ze wilt overslaan. Vul zo nodig een ontbrekende datum aan. Controleer het aantal kaarten en bevestig *Toevoegen*. Herhaal voor een tweede ZIP. De app leest alleen foto's en opent geen andere inhoud. Identieke originelen die al in dit logboek staan worden overgeslagen.

* Voor een foto-ZIP gelden maximaal 500 afbeeldingen van elk hoogstens 64 MiB en maximaal 2 GiB uitgepakt. Ondersteund zijn JPEG, PNG, WebP en HEIC/HEIF voor zover de Android-decoder ze kan openen. Gebruik een onbeveiligde ZIP. De limiet voor een foto-ZIP staat los van een volledige back-up.
* De app stelt per ZIP één afgesloten beurt per kalenderdag voor. Een opnametijd heeft voorrang op een geldige datum in de bestandsnaam. Twee verschillende bezoeken op dezelfde dag zijn niet automatisch te onderscheiden. Importeer ze desgewenst als afzonderlijke selecties. Opnamen van dezelfde dag in verschillende ZIP's blijven afzonderlijke beurten.
* Alle oude foto's beginnen als *Gemengd / onbekend*. Het drukwerk kan een kaarttype suggereren. Je bepaalt zelf of dat klopt. De app leidt geen kaliber af.
* Controleer de datums via Historiek. Op de kaartlijst kan *Zelfde kaart?* verschijnen als foto's kort na elkaar zijn genomen. Vergelijk beide afbeeldingen en koppel alleen wanneer ze dezelfde fysieke kaart voorstellen. De losse foto blijft als bijlage bij de gekozen kaart bewaard. Een identieke score wordt nooit automatisch aangemaakt.
* Je kunt het voorstel overslaan en *Alleen foto bewaren* kiezen. De kaart verdwijnt uit de open controles en blijft in Historiek. Open de kaart opnieuw om ze later te beoordelen.

### Veel foto's tegelijk

<img src="screenshots/selectie.png" width="235" alt="Aantal controleren voordat de twee losse foto's uit de wachtrij gaan"> <img src="screenshots/ongedaan.png" width="235" alt="Eén open kaart en de actie Ongedaan maken">

1. Open *Historiek → Open kaarten*. Veeg zo nodig naar links over de filters. Kies eventueel een periode of zoek via *Meer → Vermoedelijk kaarttype*.
2. Kies *Selectie controleren* om de kaarten op volgorde te bekijken. De voortgang bovenaan gaat over de hele selectie. Het kaartnummer hoort bij de afzonderlijke beurt.
3. Wil je alleen de foto's bewaren, gebruik dan *Alleen als foto bewaren*. Controleer het aantal in het venster vóór bevestiging. Deze opdracht beperkt zich tot de getoonde selectie en slaat onder andere kaarten met een controlepoging, notitie, twijfel, verwerking of bevestigd resultaat over. Er wordt geen score aangemaakt.
4. Tik meteen op *Ongedaan maken* om terug te keren. Later kan het ook via *Historiek → Meer → Controlestatus → Alleen foto*. Pas zo nodig de zoekfilters aan en kies *Terug in wachtrij*. Heropenen start geen analyse.

### Zelf een resultaat invullen

**Bekend resultaat.** Kies *Handmatig invoeren* of *Handmatig resultaat*. Vul score en maximum in. Aantal en X zijn optioneel. BR50 gebruikt automatisch 250 als maximum. Bevestig. De volgende kaart kan hetzelfde maximum overnemen. Je kunt ook achteraf een foto toevoegen.

**Foto bij een handmatige score.** Schakel *Foto alleen als bijlage* in als je de kaart enkel wilt archiveren. Laat de keuze uit als je de foto later nog wilt beoordelen. De optie is beschikbaar voor een nieuwe foto zonder uitlijning of markeringen. Bij een onbesliste beoordeling blijft die twijfel apart zichtbaar, ook nadat je een bekend totaal hebt bevestigd.

## Nakijken

*Verder controleren* opent de volgende kaart. Onderaan staat het vervolg. *Later bekijken* slaat de beoordeling op en gaat verder. Met de terugpijl ga je terug zonder je bewaarde wijzigingen kwijt te raken.

1. Controleer of de hele papieren kaart zichtbaar is. Draai de werkkopie zo nodig. De app verandert het origineel niet. Een gekleurd vlak of een reflectie is een aanwijzing om de foto te bekijken.
2. Neem een voorgesteld kaarttype alleen over als het past. Open *Kaart en scoreprofiel* om de rest in te vullen. Onbekend, gemengd en eigen kaarten zijn bruikbaar met een handmatige score. Vul alleen gegevens in die je kent.
3. Voor een bewust gekozen, ondersteund meetprofiel kun je in Instellingen de **experimentele** fotovoorstellen inschakelen. Voor bestaande foto's kun je in de kaart *Foto analyseren* kiezen. Een ongeldige uitlijning geeft geen automatische score. Bij een handmatige uitlijning geef je vier papierhoeken aan en controleer je de geprojecteerde ringen. Bij twijfel kun je steeds de foto bewaren.
4. Tik op een markering of de bijbehorende regel om het detail te bekijken. Bevestig, verplaats, sluit uit of laat onbeslist. Vul een meervoudig aantal alleen in als je het weet. Een verwacht aantal wijzigt niets aan de markeringen. Registreer een bekende misser expliciet.
5. Bij BR50 verwijzen de nummers op de foto en in de lijst naar de 25 wedstrijdvakken. Tik op het overeenkomstige vak in het rooster om in te zoomen. Meerdere markeringen in hetzelfde vak delen het vaknummer. Een leeg vak is nog open. Proefroosjes tellen niet mee. De laagste bevestigde waarde per vak telt en er zijn geen strafpunten.
6. *Bevestigen & volgende* bewaart één nieuwe resultaatversie. Via *Pogingen en resultaten* blijven de eerdere versies zichtbaar. Je kunt een apart bekend totaal bevestigen terwijl de foto onbeslist blijft. Alle berekende scores zijn indicatief.

<img src="screenshots/br50.png" width="226" alt="Voorlopige score en fotomarkeringen"> <img src="screenshots/vakken.png" width="226" alt="De 25 vakken in het rooster"> <img src="screenshots/vakdetail.png" width="226" alt="Uitvergroting van vak 1 met correctiemenu">

## Terugvinden en vergelijken

<img src="screenshots/voortgang.png" width="226" alt="Een bevestigde kaart en twee open kaarten"> <img src="screenshots/groepen.png" width="226" alt="Vier bevestigde kaarten in verschillende groepen"> <img src="screenshots/analyse.png" width="226" alt="Drie vergelijkbare kaarten en hun gewogen score">

In Historiek zoek je op locatie, notitie, kaartnaam, datum in `jjjj-mm-dd` of fotomelding. *Meer* geeft extra filters. Gebruik *Vermoedelijk kaarttype* voor het drukwerk van nog niet ingedeelde foto's. Het gewone kaarttype volgt de eigen registratie.

Analyse groepeert vergelijkbare kaarten met dezelfde afstand, discipline, profielversie en score-eenheid. Het percentage is de som van alle punten gedeeld door de som van alle maxima. Open een grafiekpunt of *Bekijk kaarten*. Een gemengd of onvolledig profiel blijft in Historiek. *Voorstel en controle* vergelijkt alleen een volledig voorstel met de bijbehorende fotobevestiging. Onder *Fotoproblemen* telt de eerste poging per kaart. Een opname kan meerdere meldingen geven.

Als je een punt toevoegt of uitsluit kan het maximum veranderen. De app toont dan beide totalen en telt je bewerkingen mee. Alleen kaarten met hetzelfde maximum vóór en na controle tellen mee voor de gemiddelde scoreafwijking. Een later gewijzigde score verandert het oorspronkelijke verschil niet.

## Export en volledige back-up

Een **CSV** uit Historiek bevat de bevestigde resultaten van je huidige selectie. De CSV bevat ook locatie en notities en is leesbaar zonder wachtwoord. Bewaar of deel hem bewust. Foto's en concepten zitten alleen in de volledige kopie.

1. Wacht tot de fotocontroles klaar zijn. Kies *Instellingen → Volledige back-up maken*. Gebruik een uniek wachtwoord van minstens tien tekens en bewaar het afzonderlijk. De app kan het niet terughalen.
2. Kies een lokale map buiten de appopslag en laat de app open. Bewaar daarnaast een tweede kopie op een veilige plaats. Verwijder je vorige kopie pas nadat de nieuwe is gecontroleerd.
3. Voor controle kies je *Back-up herstellen*, selecteer je de `.sclog` en voer je het wachtwoord in. Lees het overzicht met aantallen. Tot hier kun je annuleren zonder vervanging.
4. **Herstel vervangt het huidige logboek.** Maak eerst een eigen kopie als er nieuwe gegevens in staan. Bevestig *Logboek vervangen* alleen wanneer je de inhoud van de gecontroleerde back-up wilt terugzetten. Zorg voor ruimte voor het archief, de uitgepakte foto's en tijdelijke database.
5. Controleer na herstel enkele bekende foto's, eerdere resultaten en open concepten.

Een foto-ZIP voegt toe. Een volledige back-up vervangt. De oudere formaten `.scbackup` en `.scnextbackup` zijn in deze versie nog niet beschikbaar. Een CSV is alleen een uitvoerbestand.
