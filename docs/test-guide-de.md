# Guild Slots – Kurzanleitung & Test-Checkliste (für Gildenleitung)

> **Wichtig vorab:** Das Addon bewegt **niemals** Gold oder Items – es rechnet nur Spielgeld-Tokens. Im Test bitte nur mit Spielgeld / kleinen Testbeträgen arbeiten.  
> Diese Version (`0.11.0-dev`) ist eine **Test-Version**: Deshalb gibt es im Offiziersfenster noch den Schalter **„Nur Test“**, damit du alles auch erstmal allein mit einem Charakter testen kannst.

---

## 1. Installation & Start (2 Minuten)

1. Den Ordner `GuildSlots` in `Interface/AddOns/` entpacken (darin liegt direkt `GuildSlots.toc`).
2. Im Spiel einloggen und einmal `/console scriptErrors 1` eintippen (damit eventuelle Lua-Fehler sofort als Popup erscheinen).
3. Auf den **Minimap-Button** klicken oder `/gs` tippen.
   - **Wichtig für alle Tester:** Jedes Gildenmitglied muss nach der Installation (und nach jeder Änderung der Gildeninfo) **einmal `/gs` tippen oder den Minimap-Button klicken**, damit das Addon die Gildeninfo lesen darf (WoW erlaubt das erst bei einem Klick/Befehl).

---

## 2. Einrichtung durch die Gildenleitung

1. **Offiziersfenster öffnen:** Rechtsklick auf den Minimap-Button oder `/gs officer`.
2. In den Reiter **Einstellungen** wechseln:
   - Gewünschte Werte eintragen (zum Start z. B. `Offen`, `R=1`, `E=10,50,100`, `G=3`, `T=T3`, `X=100`).
   - Unten auf die erzeugte Zeile klicken → `Strg+C` → in der WoW-**Gildeninfo** einfügen und speichern.
3. Einmal im Addon klicken oder `/gs status` tippen → dort sollte jetzt stehen, dass die Einstellungen geladen sind und deine Rolle **Offizier** ist.

---

## 3. So läuft das Spielen ab

1. **Tokens vergeben (Offizier):**
   - `/gs officer` → Reiter **Tokens** → Spieler aus der Online-Liste anklicken (oder eintippen), Menge eingeben, **Vergeben**.
   - *Optional über die Gildenbank:* Wenn ein Offizier die Gildenbank öffnet, liest das Addon das Geld-Log aus und zeigt offene Einzahlungen direkt im Reiter **Tokens** mit Button **Vergeben** oder **Erledigt** an. (Andere eingeloggte Offiziere bekommen das automatisch synchronisiert.)
2. **Spielen (Spieler):**
   - `/gs` öffnen, oben auf **Gilde** wechseln, Einsatz wählen und **DREHEN**.
   - Nach einem Gewinn: **NEHMEN** oder **RISIKO ×2** (Rot/Schwarz).
3. **Auszahlen (Spieler → Offizier):**
   - Spieler klickt im Slot-Fenster auf **Auszahlen**, wählt Betrag + einen eingeloggten Offizier und klickt **Anfragen**. (Währenddessen ist Drehen gesperrt.)
   - Offizier öffnet `/gs officer` → Reiter **Auszahlungen**, sieht das Prüfergebnis (Ampel + Befunde + Glücksindex).
   - Wenn alles passt: im Spiel ggf. von Hand abwickeln und dann auf **Bezahlt – bestätigen** (2× klicken) oder **Ablehnen**.

---

## 4. Was du testen solltest (Checkliste)

### A. Schnelltest allein (1 Charakter, 5 Minuten)
- [ ] **Minimap-Button:** Linksklick öffnet Slots, Rechtsklick öffnet Offiziersfenster, Ziehen verschiebt ihn um die Minimap, Position bleibt nach `/reload`.
- [ ] **Solo-Modus:** Ein paar Runden drehen, `/gs demo` testen (nächster Solo-Dreh löst Freispiele aus), **Auto** & **Turbo** ausprobieren.
- [ ] **Einstellungen setzen:** Zeile in die Gildeninfo einfügen, `/gs status` prüfen.
- [ ] **Selbsttest im Gildenmodus:** Im Offiziersfenster (Reiter *Tokens*) **„Nur Test“** aktivieren → dir selbst z. B. `500` Tokens vergeben → im Gildenmodus drehen & Risiko testen → Auszahlung an dich selbst anfragen und im Reiter *Auszahlungen* prüfen + bestätigen.
- [ ] **Gildenbank (optional):** 1 Silber/Gold in die Gildenbank legen, Tresor öffnen → erscheint im Offiziersfenster unter *Einzahlungen Gildenbank*, **Vergeben** oder **Erledigt** testen.

### B. Test zu zweit (du als Offizier + 1 Gildenmitglied)
- [ ] **Einstieg ohne Klick:** Dein Mitspieler loggt frisch ein (ohne `/gs` zu klicken) → bekommt nach wenigen Sekunden den Chat-Hinweis zum Laden der Gildeninfo.
- [ ] **Veraltete Einstellungen:** Du änderst einen Wert in der Gildeninfo (z. B. `X`) und vergibst Tokens, bevor der Mitspieler neu geklickt hat → bei dir sollte es **sofort** als `fehlgeschlagen (alte Einstellungen)` erscheinen (kein 30-Sekunden-Hänger), und beim Mitspieler kommt der Chat-Hinweis zum Aktualisieren.
- [ ] **Modus „Mit Würflern“ (`L=1;W=1`):**
  1. In den Einstellungen auf **Mit Würflern** (`W=1`) umstellen und in die Gildeninfo kopieren. Beide klicken einmal `/gs`.
  2. Du gibst dem Mitspieler `500` Tokens. Er dreht 10 Runden → Walzen laufen kurz (~0,3–1,5 s), bis dein Client mitgewürfelt hat.
  3. Du loggst kurz aus → beim Mitspieler erscheint nach kurzem Moment *„Zu wenige Spieler online“* (bzw. ein Dreh im Übergang wird *ungültig*, Einsatz bleibt erhalten). Du loggst wieder ein → nach wenigen Sekunden geht es weiter.
  4. Auszahlung testen: Wenn du durchgehend online warst, steht bei dir **„Live mitgerechnet, nichts übertragen“** und die Ampel ist **GRÜN**.
- [ ] **Auszahlung nach Offline-Phase:** Du wechselst kurz auf `Offen` (`L=0`), gibst 200 Tokens, loggst aus, Mitspieler dreht 10×, du loggst wieder ein, er zahlt aus → bei dir steht **„Live mitgerechnet, nur Fehlendes übertragen“**, Ampel **GRÜN**.
- [ ] **Zwei Offiziere + Gildenbank (falls 2. Offizier da):** Offizier A klickt bei einer Bank-Einzahlung auf *Erledigt* oder *Vergeben* → verschwindet automatisch auch bei Offizier B.
- [ ] **Absturz-Schutz (optional):** Mitspieler gewinnt/kauft Tokens, schließt WoW per `Alt+F4` (ohne `/reload`), loggt wieder ein → wenn du online bist, sollte sein Client innerhalb weniger Sekunden merken, dass sein lokaler Stand hinter dem Gilden-Anker liegt, und das Drehen mit einer Warnung sperren.
- [ ] **Härtetest (optional):** Mal während eines **Kampfes / Bosses** oder mit **mehreren Spielern gleichzeitig** drehen und schauen, ob etwas hängt oder Lua-Fehler wirft.

**Bitte als Feedback schicken:** Falls Lua-Fehler auftreten (Text/Screenshot), wenn ein Status hängenbleibt, und gerne kurz die Ausgabe von `/gs status` oder Screenshots vom Auszahlungs-Bericht.

---

## 5. Kurz erklärt: Was bedeutet was?

### Einstellungen (in der Gildeninfo)
| Kürzel | Name | Einfach erklärt |
|---|---|---|
| **L** | Modus | **Offen (`L=0`)**: Jeder kann immer allein drehen (auch ohne andere online). **Mit Würflern (`L=1`)**: Andere eingeloggte Addon-Nutzer würfeln unsichtbar im Hintergrund mit → niemand kann Ergebnisse vorhersehen oder manipulieren. |
| **W** | Würfler | Nur bei *Mit Würflern*: Wie viele andere Addon-Nutzer mindestens online sein müssen, damit gedreht werden darf (z. B. `W=1` für kleine Gruppen, `W=2` oder `3` für größere Gilden). |
| **R** | Rang (`0=GM`) | Bis zu welchem Gildenrang jemand als Offizier zählt. **WoW zählt ab 0:** `0` = nur Gildenmeister, `1` = GM + 1. Offiziersrang, `2` = GM + Rang 1 & 2 usw. |
| **E** | Einsätze | Erlaubte Einsätze pro Dreh, z. B. `10,50,100`. Muss durch 10 teilbar sein (10 Gewinnlinien). Große Sprünge (>10×) machen Vorausschauen im Modus *Offen* lukrativer. |
| **G** | Risikostufen | Wie oft man nach einem Gewinn **Risiko ×2** drücken darf (`0` = Risiko aus, `3` = bis zu 3× verdoppeln). |
| **C** | Gewinngrenze | Maximaler Gewinn pro Dreh in Tokens (`0` = kein Limit). Schützt die Gildenkasse vor extremen Ausreißern. |
| **T** | Tabelle | Auszahlungsquote (RTP): **`T3`** = **92 %** (Standard, 8 % Hausvorteil), **`T2`** = **95 %** (5 % Hausvorteil). |
| **X** | Tokens/Gold | Umrechnungskurs für die Anzeige und Gildenbank-Einzahlungen (z. B. `100` = 1 Gold entspricht 100 Tokens). |

### Begriffe bei der Auszahlungs-Prüfung & im Spiel
- **Ampel (GRÜN / GELB / ROT):**
  - **GRÜN:** Konto wurde komplett nachgerechnet, alle Käufe, Drehungen und Anker passen.
  - **GELB:** Hinweis (z. B. ein Kauf, den du selbst nicht live mitgehört hast, oder eine unbestätigte Meldung eines anderen Mitglieds). Kein Beweis für Betrug – kurz anschauen.
  - **ROT:** Etwas passt mathematisch nicht zusammen (z. B. alter Spielstand eingespielt, Anker fehlt, ungültiger Eintrag). *Das Addon blockiert nie – der Offizier entscheidet immer selbst.*
- **Anker:** Nach jedem Kauf und jeder Auszahlung merken sich Offiziere und Zuschauer einen kryptographischen Prüfpunkt (Fingerabdruck). So fällt sofort auf, wenn jemand später eine alte Speicherdatei zurückkopiert, um eine Auszahlung zu verstecken.
- **Glücksindex (Gesamt / Timing / Risiko):** Zeigt statistisch, ob jemand ungewöhnlich viel Glück hatte (Z-Wert: unter `2` = normal/grün, `2–3` = auffällig/gelb, ab `3` = sehr auffällig/rot). Besonders **Timing** erkennt, wenn jemand im Modus *Offen* nur bei hohen Gewinnen plötzlich den höchsten Einsatz gesetzt hat.
- **Vorschau (nur Modus *Offen*):** Zeigt dem Offizier, was die nächsten 20 Runden bringen würden – hilft einzuschätzen, ob jemand mit einem manipulierten Client gezielt „kurz vor einer Pechsträhne“ auscasht.
- **Live mitgerechnet:** Dein Client hat die Drehungen des Spielers im Hintergrund schon live geprüft. Bei der Auszahlung müssen deshalb keine (oder nur fehlende) Daten übertragen werden.
- **Dreh ungültig (void):** Nur im Modus *Mit Würflern*, wenn zu wenige Würfler rechtzeitig geantwortet haben (z. B. Lag oder jemand ist gerade ausgeloggt). Der Einsatz wird **nicht** abgezogen.
- **Stand veraltet / gesperrt (`DESYNCED`):** Tritt auf, wenn WoW z. B. abgestürzt ist, bevor `SavedVariables` gespeichert wurden (Speicherung passiert erst bei `/reload` oder Logout). Das Addon sperrt das Drehen absichtlich, damit der Spieler seinen Verlauf nicht aus Versehen kaputt macht. **Tipp:** Nach Käufen oder großen Gewinnen einfach kurz `/reload` tippen.
- **Gelbe Versionsnummer in der Online-Liste:** Zeigt dir als Offizier sofort, wer noch eine andere Addon-Version installiert hat.

### Nützliche Befehle
| Befehl | Funktion |
|---|---|
| `/gs` | Slot-Fenster öffnen / schließen |
| `/gs officer` | Offiziersfenster öffnen |
| `/gs status` | Diagnose im Chat (Version, Rang, Einstellungen, Online/Würfler, Konto- & Anker-Status) |
| `/gs payout` | Direkt das Auszahlen-Fenster öffnen |
| `/gs demo` | Nächster Solo-Dreh startet direkt Freispiele |
| `/gs minimap` | Minimap-Button ein-/ausblenden |
| `/gs reset` | Fensterposition zurücksetzen |
