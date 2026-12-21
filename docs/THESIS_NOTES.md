# Notizen für die Diplomarbeit

Wird nach jedem Meilenstein ergänzt. Nur Fakten aus dem tatsächlichen Code und aus echten Messungen.

## 1. Problemstellung und Ziel

Beim Steeldart müssen die Punkte jeder Aufnahme addiert und vom Rest abgezogen werden. Kommerzielle Systeme (z. B. Autodarts, Scolia) erkennen Treffer mit drei fest montierten Kameras. Ziel dieser Arbeit ist eine App, die das mit einer einzigen, bereits vorhandenen Kamera schafft: der Rückkamera des eigenen Handys.

## 2. Stand der Technik

*Offen (M6/M7):* Ein-Kamera-Ansätze (DeepDarts, McNally et al. 2021), Mehrkamera-Systeme, bestehende Handy-Apps.

## 3. Grundlagen

### 3.1 Geometrie der Dartscheibe (umgesetzt in M1)

Die Scheibe wird in einem eigenen Koordinatensystem in Millimetern beschrieben: Ursprung in der Bullmitte, x nach rechts, y nach oben (Blick von vorne, 20 oben). Ein Punkt wird in Polarkoordinaten umgerechnet:

- Abstand zur Mitte: r = √(x² + y²)
- Winkel im Uhrzeigersinn ab 12 Uhr: θ = atan2(x, y), auf [0°, 360°) gebracht. Die Argumente sind gegenüber der üblichen Mathematik-Konvention vertauscht, dadurch zählt der Winkel ab der y-Achse im Uhrzeigersinn.

Standardmaße (Radien ab Mitte): Bull 6,35 mm, Single Bull 15,9 mm, Triple 99–107 mm, Doppel 162–170 mm. Die 20 Segmente sind je 18° breit, die 20 liegt mittig oben (−9° bis +9°). Das Segment ergibt sich als

  Segment = Reihenfolge[⌊((θ + 9°) mod 360°) / 18°⌋]

mit der Reihenfolge 20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5. Der Ring ergibt sich allein aus r. Drähte werden als unendlich dünn betrachtet; die Grenzwerte sind eindeutig festgelegt (z. B. r = 99 mm zählt schon als Triple) und durch Tests abgesichert.

Code: `packages/core/lib/src/board/dartboard.dart`, Tests: `packages/core/test/board/`.

Für spätere Konfidenzwerte berechnet `distanceToNearestBoundary` den Abstand eines Punkts zum nächsten Draht: radial |r − Ringradius|, zu einem Segmentdraht r · sin(Δθ), wobei Δθ der Winkelabstand zur nächsten Segmentgrenze ist.

### 3.2 Regeln und Ereignismodell (umgesetzt in M2)

Der Spielstand wird nie direkt verändert, sondern bei jeder Änderung aus der Ereignisliste neu berechnet (Event Sourcing). Ereignisse: geworfener Dart (Feld, Quelle manuell/klassisch/KI/kombiniert, Konfidenz, optional Trefferpunkt in mm) und Aufnahmeende. Rückgängig heißt „letztes Ereignis entfernen“, Korrektur heißt „Ereignis ersetzen und neu berechnen“. Weil auch automatische Aufnahmeenden als Ereignis gespeichert werden, verschiebt eine Korrektur keine Darts zwischen Spielern. Bust-Regeln: Rest unter 0, Rest 1 bei Double- oder Master-Out, Rest 0 ohne gültigen Abschlussdart; dann zählt die Aufnahme 0 Punkte.

Checkout-Vorschläge entstehen durch vollständige Suche über alle 62 Felder (bei 3 Darts höchstens 62 × 62 × 21 Kombinationen, zwischengespeichert pro Rest). Bewertung siehe DECISIONS.md: erst Dartanzahl, dann eine Summe aus Rang des Abschlussdoppels (doppelt gewichtet) und Rängen der Vorbereitungsdarts. Unmöglich mit 3 Darts bei Double-Out sind 159, 162, 163, 165, 166, 168, 169.

Kennzahlen: 3-Dart-Average = Punkte ÷ Darts × 3 (Bust: 0 Punkte, tatsächliche Darts); First-9-Average aus den ersten neun Darts jedes Legs; Checkout-Quote = gewonnene Legs ÷ Darts, die bei möglichem Ein-Dart-Finish geworfen wurden.

### 3.3 Differenzbild und robustes Bewegungsmaß (umgesetzt in M3)

Bewegung wird aus dem Unterschied zweier aufeinanderfolgender Graustufenbilder gemessen. Vorverarbeitung: Verkleinern um einen ganzzahligen Faktor (Mittelwert über Blöcke, z. B. 1280×720 → 320×180) und eine 3×3-Mittelwertglättung; beides senkt das Sensorrauschen (Mittelwert über n Pixel: Rauschen sinkt mit √n). Für jedes Pixel ergibt sich die Differenz d = aktuell − vorher. Weil sich in den meisten Bildern fast alle Pixel nicht bewegen, schätzen robuste Kennzahlen das Rauschen auch dann, wenn ein Teil des Bilds sich bewegt: der Median m (globale Helligkeitsänderung) und die mittlere absolute Abweichung MAD = Median(|d − m|). Für normalverteiltes Rauschen gilt σ ≈ 1,4826 · MAD. Ein Pixel gilt als bewegt, wenn |d − m| > 4σ (mindestens 6 Graustufen); bei reinem, normalverteiltem Rauschen trifft das rechnerisch auf etwa 0,006 % der Pixel zu. Das Bewegungsmaß ist der Anteil bewegter Pixel innerhalb der Scheibenmaske. Alle Rechnungen laufen über ein Histogramm der Differenzen, also ohne Sortieren und ohne Speicher pro Pixel.

### 3.4 Weitere Grundlagen

*Offen:* Lochkameramodell, Homographie (M4), Pfeilerkennung (M6), Objektdetektion (M7).

## 4. Systemarchitektur

Zwei Teile: ein reines Dart-Paket (`packages/core`) ohne Abhängigkeit zu Flutter oder zur Kamera, und die Flutter-App (`app/`) als dünne Schicht für Kamera, Oberfläche und Speicherung. Dadurch lassen sich alle Algorithmen ohne Handy mit aufgezeichneten Daten testen.

## 5. Implementierung

### 5.1 Virtuelle Dartscheibe (M1)

Die Zeichnung (`DartboardPainter`) und die Eingabe per Antippen (`DartboardInput`) verwenden dieselbe Geometrie wie die Punkteberechnung. Die Umrechnung zwischen Bildschirmpixeln und Scheiben-Millimetern übernimmt `BoardCanvasMapping`; nur dort wird die y-Achse gespiegelt (Bildschirm: y nach unten). Ein Widget-Test tippt die Mitte aller 62 Felder an und prüft das Ergebnis.

### 5.2 Spiel und Speicherung (M2)

Die App ist eine dünne Schicht über dem Core-Paket: Ein Riverpod-`Notifier` hält das laufende Spiel, ruft bei jeder Eingabe die Core-Funktion auf und speichert danach das Spiel als JSON-Datei (Begründung in DECISIONS.md). Eingabe wahlweise über die virtuelle Scheibe oder ein Tastenraster (S/D/T, 1–20, 25, Bull, Miss). Ein angetippter Dart öffnet die Korrektur. Testbarkeit: Ein Widget-Test spielt ein komplettes 501-Spiel mit zwei Spielern durch die echte Oberfläche; die Abdeckung des Core-Pakets liegt bei 96 %.

### 5.3 Kamera und Verarbeitungs-Pipeline (M3)

Die Kamera liefert YUV-Bilder; die Y-Ebene ist das Graustufenbild, Zeilen können aufgefüllt sein (Zeilenabstand > Breite). Die App reicht jedes Bild an ein eigenes Isolate (paralleler Dart-Ausführungsstrang mit eigenem Speicher) weiter, damit die Oberfläche flüssig bleibt. Ist das Isolate noch beschäftigt, wird das neue Bild verworfen statt gepuffert. Die eigentliche Verarbeitung (`VisionPipeline`) liegt im plattformunabhängigen Core-Paket und läuft genauso auf aufgezeichneten Bildfolgen (`SequenceFrameSource`), was Tests und Auswertungen ohne Handy erlaubt. Die Kamera wird freigegeben, sobald die App in den Hintergrund geht, und beim Zurückkommen neu geöffnet.

Messung im Cloud-Entwicklungsrechner (4 Kerne, kein Handy; synthetische Bilder; `benchmark/motion_benchmark.dart`): Bewegungsmaß für ein 1280×720-Bild im Mittel 1,7 ms (p95 1,9 ms), für 1920×1080 2,9 ms (p95 3,2 ms). Die Messung am Handy folgt über den Messwerte-Bildschirm.

## 6. Evaluation

*Offen (M5–M7).*

## 7. Diskussion und Ausblick

*Offen.*
