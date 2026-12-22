# Notizen für die Diplomarbeit

Wird nach jedem Meilenstein ergänzt. Nur Fakten aus dem tatsächlichen Code und aus echten Messungen.

## 1. Problemstellung und Ziel

Beim Steeldart müssen die Punkte jeder Aufnahme addiert und vom Rest abgezogen werden. Kommerzielle Systeme (z. B. Autodarts, Scolia) erkennen Treffer mit drei fest montierten Kameras. Ziel dieser Arbeit ist eine App, die das mit einer einzigen, bereits vorhandenen Kamera schafft: der Rückkamera des eigenen Handys.

## 2. Stand der Technik

*Offen (M7):* Ein-Kamera-Ansätze (DeepDarts, McNally et al. 2021), Mehrkamera-Systeme, bestehende Handy-Apps.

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

### 3.5 Kameralage und Richtung eines Pfeils im Bild (umgesetzt in M6)

Aus der Homographie allein folgt, wo ein Punkt auf der Scheibe liegt, nicht aber, in welche Richtung ein Pfeil aus der Scheibe ragt. Dafür braucht man die Kameralage. Mit der Brennweite f in Pixeln (aus dem Blickwinkel φ entlang der langen Bildseite b: f = (b/2) / tan(φ/2)) und dem Hauptpunkt in der Bildmitte gilt für die Abbildung Scheibe → Bild G = λ · K · [r₁ r₂ t] mit der Kameramatrix K. Aus den Spalten von K⁻¹G folgen λ (weil |r₁| = 1), die Drehachsen r₁, r₂ (nach Gram-Schmidt senkrecht gemacht), r₃ = r₁ × r₂ mit dem Vorzeichen, bei dem die Kamera vor der Scheibe steht, und die Verschiebung t. Ein Pfeil, der in P steckt und L mm senkrecht herausragt, endet im Bild bei der Projektion von (P, L). Die Richtung d(P) von der Spitze zu diesem Punkt ist die erwartete Pfeilrichtung.

### 3.6 Pfeil im Differenzbild finden (umgesetzt in M6)

Verglichen werden das Ruhebild vor und nach dem Wurf (je der Mittelwert aus 4 ruhigen Bildern, das halbiert das Rauschen):

1. **Glätten und Helligkeit angleichen.** 3×3-Mittelwert; danach Geradenanpassung Referenz ≈ g · aktuell + o über die unveränderten Pixel, Ausreißer werden weggelassen.
2. **Differenz mit Kantentoleranz.** Zittert die Scheibe nach dem Einschlag um Bruchteile eines Pixels, ändern sich alle Kanten. Deshalb steigt die Schwelle an Kanten um Helligkeitssprung pro Pixel × 0,6 px.
3. **Zwei Schwellen (Hysterese).** Die niedrige kommt aus dem Rauschen (5σ, σ aus dem MAD, mindestens 7 Graustufen), die hohe aus dem Verfahren von Otsu, das die Trennung zweier Häufungen im Histogramm maximiert. Eine Fläche zählt, wenn sie die niedrige überschreitet und einen Kern über der hohen enthält. So bleibt die dünne, kontrastarme Stahlspitze erhalten, ohne dass Rauschen durchkommt.
4. **Morphologie und zusammenhängende Flächen.** Öffnen gegen Einzelpixel, Schließen gegen kleine Lücken.
5. **Modellanpassung.** Gesucht ist ein Pfeil, der in T beginnt und nahe d(T) verläuft, wahlweise mit einem Schatten ab demselben T. Bewertung: erklärte Linienlänge minus fehlende Stücke minus feste Kosten für den Schatten. Jedes geänderte Pixel zählt mit 1 ÷ örtlicher Breite, damit die dünne Spitze so viel wiegt wie ein gleich langes Stück Flight.
6. **Feinbestimmung der Spitze.** Gewichtete Ausgleichsgerade durch Spitze und Barrel. Ohne Schatten liegt die Spitze dort, wo die Differenz entlang der Achse auf die Hälfte gefallen ist; mit Schatten im Schnittpunkt von Pfeilachse und Schattenlinie.
7. **Verdeckte Spitze.** Ist die Scheibe vor dem sichtbaren Ende genauso hell wie die Spitze, kann die Spitze weiter reichen, als man sieht. Dann wird die Mitte des möglichen Bereichs genommen (höchstens 12 mm) und die Unsicherheit erhöht.
8. **Konfidenz.** Mit dem Abstand a zum nächsten Draht und der Unsicherheit σ der Spitze ist die Wahrscheinlichkeit für die richtige Seite ½ · (1 + erf(a / (σ√2))), mal Abschlägen für unpassende Form und Lücken.

Warum nicht einfach das äußerste Pixel? Siehe DECISIONS.md („Pfeilspitze über ein Modell“): Bei einer Lampe über der Scheibe zeigt der Schatten genau in die Gegenrichtung des Pfeils.

Grenze des Verfahrens: In einem Graubild ist eine Spitze, die genauso hell ist wie das Feld dahinter, unsichtbar. Das betrifft graue Spitzen auf roten und grünen Ringen und schwarze Pfeile auf schwarzen Feldern.

### 3.7 Ablauf einer Aufnahme als Zustandsautomat (umgesetzt in M6)

Zustände: leere Scheibe lernen → warten → Bewegung → (Scheibe verdeckt) → Aufnahme fertig → Pfeile werden gezogen → warten. Nach jeder Bewegung, die 400 ms zur Ruhe gekommen ist, wird verglichen: erst mit der leeren Scheibe (wieder leer: Pfeile gezogen), dann mit dem letzten Ruhebild (neue Pfeile, verlorene Pfeile, unklar, nichts, zu groß). Beide Referenzen folgen in Ruhe langsam dem Licht (alle 0,5 s mit Gewicht 0,1). Der Automat fragt nur eine Schnittstelle, deshalb lässt er sich ohne Bilder testen. Das Spiel und die Eingabe von Hand bleiben die Wahrheit: Rückgängig, Korrekturen und „Aufnahme beenden“ werden an den Automaten gemeldet.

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

### 5.6 Wurferkennung und synthetische Ergebnisse (M6)

Weil es noch keine echten Aufnahmen gibt, entstehen die Testbilder im Rechner: Ein Generator zeichnet die Scheibe über das Kameramodell, dazu Pfeile mit Spitze, Barrel, Schaft und Flight, Schatten einer Lampe, Rauschen und Helligkeitsänderungen. Die wahre Spitze ist dadurch bekannt.

SYNTHETISCH (`dart run bin/eval_synthetic.dart 100 2026`, Bilder 1280×720, je 100 zufällige Würfe, gleichmäßig über die Scheibe verteilt, 0 bis 2 Pfeile stecken schon, Neigung bis 12°, helle, mittlere und schwarze Pfeile, Rauschen σ = 3 Graustufen):

| Kamera (Abstand, Winkel, Lage), Licht | Felder richtig | Fehler Median | Fehler 95 % | unsicher markiert | falsch und nicht markiert |
|---|---|---|---|---|---|
| 70 cm, 45°, unten, ohne Schatten | 91 von 100 | 0,41 mm | 3,28 mm | 10 | 5 |
| 70 cm, 45°, unten, Lampe oben | 94 von 100 | 0,56 mm | 2,64 mm | 12 | 2 |
| 70 cm, 45°, unten, Lampe seitlich | 97 von 100 | 0,44 mm | 2,51 mm | 12 | 1 |
| 70 cm, 45°, unten, Schatten gegenüber | 84 von 100 | 1,30 mm | 10,22 mm | 20 | 6 |
| 60 cm, 40°, unten seitlich, ohne Schatten | 88 von 100 | 0,27 mm | 2,85 mm | 13 | 4 |
| 60 cm, 40°, unten seitlich, Lampe oben | 87 von 100 | 1,56 mm | 12,03 mm | 16 | 5 |
| 60 cm, 40°, unten seitlich, Lampe seitlich | 97 von 100 | 0,61 mm | 1,95 mm | 16 | 0 |
| 60 cm, 40°, unten seitlich, Schatten gegenüber | 88 von 100 | 1,03 mm | 10,75 mm | 23 | 4 |
| 80 cm, 55°, seitlich, ohne Schatten | 87 von 100 | 0,47 mm | 3,88 mm | 8 | 10 |
| 80 cm, 55°, seitlich, Lampe oben | 99 von 100 | 0,51 mm | 2,17 mm | 13 | 1 |
| 80 cm, 55°, seitlich, Lampe seitlich | 77 von 100 | 2,84 mm | 37,05 mm | 24 | 7 |
| 80 cm, 55°, seitlich, Schatten gegenüber | 94 von 100 | 0,51 mm | 2,07 mm | 11 | 3 |
| 65 cm, 30°, unten, ohne Schatten | 86 von 100 | 0,42 mm | 12,16 mm | 12 | 9 |
| 65 cm, 30°, unten, Lampe oben | 90 von 100 | 0,70 mm | 9,35 mm | 15 | 5 |
| 65 cm, 30°, unten, Lampe seitlich | 97 von 100 | 0,48 mm | 2,11 mm | 12 | 2 |
| 65 cm, 30°, unten, Schatten gegenüber | 85 von 100 | 1,17 mm | 12,15 mm | 17 | 9 |

Zusammen 1441 von 1600 Feldern richtig (90,1 %). Kein Pfeil wurde ganz übersehen, 7-mal wurde einer zu viel gemeldet. Als unsicher markiert wurden 234 Darts (14,6 %), darunter 86 der 159 falschen Felder (54 %). Der Startwert 2026 wurde nicht zum Einstellen der Schwellwerte benutzt; mit dem dafür benutzten Startwert 5 waren es 97,2 % (622 von 640). Der Unterschied zeigt, wie sehr man sich mit den eigenen Einstelldaten täuschen kann.

Ist die Konfidenz ehrlich? Vergleich von angegebener und tatsächlicher Trefferquote auf denselben 1600 Würfen:

| Konfidenz | Darts | im Mittel angegeben | tatsächlich richtig |
|---|---|---|---|
| unter 50 % | 13 | 44,7 % | 46,2 % |
| 50–60 % | 109 | 54,8 % | 57,8 % |
| 60–70 % | 112 | 64,7 % | 70,5 % |
| 70–80 % | 114 | 74,8 % | 82,5 % |
| 80–90 % | 129 | 85,1 % | 84,5 % |
| 90–95 % | 119 | 92,7 % | 93,3 % |
| ab 95 % | 1004 | 99,4 % | 97,5 % |

Woher die Fehler kommen: In einem Vorlauf mit anderen Startwerten (11 und 12, 1920 Würfe) lag die gefundene Spitze bei 145 von 193 falschen Feldern weniger als 2 mm neben einem Draht. Der Rest sind vor allem Spitzen, die so hell sind wie das Feld dahinter, und Schatten, die im Bild fast auf dem Pfeil liegen (deutlich am schlechtesten: Kamera seitlich mit Lampe von der Seite, 77 von 100).

Diese Zahlen sagen, was das Verfahren unter bekannten Bedingungen kann. Echte Bilder haben Unschärfe, Spiegelungen, abgenutzte Scheiben, Kalibrierfehler und andere Pfeile; hier war die Kalibrierung exakt. Sie ersetzen die Messung mit echten Aufnahmen nicht.

Rechenzeit auf dem Cloud-Rechner (kein Handy; `benchmark/detection_benchmark.dart`, Ausschnitt 765×673 Pixel): Differenzbild 53 ms, ganzer Vergleich mit Schatten 84 ms, Prüfung der Kameralage 2,2 ms. Dazu kommen 400 ms Wartezeit, bis das Bild als ruhig gilt.

Im Spiel erscheinen erkannte Darts wie getippte. Jeder speichert Vorhersage, Konfidenz, Punkt in mm und Latenz; nach einer Korrektur steht damit fest, ob die Erkennung richtig lag. Ein App-Test spielt mit künstlichen Kamerabildern ganze Aufnahmen durch die echte Oberfläche: drei Darts, Abpraller, vergessener Pfeil, Bust, vorzeitiges Ziehen mit Rückgängig, angestoßenes Handy, App im Hintergrund.

## 6. Evaluation

Kennzahlen (umgesetzt in M5, `evaluation.dart`), jeweils über alle Darts mit Vorhersage und Wahrheit (Label oder Feld nach Korrektur im Spiel):

- Feld-Genauigkeit: Anteil der Darts mit genau richtigem Feld.
- Segment-Genauigkeit: richtige Zahl, unabhängig vom Ring (beide Bullfelder zählen als ein „Segment“, ebenso zwei Fehlwürfe).
- Ring-Genauigkeit: richtiger Ring (Single, Double, Triple, 25, Bull, daneben), unabhängig von der Zahl. Innerer und äußerer Single-Bereich werden nicht unterschieden.
- Häufigste Verwechslungen: Paare (vorhergesagt, tatsächlich) nach Anzahl, z. B. T20 statt S1.
- Mittlerer Fehler in mm: Abstand zwischen vorhergesagter und gelabelter Spitze auf der Scheibe (beide mit H abgebildet), nur für Darts mit beiden Spitzen.
- Latenz: Zeit vom Ende der Bewegung bis zum Ergebnis, Mittel und 95-%-Quantil.

Messprotokoll: [EVALUATION.md](EVALUATION.md). Echte Messwerte entstehen mit Tims Aufnahmen; bisher gibt es nur synthetische Testergebnisse (Kapitel 5).

## 7. Diskussion und Ausblick

*Offen.*
