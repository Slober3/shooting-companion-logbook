# Scorelog

Een klein Nederlandstalig Android-logboek voor het handmatig overschrijven van cijfers na afloop van een sessie. Alles blijft in de privéopslag van de app. Er zijn geen netwerkrechten, accounts of externe diensten.

- **BR50** heeft 25 afzonderlijke wedstrijdvakken en een eigen eindscore.
- **ISSF** gebruikt een overgenomen eindscore.
- **Historiek** opent een eerder opgeslagen sessie. Je kunt een waarde aanpassen, later aanvullen of de sessie na bevestiging verwijderen.
- **Evolutie** toont opgeslagen totaalcijfers per invoertype, herkomst en maximum. De datums kunnen worden gefilterd.

## Betekenis van de cijfers

Elk vak bevat één decimaal getal of blijft open. Een nieuwe waarde vervangt de vorige. Een ingevoerde nul telt mee. Een deel van de ingevulde vakken geeft een deelsom. Als alle vakken ingevuld zijn, geldt hun som als totaal. Een eigen eindscore heeft voorrang, ook bij nul. De knop **Als eindscore** kopieert de op dat moment zichtbare som eenmalig.

Zonder bekend maximum blijft een totaal apart. De grafiek combineert uitsluitend vergelijkbare reeksen. Open en onvolledige sessies staan apart van berekende gemiddelden.

## Lokaal bouwen en controleren

Gebruik Linux, Bash, zip, Python 3 en een JDK met ondersteuning voor Java 17. Getest met OpenJDK 21. Installeer vooraf Android SDK Platform 36 en Build Tools 36.0.0 en stel `ANDROID_HOME` in op die SDK. Na installatie van deze vereisten werkt de bouw offline.

```bash
bash tests/run.sh
bash build.sh
```

De lokale test-APK staat in `build/Scorelog-1.0.0.apk`. Het pakket is `org.scorelog.manual` voor Android 9 en hoger. Het bouwscript maakt bij de eerste uitvoering een lokale testsleutel aan. Houd de volledige map `build/` privé. Deze testondertekening is uitsluitend bedoeld voor lokale ontwikkeling.

## Voorbeeld op een lege emulator

Open Scorelog en kies BR50. Vul vak 1 met 0, laat vak 2 leeg en vul vak 3 met 9. Tik vak 3 opnieuw aan en vervang de waarde door 8. Sla op. Er zijn twee vakken ingevuld en de deelsom is 8. Ga terug naar het hoofdscherm en controleer via Historiek dat de waarden bewaard zijn.

## Bronindeling

De Java-bestanden staan in `app/src/org/scorelog/manual/`.

| Onderdeel | Bestanden |
|---|---|
| Schermen en navigatie | `MainActivity` en `Ui` |
| Invoer en totalen | `Logbook`, `Ledger`, `ScoreSheet` |
| Geordende vakwaarden | `BoxReport` en `BoxTable` |
| Opslag in SQLite | `Archive` |
| Beschrijvende tijdlijn | `Journal`, `Analysis` en `ScoreChart` |

De tests in `tests/` gebruiken fictieve getallen. Het logboek kent geen online reservekopie. Verwijderde sessies of gewiste appgegevens kunnen niet door de app worden teruggezet.
