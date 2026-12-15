# Voortgang

De korte hashes hieronder verwijzen naar de afzonderlijke lokale ontwikkelgeschiedenis. De openbare repository start met één gecontroleerde momentopname. De status van de proefversie staat in [het validatieverslag](docs/VALIDATIE.md).

## M0 · 15 december 2026

Nieuwe lokale Git-repository en app-ID app.shootingcompanion.logbook. De referentiecode is afkomstig van b7231b5. Baseline met Flutter 3.44.8 uit een geïsoleerd archief. Domein 10, scoring 42, kaartprofielen 6, fotogeometrie 24, vision-api 6, FFI 2 en analyse 30 geslaagd. De achteraf uitgesloten trainingsmodule had in het Windows-archief een verschil tussen CRLF en LF. Na LF-normalisatie van drie JSON-testfixtures in de tijdelijke kopie 40/40 geslaagd.

De coretests, C-ABI en detectorregressies draaiden met OpenCV 4.13.0 en 4.14.0 op een offline API 34 x86_64-emulator. 4.14 vereiste vervanging van de verouderde matrix-initialisatie door Matx33d. De nieuwe build gebruikt Flutter 3.50.3, Dart 3.14.3 en OpenCV 4.14.0.

Volgend controlepunt is het heropenen van vijf opgeslagen kaarten. Fysieke toestellen, echte gelabelde foto's en deelnemers zijn nog niet beschikbaar. Geen productbeslissing nodig.

## M1 en M2 · b11477b

M0 in 3b3de64. Alle 39 referentie-app- en opslagtests zijn geslaagd in de tijdelijke kopie. De nieuwe interface en Drift-opslag hebben 10 geslaagde tests. Op de API 34 x86_64-emulator met vliegtuigmodus aan zijn vijf synthetische PNG-bestanden in één Android Photo Picker-selectie geïmporteerd. De eerste versie wees alle bestanden af. Na een correctie naar canonieke appmappen slaagde de herhaling. Voor en na am force-stop en koude start waren visits, photos, cards en preferences exact gelijk. De vijf unieke kaart-ID’s, alle vijf bron- en mediahashes en SQLite integrity_check zijn gecontroleerd. De schermafbeeldingen staan in docs/screenshots. De controle gebruikt uitsluitend fictieve gegevens.

Volgende stap is het inbouwen en toetsen van de kaartreview en de optionele fotovoorstellen. Geen fysieke validatie of releaseclaim. Deze ontwikkelversie heeft nog geen volledige rapportage of herstel.

## M3 en M4 · 6cf50a5

De nieuwe review en de afzonderlijke analysepogingen werken op de API 34-emulator. 14 Flutter-tests en de drie native testprogramma’s geslaagd. Twee scans van dezelfde synthetische foto zijn apart bewaard. De eerste verwerking zag ook de hoektekst, de aangepaste versie negeert de vijf letterdelen en gaf geen overbelichtingswaarschuwing meer. Twee twijfelmarkeringen bij één beschadiging blijven open. Nog te meten per profiel met onafhankelijke kaarten. Geen prille suggesties als bevestigd resultaat opslaan.

## M5 · rapportage

Zes tests geslaagd voor vergelijkbaarheid, correcties, eerste poging, datum, veilige CSV en een selectie met 5.000 kaarten. Eerste hostrun 45 ms voor de gegevensselectie en 103 ms inclusief analyse. Geen toestel- of schermmeting. Volgende stap is back-up en herstel, daarna scherm- en toestelproeven.

## M5 en M6 · fe30a91 en opvolgende wijzigingen

M5 staat in fe30a91. De eerste Android-integratieproef zonder ingevulde hoeken vond 35 voorstellen op BR50 maar aanvankelijk slechts 29 binnen de 2 mm. Na ordening op vorm en grootte slagen alle zes rasterproeven met OpenCV 4.14, inclusief drie blanco kaarten, het testrondje via een afwijkend profiel en Android-back-up/herstart. Grootste fout op de gemarkeerde rasterproeven 0,195 mm voor beide ISSF-kaarten en 0,533 mm op BR50. 25 wedstrijdvakken en tien proefroosjes afzonderlijk verwerkt.

Alle zes archieftests met 25 beurten, 100 kaarten en 120 originelen zijn geslaagd, inclusief herhaling en transactieonderbreking. Afzonderlijke hostproef met 32 testbestanden met vulling, 2.147.612.485 archiefbytes, 32/32 hashes na herstel, 712 seconden en maximaal 211 MiB procesgeheugen. Apparaatmeting staat nog open. Twaalf extra tests voor kleine schermen, tekstschaal en registratie geslaagd na aanpassing van de kop.

Volgende stap is kaartindeling en kwaliteitsindicatie onafhankelijk van het scoreprofiel. Geen persoons- of materiaalherkenning. Nog geen formele praktijktest, er zijn geen dubbele annotaties.

## M6 en M7 · 89386e5 en lokale foto-import

M6 staat in 89386e5. De invoer van lokale fotoarchieven bewaart iedere afbeelding onder haar eigen SHA-256 en maakt per geselecteerde dag een voorlopige groep. Na geforceerd afsluiten hervatte de wachtrij. Bij een onbekend of gemengd profiel zijn alleen het drukwerk en de opnamekwaliteit bekeken. Ontwikkelbeelden vormen geen onafhankelijke toetsset.

46 app-tests, de Android-integratieproef en de native programma’s geslaagd. De grote archieftest is apart uitgevoerd. Volgende stap is de kaartlijst verbeteren voor de fotowachtrij, de beeldoriëntatie aanpasbaar maken en releasebestanden controleren.

## M7 · 16 december 2026 · 8faa154, 19b6711 en 593a80c

De openbare proefversie heeft tag `v0.1.0-alpha.1`. De fotowachtrij, niet-destructief draaien, filters voor vermoedelijk kaarttype, foto’s zonder score, gezamenlijke archiefactie met herstel en de navigatie tussen controles zijn klaar. Het rooster, detail, lijst en foto gebruiken dezelfde BR50-vaknummers. Alle bestaande APK’s en bronprojecten hebben hun eigen opslag behouden.

* `./tools/test.ps1 -Emulator emulator-5578` op de lege Android 14-testemulator gaf 90 pakkettests, 58 app-tests, de native kern, C-ABI, negen OpenCV-regressies en de Android-integratieproef met zes synthetische beelden. Daarna is uitsluitend de nummering in de interface aangepast. De herhaling van `./tools/test.ps1` gaf 90 pakkettests en 59 app-tests, zonder analysemeldingen. De 2 GiB-proef is apart uitgevoerd.
* `./tools/check-apk.ps1` en de Android-proef op de gedeelde ARM64-APK bevestigden de handtekening, minimale API 33, afwezigheid van internetrecht, heropenen van het concept, gelijke vaknummers en behoud van het resultaat na een herstart. Een meetcommando liep tegen de tijdslimiet aan. Zie [testverslag](docs/VALIDATIE.md) voor de precieze resultaten en de beperking van de vertaalde emulator.
* `graphify update .` verwerkte de laatste code. De parser meldt een macro in de C-header en een JSON-fixture zonder knopen. Raadpleeg de C-header en tests zelf bij wijzigingen van de interface. De native compilatie en ABI-proef slaagden.

De volgende stap is een fysieke proef in vliegtuigstand op twee telefoons volgens [ACCEPTANCE.md](ACCEPTANCE.md). De gebruikerstest, onafhankelijke fotometingen en de werkelijke p95 ontbreken. De scorevoorstellen blijven standaard uit. Er is geen nieuwe productbeslissing nodig voor deze proef.
