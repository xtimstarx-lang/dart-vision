# Messprotokoll: Aufnahmen für die Auswertung

So entstehen die echten Messdaten für Kapitel 6 der Arbeit und die
Trainingsdaten für das KI-Modell (M7). Alles, was bisher in den Tests steht,
ist SYNTHETISCH; echte Zahlen gibt es erst mit diesen Aufnahmen. Ziel für die
klassische Erkennung (M6): mindestens 80 % richtige Felder und ein Ergebnis
höchstens 1 s nach dem Einschlag.

## Aufbau

- Handy fest montieren (Stativ oder Halterung), nicht in der Hand halten.
  Es darf sich während einer Sitzung nicht bewegen, sonst stimmt die
  Kalibrierung nicht mehr.
- Abstand und Winkel wie im Setup-Assistenten beschrieben: ganze Scheibe mit
  Zahlenring im Bild, Blick schräg von unten oder von der Seite, nicht direkt
  von vorne (sonst verdecken die Flights die Spitzen).
- Licht: gleichmäßig, möglichst ohne harte Schatten. Für die Arbeit je eine
  Sitzung bei guter Beleuchtung, bei schwachem Licht und mit Gegenlicht
  (Fenster) aufnehmen, damit sich die Fälle vergleichen lassen.
- Für jede Sitzung notieren (z. B. als Foto vom Aufbau): Handy-Modell,
  Abstand zur Scheibe in cm, ungefährer Blickwinkel, Licht, Pfeilsorte.

## Ablauf einer Sitzung

1. App öffnen → **Kamera einrichten**, Scheibe ausrichten, **Kalibrieren**.
   Die Bull-Abweichung sollte unter 3 mm liegen; sonst neu antippen.
2. **Würfe aufnehmen** → bei Bedarf „Bildfolge mitspeichern“ einschalten
   (braucht mehr Speicher; für Tests der Bewegungserkennung) → **Aufnahme
   starten**.
3. Normal werfen. Nach jedem Pfeil wartet die App, bis die Scheibe ruhig
   ist, und speichert ein Bild vorher und nachher. Wenn eine Aufnahme fehlt,
   **Wurf jetzt aufnehmen** tippen.
4. Nach drei Pfeilen die Pfeile ziehen, ruhig aus dem Bild gehen. Auch das
   wird aufgenommen und später als „Pfeile gezogen“ markiert.
5. **Beenden und labeln**.

Richtwert: mindestens 50 Würfe pro Sitzung (Abnahme von M5), für die Arbeit
mehrere Sitzungen mit zusammen einigen hundert Würfen. Lieber mehrere kürzere
Sitzungen unter verschiedenen Bedingungen als eine sehr lange.

## Labeln

- Jede Aufnahme labeln, auch die ohne neuen Pfeil („Nichts Neues“, „Pfeile
  gezogen“). Für das KI-Training muss klar sein, welche Pfeile auf einem Bild
  stecken; nach einer ungelabelten Aufnahme werden die Bilder bis zum
  nächsten „Pfeile gezogen“ nicht verwendet.
- Die Spitze dort antippen, wo der Pfeil in die Scheibe eintritt, nicht am
  Schaft. Zum genauen Setzen den Punkt ziehen, die Lupe zeigt die Stelle.
- Stimmt das berechnete Feld nicht (Spitze genau auf einem Draht, Pfeil
  schräg), das Feld über den Chip korrigieren. Korrekturen werden markiert
  und lassen sich in der Arbeit getrennt auswerten.
- Prallt ein Pfeil ab oder landet neben der Scheibe: **Daneben**.

## Export und Auswertung

1. In der Sitzung **Exportieren** → Hinweis lesen → Teilen-Dialog, z. B. in
   Google Drive speichern oder an sich selbst schicken. Die Bilder zeigen
   auch den Raum; nur exportieren, was weitergegeben werden darf.
2. Am Laptop:
   - Bewegungserkennung: `cd packages/core && dart run bin/eval_sequences.dart <Export.zip>`
     (CSV pro Bild auf der Standardausgabe, Zusammenfassung am Ende).
   - KI-Datensatz: `python3 ml/scripts/convert_app_export.py <Export.zip> --out ml/data/yolo`
     (siehe [ml/README.md](../ml/README.md)). Sitzungen für den Test getrennt
     halten, z. B. `--split test` für eine eigene Testsitzung.
   - Wurferkennung noch einmal rechnen: Derselbe Aufruf von
     `eval_sequences.dart` sucht in jedem gelabelten Bildpaar mit der aktuellen
     Erkennung erneut nach Pfeilen und vergleicht mit den Labels. So lässt
     sich eine Verbesserung am Laptop messen, ohne neu zu werfen.
3. In der App zeigt der Bildschirm **Auswertung** Feld-, Segment- und
   Ringgenauigkeit, die häufigsten Verwechslungen, den mittleren Fehler in mm
   und die Latenz; **CSV teilen** liefert die Zahlen für Tabellen und
   Diagramme der Arbeit. Die Erkennung läuft bei jeder Aufnahme mit; beim
   Labeln sind ihre Ergebnisse bewusst nicht zu sehen, damit sie das Label
   nicht beeinflussen.

## Was in die Arbeit gehört

- Anzahl Sitzungen, Würfe und gelabelte Darts je Bedingung.
- Genauigkeit (Feld, Segment, Ring) mit Anzahl, z. B. „412 von 450 Darts
  (91,6 %)“, nie nur Prozent.
- Mittlerer Fehler in mm und die häufigsten Verwechslungen.
- Latenz (Mittel und 95-%-Wert) und das Handy-Modell dazu.
- Klar trennen: synthetische Testergebnisse (Kapitel 5) und echte
  Messungen (Kapitel 6).
