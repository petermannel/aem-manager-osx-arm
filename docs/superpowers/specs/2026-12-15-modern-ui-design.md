# Moderne Oberfläche für AEM Manager

Stand: 2026-12-15 · abgestimmt mit Peter Mannel-Wiedemann

## Absicht

Die App soll sich auf einem aktuellen Mac wie eine heutige Mac-App anfühlen. Die Oberfläche
stammt im Kern von 2015 (Storyboard mit festen Pixelpositionen, 1×-PNG-Icons). Der Nutzer
arbeitet **hauptsächlich über die Menüleiste**; das Hauptfenster ist zweitrangig.

## Ziele

- Scharfe, zum System passende Menüleisten-Icons (Retina, helle/dunkle Menüleiste).
- Ein Hauptfenster mit Instanzliste, Statuspunkt und Toolbar statt nackter Tabelle.
- Ein Editor als gegliedertes Formular mit Prüfung direkt am Feld.

## Nicht-Ziele

- Keine Änderung an Start/Stop/Status/Speichern (`AemActions`, `AEMInstance`): diese Logik
  ist getestet und bleibt unverändert. Das Dateiformat der Instanzen bleibt gleich.
- Keine neuen Funktionen über das unten Beschriebene hinaus.

## Anti-Ziele

- Die Mindestversion macOS 12 darf nicht steigen.
- Die Menüleiste darf nicht weniger können als heute (alle bisherigen Menüpunkte bleiben).

## Ansätze

1. **SwiftUI-Fenster in AppKit eingebettet, Menüleiste in AppKit (gewählt).** Hauptfenster
   und Editor werden SwiftUI-Views in `NSHostingController`-Fenstern; der App-Lebenszyklus und
   die Statusleisten-Elemente bleiben AppKit. Läuft auf macOS 12, die getestete Logik bleibt.
2. *Komplett SwiftUI-App mit `MenuBarExtra`.* Modernster Weg, braucht aber macOS 13
   (`MenuBarExtra`, `openWindow`) — verletzt das Anti-Ziel.
3. *AppKit behalten, nur Storyboard modernisieren (Auto Layout, Toolbar).* Geringstes Risiko,
   aber Formular und Inline-Prüfung sind in AppKit deutlich aufwendiger und bleiben altbacken.

Gewählt wurde 1, weil es macOS 12 hält und die Fenster trotzdem zeitgemäß werden.

## Design

### Menüleiste (Schwerpunkt)

- Pro Instanz mit „Icon in Menüleiste“ ein Statusleisten-Element wie bisher.
- Icon: SF Symbol (Würfel) in der Menüleisten-Textfarbe, dazu ein kleiner Statuspunkt in
  Statusfarbe (grün läuft, orange startet/stoppt, grau aus/unbekannt) und die Instanznummer
  aus „Icon Set“. Vektor, daher scharf auf Retina; passt sich hell/dunkel an.
- Menüinhalt bleibt gleich (Statuszeile, Edit, Start/Stop, Öffnen-Punkte, Finder, Logs).
  *Meine Entscheidung:* „Start Instance“ ist deaktiviert, solange die Instanz läuft oder
  startet; „Stop Instance“ ist deaktiviert, solange sie nicht aktiv ist.
- Die Statuszeile zeigt den Statuspunkt als Icon vor „Name (Status)“.

### Hauptfenster

- Liste der Instanzen: Statuspunkt, Name, darunter URL in Sekundärfarbe; Status als Text rechts.
  Spalten „Type“ und „Path“ entfallen (Pfad steht im Editor).
- Toolbar: Neu, Bearbeiten, Löschen | Start, Stop | „Öffnen“ mit Menü (Author/Publish, CRX,
  CRXDE Lite, Felix Console, im Finder, Error Log, Request Log).
- Doppelklick öffnet den Editor; Kontextmenü wie bisher.
- Leerer Zustand: Hinweis „Keine Instanzen“ mit Knopf „Instanz anlegen“.
- *Meine Entscheidung:* Löschen fragt nach („Instanz ‚X‘ löschen?“), weil es nicht
  rückgängig zu machen ist.
- Das bisherige Menü „Instances“ in der Menüleiste der App bleibt erhalten.

### Editor

- Eigenes Fenster (wie bisher, kein Sheet), Formular in Abschnitten:
  - **Allgemein:** Name, Host, Port, Context-Path, Run Mode (Author/Publish), Sample Content.
  - **Quickstart & Java:** Jar-Datei (mit Auswahl-Knopf), Java (mit Auswahl-Knopf),
    Benutzer, Passwort, Heap min/max (MB).
  - **Debugging:** JVM-Debugging + Port, JProfiler + Port, JConsole + Port,
    eigene JVM-Argumente (Ports/Feld nur aktiv, wenn der Schalter an ist).
  - **Menüleiste & Start:** Icon in Menüleiste, Icon-Nummer (1–8), Prozessfenster zeigen,
    Browser nach Start öffnen.
- Prüfung am Feld: Name, Jar-Datei und Host nicht leer; Port 1–65535; Heap-Werte ganze Zahlen
  > 0, min ≤ max; aktivierte Debug-Ports 1–65535. Fehlertext rot unter dem Feld,
  „Speichern“ gesperrt, solange etwas ungültig ist. Das alte Fehlerfenster entfällt.
- Der Editor arbeitet auf einer Kopie; erst „Speichern“ schreibt in die Instanz und speichert.
  „Abbrechen“ verwirft.

### Sonstiges

- Hinweise, die bisher als Popover-Segues kamen („keine Instanz ausgewählt“, neue Version
  verfügbar), werden zu `NSAlert`s bzw. entfallen, wo die Toolbar Knöpfe ohne Auswahl ohnehin
  deaktiviert.
- Das Storyboard behält nur noch das Hauptmenü; Fenster-Szenen werden entfernt.

## Technische Entscheidungen (meine, zur Prüfung)

- **Zustand:** ein `@MainActor final class InstanceStore: ObservableObject` hält die Instanzen,
  lädt/speichert über `AEMInstance` und löst bei Statusänderungen `objectWillChange` aus
  (`@Observable` braucht macOS 14). Der 4-Sekunden-Poll und die Statusleisten-Elemente hängen
  an diesem Store.
- **Editor-Kopie:** ein Werttyp `InstanceDraft` mit allen editierbaren Feldern und der
  Prüflogik (`validationErrors`), damit die Prüfung ohne UI testbar ist.
- **Icons:** `NSImage(size:flipped:drawingHandler:)` zeichnet SF Symbol, Punkt und Ziffer beim
  Zeichnen neu, so passt es sich der Menüleisten-Darstellung an. Die alten PNG-Assets
  (`0`–`9`, `running`, `starting`, `disabled`, `unknown`) werden entfernt.
- **Fenster:** `NSWindowController` mit `NSHostingController`, im Code erzeugt.

## Dem Umsetzenden überlassen

Abstände, genaue SF-Symbol-Wahl, Toolbar-Icons, Fenstergrößen, Formulierungen der Texte (Englisch
wie bisher in der App).
