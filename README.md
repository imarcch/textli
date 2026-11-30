# Textli

Ein schlanker Texteditor und Notizblock für macOS. Textli speichert alles als reine `.txt`-Dateien.

<img src="icon.png" width="128" alt="Textli-Icon">

## Funktionen

### Schreiben
- **Listen:** Eine Zeile mit `- `, `* ` oder `1. ` beginnen. Enter setzt die Liste fort, Nummern zählen automatisch weiter.
  Ein leerer Punkt plus Enter rückt aus oder beendet die Liste. Backspace direkt hinter dem Zeichen entfernt es.
- **Checklisten:** `- [ ] Aufgabe`. Ein Klick auf `[ ]` hakt ab (`[x]`), erledigte Punkte werden durchgestrichen.
- **Ein-/Ausrücken:** Tab und ⇧Tab in Listenzeilen.
- **Klickbare Links:** URLs und E-Mail-Adressen werden automatisch erkannt. ⌘K fügt einen Link ein.
- **Zeilen:** ⌥↑ und ⌥↓ verschieben Zeilen, ⇧⌘D dupliziert sie.
- **Suchen & Ersetzen:** ⌘F, ⌥⌘F, ⌘G und ⇧⌘G. Gross-/Kleinschreibung stellst du im Lupen-Menü der Suchleiste ein.
- **Wörter- und Zeichenzähler** in der Statusleiste (⌘/), auch für die Auswahl.

### Dateien & Sicherheit
- **Speichern (⌘S):** fragt nach einem Namen und legt die Datei im Speicherort ab (Standard: Schreibtisch, änderbar in den Einstellungen).
- **Automatisch speichern:** Gespeicherte Dateien werden laufend gesichert.
  Notizen ohne Namen bleiben als Entwurf erhalten, auch nach einem Absturz.
- **Fenster wiederherstellen:** Beim Start öffnet sich alles wieder, was zuletzt offen war.
- **Zuletzt geöffnet** findest du im Menü „Ablage“ und per Rechtsklick aufs Dock-Icon.
- **Seitenleiste (⌃⌘S):** zeigt alle `.txt`-Dateien im Speicherort, die neusten zuerst.
- **Drucken (⌘P)** und **Als PDF exportieren**, jeweils mit der gewählten Schrift.

### Fenster & Zugriff
- **Tabs:** ⌘T öffnet eine neue Schnellnotiz als Tab, die Tableiste mit „+“ ist immer sichtbar. ⌘N öffnet ein eigenes Fenster.
- **Fokus-Modus (⇧⌘F):** Vollbild mit zentrierter, schmaler Textspalte.
- **Immer im Vordergrund (⌥⌘T)** für das aktuelle Fenster.
- **Mini-Notiz in der Menüleiste** (in den Einstellungen einschalten).

### Aussehen (⌘,)
- Hintergrund-, Text- und Akzentfarbe, Schrift, Grösse, Zeilenabstand, Rand, Deckkraft und Milchglas.
- Sechs Vorlagen sind eingebaut. Eigene Vorlagen kannst du benennen und sichern. ⌥⌘1 bis ⌥⌘9 wechseln direkt.
  Mit ⌘+ und ⌘- änderst du die Schriftgrösse.

Gespeichert wird immer reiner UTF-8-Text. Farben, Links und Checkbox-Darstellung betreffen nur die Anzeige.

## Installieren

Voraussetzungen sind macOS 12 oder neuer und die Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/imarcch/textli.git
cd textli
bash build.sh
```

`build.sh` baut `Textli.app`, erzeugt das Icon und installiert die App in `/Applications`
(bzw. `~/Applications`). Danach legt es sie ins Dock und startet sie.

## Updates

Textli prüft einmal täglich, ob es auf GitHub eine neuere Version gibt (abschaltbar).
Mit „Jetzt aktualisieren“ lädt Textli den neusten Quellcode als ZIP von GitHub, baut ihn im Terminal und startet neu.
Das klappt auch, wenn Textli nicht per Git installiert wurde. Manuell prüfst du über „Textli → Nach Updates suchen …“.

Voraussetzungen:
- Das Repo muss **öffentlich** sein, weil Textli ohne Anmeldung auf GitHub zugreift.
- Die Xcode Command Line Tools müssen installiert sein, weil jedes Update neu gebaut wird.

## Icon

Liegt eine `icon.png` (quadratisch, am besten 1024 × 1024) im Ordner, wird sie als App-Icon verwendet.
Ohne sie zeichnet `make_icon.swift` ein Standard-Icon.

## Dateien

| Datei | Inhalt |
|---|---|
| `main.swift` | App-Steuerung, Menüs, Sitzung, Zuletzt geöffnet, Dock-Menü |
| `Editor.swift` | Editor-Fenster, Seitenleiste, Statusleiste, Listen, Checklisten, Links, Autosave, Drucken |
| `Prefs.swift` | Einstellungen, Tastenkürzel ⌃⌥N, Menüleisten-Notiz, Update-Prüfung |
| `Theme.swift` | Theme-Modell, Vorlagen, eigene Vorlagen |
| `Settings.swift` | Einstellungsfenster (Darstellung, Allgemein) |
| `Info.plist` | App-Metadaten |
| `build.sh` | Bauen, Installieren, Dock |
| `make_icon.swift` | Standard-Icon (falls keine `icon.png` vorhanden ist) |
