# Scorelog Klassiek

Zelfstandig Android-logboek met de route **Alleen score** van versie 0.4.4 als visuele referentie. De app werkt offline en vraagt geen machtigingen. Android 9 of nieuwer, pakket `org.scorelog.klassiek`, versie 1.0.0 (1).

## Gebruik

Kies in **Nieuwe sessie** voor ISSF of BR50. Neem de cijfers over en tik op **Opslaan**. Het resultaat blijft lokaal in de app. **Nieuwe sessie** en **Naar hoofdscherm** brengen je terug bij de twee keuzes. Ga voor een correctie naar **Historiek**, open de sessie en kies **Score en details**.

- ISSF gebruikt je eigen eindscore. Het maximum mag leeg blijven.
- BR50 heeft 25 genummerde velden. Tik opnieuw op een ingevuld veld om het cijfer te vervangen. Een streepje betekent open. Nul is een waarde. Met het toetsenbord kun je naar een volgend vak gaan of een veld overslaan.
- Bij 1 tot 24 ingevulde velden zie je een deelscore. Met alle 25 ingevuld wordt de som het totaal. Een expliciete eindscore krijgt voorrang. Wis deze om weer de onderliggende vakwaarden te gebruiken.
- Zonder cijfers blijft de sessie ongescoord. De app bewaart pas bij **Opslaan**. Verwijdering van deze zelfstandige app wist haar lokale opslag.

De illustraties zijn decoratief. De app omvat alleen handmatige invoer, lokale opslag en Historiek. Er is geen import of gegevensoverdracht tussen apps.

## Schone build op Linux

Gebruik Bash, JDK 21, Python 3, zip en GNU coreutils. Installeer vooraf Android SDK Platform 36 en Build Tools 36.0.0 via de SDK Manager. Laat `ANDROID_HOME` naar de SDK wijzen. Alle volgende stappen werken daarna zonder netwerk, vanuit de uitgepakte bronmap.

```bash
bash tests/run.sh
bash build.sh
bash verify.sh
```

De test gebruikt fictieve cijfers voor BR50 en ISSF. De controle verifieert pakket, versie, Android-niveau, machtigingen, klassen, uitlijning en ondertekening. De uitvoer staat in `build/Scorelog-Klassiek-1.0.0.apk` en `build/Scorelog-Klassiek-1.0.0.apk.sha256`. Controleer een gedownloade kopie met `sha256sum -c Scorelog-Klassiek-1.0.0.apk.sha256` in de map met beide bestanden.

## Ondertekening en CI

Een schone bouwmap krijgt een tijdelijke lokale testsleutel. Alleen nieuwe builds met dezelfde lokale sleutel kunnen dezelfde installatie bijwerken. Deel de map `build/` nooit. Deze bron bevat geen releasesleutel. Elke schone CI-run krijgt een eigen testsleutel. Reken daarom niet op een update over een eerder geïnstalleerde testversie. Verwijder bij een handtekeningconflict geen installatie met gegevens die je wilt behouden.

De workflow in `.github/workflows/scorelog-klassiek.yml` draait alleen bij een push naar `rollback/0.4.4-classic` in de aangewezen repository. De download in Actions bevat alleen de test-APK en de SHA-256. Het archief verloopt na 14 dagen of eerder als het beleid van de repository dit vereist.

Voor een GitHub-build: open [Actions](https://github.com/Slober3/shooting-companion-logbook/actions), kies **Scorelog Klassiek APK** en open de geslaagde run voor deze branch. Download het gelijknamige artefact onder **Artifacts**; voor downloaden moet je bij GitHub ingelogd zijn. Het ZIP-bestand bevat de APK en de controlesom.
