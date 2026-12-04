# Lieferschein-Maske

Lieferscheine anlegen, ohne eigenen Lexware-Zugang. Die Maske sammelt
Empfänger und Positionen, legt den Beleg **direkt final** in Lexware Office an
und öffnet den Druckdialog des Browsers.

Aufgebaut wie die übrigen Anwendungen der Suite: **eine einzelne HTML-Datei**,
keine Installation, kein Node.js. React, Tailwind und Supabase werden beim
Öffnen über ein CDN nachgeladen.

Der Unterschied zu den anderen Apps: Es gibt ein **zweites Teil**, eine kleine
Funktion bei Supabase. Sie hält den Lexware-Schlüssel. Ohne sie läuft nichts.

## Dateien

| Datei | Zweck |
| --- | --- |
| `index.html` | Die komplette Maske |
| `edge-function/lieferschein/index.ts` | Das Zwischenstück zu Lexware (läuft bei Supabase) |
| `Lieferschein-Supabase-Setup.sql` | Datenbank einrichten (einmalig) |
| `Lieferschein-Update-01.sql` | Lieferschein als Bezugsart zulassen |
| `Lieferschein-Update-02.sql` | Zugang ohne zweiten Faktor |
| `Start-Lieferschein.cmd` | Am PC öffnen |
| `build/serve.ps1` | Der kleine Webserver dahinter |

## Einrichten (einmalig)

**1. Datenbank anlegen.** Supabase-Dashboard → SQL Editor → New query →
Inhalt von `Lieferschein-Supabase-Setup.sql` einfügen → Run.

**2. Schema freischalten.** Project Settings → API → *Exposed schemas* um
`lieferscheine` ergänzen und speichern. **Ohne diesen Schritt funktioniert
nichts** — die Maske meldet dann „Invalid schema: lieferscheine".

**3. Lexware-Schlüssel erzeugen.** Unter <https://app.lexware.de/addons/public-api>
einen Schlüssel mit allen Berechtigungen anlegen. Er wird **nur einmal
angezeigt** — Fenster erst schließen, wenn er kopiert ist. Lexware-Schlüssel
laufen nach längstens 24 Monaten ab; wenn die Maske eines Tages grundlos
„nicht berechtigt" meldet, ist das der erste Verdacht.

**4. Die Funktion einrichten.** Dashboard → Edge Functions → *Deploy a new
function* → Name **`lieferschein`** → den Inhalt von
`edge-function/lieferschein/index.ts` einfügen → Deploy.

Danach unter *Edge Functions → Secrets* eintragen:

```
LEXWARE_API_KEY = <der Schlüssel aus Schritt 3>
```

Der Schlüssel steht damit **nur** dort. Nicht in der HTML-Datei, nicht im Repo.

> Falls die Maske nach dem Einrichten „401" oder „Invalid JWT" meldet: bei der
> Funktion *Verify JWT* abschalten. Die Anwendung hat keinen Login, mit dem
> sich ein gültiges Token erzeugen ließe. Was das bedeutet, steht unten unter
> „Sicherheitshinweis".

**5. Mitarbeiter.** Nichts zu tun. Die Namen kommen aus
`werkstatt.mitarbeiter`, gepflegt über die Auftragsübersicht. Wer dort steht
und `aktiv` ist, erscheint hier.

## Starten

**Im Betrieb — Handy und PC:**
<https://simon-mostvanted.github.io/Lieferschein-Ersteller/>

Am Telefon einmal öffnen und auf den Startbildschirm legen, dann liegt sie wie
eine App auf dem Gerät. Der gewählte Name wird pro Gerät gemerkt.

**Zum Entwickeln:** Doppelklick auf `Start-Lieferschein.cmd` öffnet
`http://localhost:8781/index.html` mit dem Stand aus diesem Ordner. Das
schwarze Fenster muss offen bleiben — es *ist* der Server.

**Ausliefern:** Änderungen committen und hochladen, GitHub Pages zieht
automatisch nach:

```
git push
```

## Bedienung

Beim Öffnen anmelden — Initialen und PIN wie im Mostvanted Hub. Der Name für
das Protokoll ergibt sich aus der Anmeldung; nur wenn er sich nicht eindeutig
zuordnen lässt, kommt die Namensauswahl wie früher.

1. **Vorbeleg** (optional) — Angebot, Auftragsbestätigung, Rechnung oder ein
   früherer Lieferschein. Empfänger und Positionen werden übernommen, der neue
   Beleg wird in Lexware mit dem Vorbeleg verknüpft. Die Bezugsnummer erscheint
   dabei **nicht** automatisch auf dem Beleg — wer sie draufhaben will, schreibt
   sie in den Einleitungstext.
   Ein **Lieferschein als Vorbeleg** ist die Ausnahme: Er dient nur als Vorlage
   zum Abschreiben. Lexware kann einen Lieferschein nicht aus einem Lieferschein
   fortführen, also wird nichts verknüpft. Im Protokoll steht er trotzdem.
2. **Empfänger** — entweder ein Lexware-Kontakt oder eine Einmaladresse. Die
   Suche greift ab drei Zeichen und findet **Kunden und Lieferanten**; es geht
   auch Ware an Lieferanten raus, etwa Teile zur Bearbeitung. Lieferanten sind
   in der Trefferliste gekennzeichnet. Die Einmaladresse wird nicht in die
   Lexware-Kontakte zurückgeschrieben.
   Bei einem **Lieferanten** schreibt die Funktion die Anschrift wörtlich auf
   den Beleg, statt auf den Kontakt zu verweisen — Lexware lässt auf einem
   Beleg nur Kunden als Kontakt zu („Referenced contact needs to have role
   customer"). Gedruckt sieht das gleich aus, nur die Verknüpfung in Lexware
   entfällt. Ist beim Lieferanten gar keine Anschrift hinterlegt, sagt die
   Maske das und man nimmt die Einmaladresse.
3. **Einleitungstext und Termin** — in den Einleitungstext gehören Kommission
   und Fahrzeug-ID. Der **Fertigstellungstermin** ist abschaltbar und
   standardmäßig aus: Geht Ware raus, die der Kunde behält, gibt es nichts
   fertigzustellen. Eingeschaltet wird das Datum zur Pflicht und erscheint
   als erste Zeile auf dem Beleg. Das Lieferdatum des Belegs selbst ist
   immer der Tag der Erstellung.
4. **Positionen** — drei Sorten Zeilen: *Artikel* (Suche im Lexware-Stamm,
   übernimmt Nummer und Bezeichnung), *Frei* (Bezeichnung von Hand) und
   *Überschrift* (Zwischentext ohne Menge). Reihenfolge über ↑ ↓.
5. **Prüfen und absenden** — die Vorschau ist Pflicht.

**Nach dem Absenden ist keine Änderung mehr möglich.** Lexware kennt für
Lieferscheine keinen Bearbeiten-Aufruf. Ein Entwurf wäre änderbar, ließe sich
aber nicht drucken — deshalb wird direkt final angelegt.

Unter *Zuletzt erstellt* liegen die letzten 50 Belege aus der Maske, jeder
erneut druckbar. Das PDF wird dabei frisch aus Lexware geholt.

## Drei Dinge, die anders sind als gedacht

**Die Belegliste lässt sich nicht nach Kunden durchsuchen** — Lexware filtert
nur nach Belegnummer und Kontakt-ID. Die Funktion holt deshalb alle Angebote,
Auftragsbestätigungen bzw. Rechnungen der letzten zwei Jahre (ohne Entwürfe
und Stornos), hält sie fünf Minuten vor, und gesucht wird im Browser. So
tauchen auch Belege mit Einmaladresse auf. Bei Rechnungen ist der Lexware-Typ
`invoice` gemeint; `salesinvoice` wären Buchhaltungsbelege.

**Der Artikelstamm lässt sich bei Lexware nicht nach Namen durchsuchen** — die
Schnittstelle kennt nur exakte Artikelnummer, GTIN und Typ. Die Funktion holt
deshalb einmal den ganzen aktiven Stamm (rund 1.000 Artikel, fünf Aufrufe) und
hält ihn 15 Minuten im Speicher; gesucht wird danach im Browser. Der erste
Artikel eines Tages dauert daher zwei, drei Sekunden.

**Ein Vorbeleg bringt seine Positionen nicht mit.** Die Verknüpfung setzt nur
den Bezug; die Positionen liest die Maske selbst aus dem Vorbeleg und schickt
sie mit.

## Sicherheitshinweis

**Der Lexware-Schlüssel liegt sicher.** Er steckt ausschließlich im
Supabase-Secret, die Funktion gibt ihn nie heraus, und im Quelltext der
HTML-Datei steht er nirgends. Daran ändert auch die Veröffentlichung nichts.

**Die Anwendung verlangt eine Anmeldung.** Die Seite liegt zwar öffentlich auf
GitHub Pages, damit die Kollegen sie am Handy öffnen können — ohne Anmeldung
gibt die Datenbank aber nichts heraus, und die Lexware-Funktion antwortet
nicht. Vor dem Sicherheitscheck vom 24.11.2026 war das anders: Wer die Adresse
kannte, kam an Kontakte, Belege und das Protokoll.

Wer hineinkommt, braucht ein Konto mit dem Recht **Lager: nutzen**. Das haben
die Rollen Produktion, Vertrieb/Beratung, Lager/Einkauf, Büro/Assistenz, GF und
Admin — nicht aber `Testzugang` und `Werkstattbildschirm`.

**Ohne zweiten Faktor** (Simon, 04.12.2026): Das Rechtemodell des Hubs verlangt
bei GF und Admin eigentlich eine Anmeldung mit zweitem Faktor; die Maske kennt
nur Initialen + PIN. Statt den zweiten Faktor hier nachzubauen, prüft die Maske
über `lieferscheine.darf_lieferscheine()` — dieselbe Rollenprüfung, nur ohne
die MFA-Bedingung. Begründung: An dieser Stelle liegen keine sensiblen Daten,
und wandert die Maske in den Hub, gilt dort ohnehin dessen Anmeldung. Am
Rechtemodell des Hubs ändert das nichts; `personal.hat_zugriff` bleibt
unangetastet. Details in `Lieferschein-Update-02.sql`.

Nicht möglich ist auch für Angemeldete: löschen, ändern, Rechnungen im Volltext
lesen, den Lexware-Schlüssel abgreifen. Die Funktion lässt nur eine feste Liste
von Aktionen zu und reicht keinen beliebigen Lexware-Pfad durch.

## Noch offen

Zweiter Faktor für GF und Admin (oder Umzug in den Hub) · Lieferscheine
stornieren oder nachdrucken direkt aus Lexware · weitere Belegarten · fester
Werkstattdrucker ohne Dialog
