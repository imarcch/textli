# Textli

Ein kleiner, schlichter Texteditor für macOS – für reine `.txt`-Dateien.

<img src="icon.png" width="128" alt="Textli-Icon">

## Funktionen

- **Dock-Icon:** Ein Klick öffnet die App. Ist kein Fenster offen, öffnet sich automatisch ein neues.
- **Speichern (⌘S):** fragt nach einem Namen und legt `Name.txt` auf dem Schreibtisch ab. Ist die Datei schon gespeichert, wird sie überschrieben.
- **Speichern unter (⇧⌘S), Öffnen (⌘O), Neu (⌘N).** Dateien lassen sich auch aufs Dock-Icon ziehen.
- **Listen:** Eine Zeile mit `- ` beginnen. Enter setzt die Liste fort, 2× Enter oder Backspace beendet sie.
- **Klickbare Links:** URLs und E-Mail-Adressen werden automatisch erkannt. ⌘K fügt einen Link ein.
- **Themes (⌘,):** Hintergrund-, Text- und Akzentfarbe, Schrift, Grösse, Zeilenabstand, Rand, Deckkraft und Milchglas-Effekt.
  Dazu kommen sechs Vorlagen (⌥⌘1 bis ⌥⌘6). Mit ⌘+ und ⌘- änderst du die Schriftgrösse.
- **Ungespeicherte Änderungen:** Beim Schliessen fragt Textli nach.

Gespeichert wird immer reiner UTF-8-Text. Themes und Links betreffen nur die Anzeige.

## Installieren

Voraussetzungen sind macOS 12 oder neuer und die Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone https://github.com/imarcch/textli.git
cd textli
bash build.sh
```

`build.sh` baut `Textli.app`, erzeugt das Icon und installiert die App in `/Applications`
(bzw. `~/Applications`). Danach legt es sie ins Dock und startet sie.
Für ein Update genügt `git pull && bash build.sh`.

## Icon

Liegt eine `icon.png` (quadratisch, am besten 1024 × 1024) im Ordner, wird sie als App-Icon verwendet.
Ohne sie zeichnet `make_icon.swift` ein Standard-Icon.

## Dateien

| Datei | Inhalt |
|---|---|
| `main.swift` | App, Editor-Fenster, Menüs, Speichern/Öffnen, Listen, Links |
| `Theme.swift` | Theme-Modell, Vorlagen, Speicherung |
| `Settings.swift` | Einstellungsfenster |
| `Info.plist` | App-Metadaten |
| `build.sh` | Bauen, Installieren, Dock |
| `make_icon.swift` | Standard-Icon (falls keine `icon.png` vorhanden ist) |
