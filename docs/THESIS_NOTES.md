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

### 3.4 Homographie und Kalibrierung (umgesetzt in M4)

Die Scheibe ist eine Ebene. Zwischen einer Ebene und ihrem Kamerabild vermittelt eine projektive Abbildung, die Homographie: (u, v, w)ᵀ = H · (x, y, 1)ᵀ mit der 3×3-Matrix H und dem Bildpunkt (u/w, v/w). H hat 8 Freiheitsgrade (die Skalierung ist beliebig, festgelegt durch h₃₃ = 1), jedes Punktpaar liefert 2 Gleichungen, also reichen 4 Punktpaare, von denen keine drei auf einer Linie liegen. Berechnet wird H mit der Direct Linear Transformation (DLT): Die Gleichungen u·(h₃₁x + h₃₂y + 1) = h₁₁x + h₁₂y + h₁₃ (und entsprechend für v) sind linear in den 8 Unbekannten. Vorher werden beide Punktmengen nach Hartley normiert (Schwerpunkt in den Ursprung, mittlerer Abstand √2), sonst mischen sich in der Matrix Zahlen um 1 und um 10⁶ und das Gleichungssystem wird schlecht konditioniert. Gelöst wird mit Gauß-Elimination mit Spaltenpivotisierung; bei mehr als 4 Punkten nach der Methode der kleinsten Quadrate über die Normalengleichungen.

Kalibrierpunkte sind vier Stellen auf der Außenkante des Doppelrings an Segmentgrenzen (20/1, 6/10, 3/19, 11/14), je 90° auseinander, also (170 · sin θ; 170 · cos θ) mm mit θ = 9°, 99°, 189°, 279°. Optional kommt die Bullmitte als fünfter Punkt dazu. Weil H aus genau vier Punkten jede Lage dieser Punkte exakt trifft, prüft der vierte Punkt nichts; der fünfte schon: Die App berechnet H nur aus den vier Randpunkten und misst, wie weit die angetippte Bullmitte vom Ursprung entfernt abgebildet wird (in mm, Warnung ab 3 mm). Erst danach geht der Bullpunkt in die endgültige Ausgleichsrechnung ein.

Plausibilitätsprüfungen: keine drei Punkte (fast) auf einer Linie (Dreiecksfläche unter 2 % des größten Abstands im Quadrat), Reihenfolge im Uhrzeigersinn (positive Fläche nach der Gaußschen Trapezformel in Bildkoordinaten mit y nach unten), Determinante ≠ 0, und der Rand der Scheibe (r = 170 mm) muss vollständig im Bild und vor der Kamera liegen.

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

### 5.4 Kalibrierung (M4)

Kalibriert wird auf einem eingefrorenen Bild aus dem Kamerastrom, nicht auf einem Foto: So liegen die Punkte genau in den Koordinaten, mit denen die Bildverarbeitung rechnet (Sensor-Ausrichtung). Angezeigt wird das Bild aufrecht gedreht; Antippen, Lupe und Drahtmodell rechnen zwischen Bildschirm und Sensorkoordinaten um. Die Punkte lassen sich mit dem Finger verschieben (eine 3-fach-Lupe zeigt die Stelle über dem Finger) und pixelweise mit Pfeiltasten nachjustieren. Das Ergebnis wird als Drahtmodell (Ringe, Segmentlinien, Zahlen, abgebildet mit G = H⁻¹) über das Bild gelegt und vom Nutzer bestätigt. Danach gilt: Bewegung zählt nur noch im Bereich der Scheibe (r ≤ 225 mm, als Polygon ins Bild projiziert), Belichtung und Fokus werden gesperrt, und das Drahtmodell liegt live über der Vorschau. Die Kalibrierung wird als JSON gespeichert und beim nächsten Start angeboten, wenn die Bildgröße passt.

Genauigkeit auf synthetischen Daten (SYNTHETISCH: simulierte Lochkamera, 1280×720, 65° Bildwinkel, Abstand 45–95 cm, Blickwinkel 30–60°, 200 zufällige Kameralagen, je 50 Prüfpunkte innerhalb des Doppelrings; `homography_test.dart`): Ohne Rauschen wird H auf besser als 10⁻⁶ rekonstruiert. Mit 0,5 px normalverteiltem Fehler beim Antippen der vier Kalibrierpunkte liegt der Fehler auf der Scheibe im Mittel bei 0,42 mm, das 95-%-Quantil bei 0,91 mm, das 99-%-Quantil bei 1,21 mm und der größte Einzelwert bei 2,74 mm. Mit acht Randpunkten sinken die Werte auf 0,30 mm (Mittel), 0,66 mm (95 %) und 1,43 mm (Maximum). Die Spezifikation verlangt „< 1 mm“; der Test prüft den mittleren Fehler je Kalibrierung und das 95-%-Quantil, weil einzelne Ausreißer bei flachem Blickwinkel und großem Abstand darüber liegen. Messungen mit echten Bildern folgen in M5.

### 5.5 Aufnahme, Labeln und Export (M5)

Der Aufnahmemodus nutzt einen einfachen Zustandsautomaten auf dem Bewegungsmaß aus 3.3: Ruhe → Bewegung → wieder ruhig. Gilt die Scheibe 400 ms lang als ruhig, nimmt die App das nächste Bild des Kamerastroms als Nachher-Bild; Vorher-Bild ist das Nachher-Bild der vorigen Aufnahme. Gespeichert wird nur der Ausschnitt um die Scheibe (umschließendes Rechteck des Scheibenrands bei r = 225 mm, abgebildet mit der Homographie, plus 5 % Rand), in der vollen Auflösung des Bildstroms als JPEG. Die Farbbilder entstehen aus den YUV-Ebenen des Bildstroms (Y in voller, U und V in halber Auflösung) nach BT.601 mit voller Bandbreite: R = Y + 1,402 (V − 128), G = Y − 0,344 (U − 128) − 0,714 (V − 128), B = Y + 1,772 (U − 128), in Festkomma-Arithmetik. Optional werden die verkleinerten Graubilder der letzten 2 s mitgespeichert, damit sich die Bewegungserkennung später am Laptop mit denselben Daten wiederholen lässt (`bin/eval_sequences.dart`).

Beim Labeln tippt man die Spitze jedes neuen Pfeils auf dem Nachher-Bild an; gespeichert wird die Pixelkoordinate im ganzen Kamerabild. Das Feld ergibt sich aus der Kalibrierung (Bildpunkt → Scheibenpunkt mit H, dann Feld nach 3.1) und kann korrigiert werden; Korrekturen werden markiert. Aufnahmen ohne neuen Pfeil werden als „Pfeile gezogen“ oder „Nichts Neues“ markiert. Daraus folgt für jedes Bild, welche Pfeile darauf stecken (alle seit dem letzten Ziehen), was das KI-Training braucht.

Der Export ist eine ZIP-Datei mit Metadaten (App-Version, Gerätemodell, Bildgröße, Bildwinkel, Kalibrierung, Schwellwerte), einer Zeile pro Dart in `throws.jsonl`, den Bildern und den Bildfolgen. Er verlässt das Handy nur über den Teilen-Dialog nach einem Hinweis, dass die Bilder auch den Raum zeigen können. Ein Python-Skript wandelt ihn in einen YOLO-Datensatz um (Klassen: vier Kalibrierpunkte und Pfeilspitze); geteilt wird nach Sitzungen, damit fast gleiche Bilder nicht zugleich im Training und im Test landen.

## 6. Evaluation

Kennzahlen (umgesetzt in M5, `evaluation.dart`), jeweils über alle Darts mit Vorhersage und Wahrheit (Label oder Feld nach Korrektur im Spiel):

- Feld-Genauigkeit: Anteil der Darts mit genau richtigem Feld.
- Segment-Genauigkeit: richtige Zahl, unabhängig vom Ring (beide Bullfelder zählen als ein „Segment“, ebenso zwei Fehlwürfe).
- Ring-Genauigkeit: richtiger Ring (Single, Double, Triple, 25, Bull, daneben), unabhängig von der Zahl. Innerer und äußerer Single-Bereich werden nicht unterschieden.
- Häufigste Verwechslungen: Paare (vorhergesagt, tatsächlich) nach Anzahl, z. B. T20 statt S1.
- Mittlerer Fehler in mm: Abstand zwischen vorhergesagter und gelabelter Spitze auf der Scheibe (beide mit H abgebildet), nur für Darts mit beiden Spitzen.
- Latenz: Zeit vom Ende der Bewegung bis zum Ergebnis, Mittel und 95-%-Quantil.

Messprotokoll: [EVALUATION.md](EVALUATION.md). Echte Messwerte folgen ab M6; bisher gibt es nur synthetische Testergebnisse (Kapitel 5).

## 7. Diskussion und Ausblick

*Offen.*
