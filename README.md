# Bearbeitete Fotos sichern – Plugin für Lightroom Classic

Exportiert ausgewählte Fotos so, dass deine Bearbeitungen als fertige Bilder vorliegen, etwa bevor ein Lightroom-Abo endet. Originale und Katalog werden nicht verändert.

*English: a Lightroom Classic plugin that batch-exports selected photos with a format chosen per photo, resumable and cancellable. The user interface is German.*

## Was exportiert wird

| Original | Ergebnis |
|---|---|
| JPG, HEIC | JPG, Qualität 100, sRGB |
| TIFF, PSD, PNG | PNG, 16 Bit (wählbar 8 Bit), Adobe RGB |
| RAW/DNG, bearbeitet | PNG, 16 Bit (wählbar 8 Bit), Adobe RGB |
| RAW/DNG, unbearbeitet | Kopie der Originaldatei mit Metadaten (XMP-Begleitdatei, bei DNG eingebettet) |
| Videos | werden ignoriert |
| andere Formate | kein Export, Anzeige in einem Meldefenster |

Stichwörter (mit Hierarchie), GPS- und Personendaten werden mit exportiert. **Vor dem Weitergeben der Bilder beachten:** Ortsangaben und Personennamen stecken dann in den Dateien.

### Wann gilt ein RAW als bearbeitet?

Wenn mindestens ein Regler in **Tonwert** (Belichtung, Kontrast, Lichter, Tiefen, Weiß, Schwarz) oder **Präsenz** (Struktur, Klarheit, Dunst entfernen, Dynamik, Sättigung) nicht auf 0 steht, oder wenn das Foto eine Prozessversion vor 2012 hat.

**Nicht** gezählt werden Weißabgleich, Zuschnitt, Gradationskurve, Farbmischer, Schwarzweiß, Masken und Retusche. Ein RAW, an dem nur so etwas geändert wurde, wird als RAW-Kopie exportiert.

## Funktionen

- Abbrechbar; ein neuer Start mit demselben Zielordner macht weiter. Beim Abbrechen werden die laufenden Fotos noch fertig exportiert.
- Exportiert mehrere Fotos gleichzeitig, wählbar von 3 bis 10 (Standard 5). Mehr braucht mehr Arbeitsspeicher und Rechenleistung; ob es schneller ist, hängt von Rechner und Lightroom ab.
- Bereits exportierte Fotos werden übersprungen.
- Seit dem Export geänderte Fotos werden auf Wunsch neu exportiert (Standard: ja). **Dabei wird die alte Exportdatei ersetzt.**
- Die Ordnerstruktur wird nachgebildet; ein wählbarer Basisordner entfällt im Ziel.
- Fremde Dateien werden nie überschrieben.

## Voraussetzungen

Lightroom Classic ab 8.4. Ausprobiert mit 16.0.1 unter Windows; macOS ist ungetestet. Die Cloud-Version „Lightroom“ unterstützt solche Plugins nicht.

## Installation

1. Dieses Repository herunterladen (Code → Download ZIP) und entpacken.
2. In Lightroom Classic: **Datei → Zusatzmodul-Manager → Hinzufügen** und den Ordner `lr-export.lrdevplugin` wählen.

## Benutzung

- **Menü:** Fotos auswählen, dann Bibliothek → Zusatzmoduloptionen → „Markierte Fotos exportieren“.
- **Exportfenster:** Datei → Exportieren, bei „Exportieren nach“ den Eintrag „Bearbeitete Fotos sichern“ wählen. Dort kannst du auch eine Exportvorgabe anlegen, die dann im Rechtsklick-Menü erscheint.

Hat ein Foto veraltete KI-Einstellungen, aktualisiert das Plugin sie vor dem Export selbst, statt auf die Abfrage von Lightroom zu warten. Dadurch ändert sich das Foto im Katalog und kann sichtbar anders aussehen.

Im Zielordner legt das Plugin `_lr-export-protokoll.tsv` an. Es merkt sich darin, was schon exportiert ist. Die Datei enthält die Pfade deiner Originale.

PNGs in 16 Bit sind groß (bei 24 Megapixeln grob 100 MB und mehr). Mit „PNG-Farbtiefe: 8 Bit“ werden sie deutlich kleiner, haben aber weniger Reserven für spätere Nachbearbeitung. Die Wahl gilt für neu erzeugte Dateien; schon Exportiertes bleibt, wie es ist. Unter 500 MB freiem Speicher stoppt der Lauf.

## Entwicklung

Die Tests laufen ohne Lightroom mit [LuaJIT](https://luajit.org/):

```
luajit tests/run.lua
```

## Haftung und Marken

Ohne Gewähr. Behalte immer eine Sicherung deiner Originale und deines Katalogs. Adobe und Lightroom sind Marken von Adobe; dieses Projekt steht in keiner Verbindung zu Adobe.

## Autor

Roland Brunner ([roviga](https://github.com/roviga))

## Lizenz

[MIT](LICENSE)
