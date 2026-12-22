# Fortschritt

Meilensteine laut [BAU_PROMPT.md](BAU_PROMPT.md), Abschnitt 9. ✅ erledigt · 🟡 teilweise · ⬜ offen

## M0 Projektgerüst 🟡

- ✅ Monorepo: `packages/core` (Pure Dart), `app` (Flutter, Android + iOS), `docs`, `tool`
- ✅ Lints und strenge Analyzer-Optionen in beiden Paketen
- ✅ `.gitignore` inkl. Schlüssel, `key.properties`, `ml/data/`
- ✅ GitHub-Actions-Workflow `ci.yml`: Core testen, App analysieren und testen, Release-APK als Artefakt; iOS-Kompilierung manuell auslösbar
- ✅ README, DECISIONS, PROGRESS, THESIS_NOTES, KI_NUTZUNG, BAU_PROMPT
- ✅ Paket-ID `at.dartvision.app`, Anzeigename „DartVision“, iOS-Kamera-Begründung auf Deutsch
- ✅ `tool/setup_cloud.sh` für neue Cloud-Sitzungen
- ✅ CI läuft grün auf GitHub (2026-12-22, Commit bbc2df4): Core, App und Release-APK (59,5 MB); die APK fordert nur die Kamera an, weder Internet noch Mikrofon oder Speicher
- ⬜ Tim hat die APK auf seinem Handy installiert und gestartet
- ⬜ `minSdk`/`targetSdk` werden in M3 festgelegt, wenn Kamera- und TFLite-Pakete dazukommen

## M1 Board-Geometrie und virtuelle Scheibe 🟡

- ✅ `BoardSpec` (Standardmaße), `BoardPoint` (mm, Polarkoordinaten), `DartField` (62 Felder + Miss, Parser), `Dartboard` (`hitAt`, `fieldAt`, Feldmitten, Abstand zur nächsten Grenze)
- ✅ Alle Pflicht-Tests aus Abschnitt 6.2 (51 Tests im Core-Paket grün)
- ✅ `DartboardPainter` zeichnet die Scheibe aus derselben Geometrie, mit Hervorhebung und Markern
- ✅ `DartboardInput`: Tippen → Feld über die Core-Funktion; Widget-Test tippt alle 62 Feldmitten an
- ✅ Golden-Test der Scheibe (`app/test/widgets/goldens/dartboard.png`)
- ✅ Testbildschirm „Dartscheibe testen“ in der App
- ⬜ Tim prüft am Handy, dass Tippen das richtige Feld zeigt

## M2 Spiellogik und manuell spielbare App 🟡

- ✅ Core: X01 als Ereignisliste (`DartThrown`, `TurnEnded`), 301/501/701 oder frei (2–1001), 1–8 Spieler, Legs und Sets, Straight-/Double-In, Single-/Double-/Master-Out, alle Bust-Regeln, Anwurfwechsel pro Leg und Set
- ✅ Rückgängig (auch über Leg-Grenzen) und Korrekturen, die nachträglich einen Bust auslösen, aufheben oder das Spiel beenden
- ✅ Checkout-Vorschläge für 1–3 Darts in allen Out-Modi; Wege entsprechen den üblichen Tabellen (Test mit 12 Referenzwerten)
- ✅ Statistik: 3-Dart-Average, First-9, Checkout-Quote, 100+/140+/180, höchster Checkout, Darts pro Leg
- ✅ Core: 100 Tests grün, Zeilenabdeckung 96,1 %; die CI bricht unter 90 % ab (`tool/check_coverage.sh`)
- ✅ Bildschirme Start (mit „Fortsetzen“), Spiel einrichten, Spiel (manuell: Scheibe oder Tastenraster), Korrektur per Antippen eines Darts, Spielende mit Statistik und Revanche, Statistik mit Verlauf und Löschen
- ✅ Speicherung nach jedem Dart als JSON-Datei; ein unterbrochenes Spiel wird nach dem Neustart angeboten
- ✅ Vibration bei jeder Eingabe und bei Leg-Gewinn
- ✅ App: 15 Tests grün, darunter ein komplettes 501-Double-Out-Spiel mit 2 Spielern durch die echte App, Bust/Rückgängig/Korrektur, Fortsetzen nach Neustart
- ⬜ APK auf Tims Handy (liegt seit 2026-12-22 bereit)
- ✅ Sprachausgabe und Einstellungen-Bildschirm (nachgeholt in M6)

## M3 Kamera und Pipeline-Grundgerüst 🟡

- ✅ Core `vision/`: `GrayFrame` (mit Zeilenabstand), Y-Ebene und BGRA → Graustufen, Verkleinern, 3×3-Glättung, Ellipsenmaske
- ✅ `MotionDetector`: Bewegungsmaß mit Schwelle aus dem Rauschen (σ aus dem MAD), gleitend über die ruhigen Bilder der letzten 2 s, globale Helligkeitsänderungen zählen nicht
- ✅ `VisionConfig` mit allen Schwellwerten, `VisionPipeline`, `RateMeter`/`DurationStats`, kleiner `Logger` statt `print`
- ✅ Aufzeichnungsformat (Ordner mit PGM-Bildern und `sequence.json`), `SequenceWriter`, `SequenceFrameSource`, `bin/eval_sequences.dart`
- ✅ Benchmark `benchmark/motion_benchmark.dart` (Cloud-Rechner, kein Handy: 720p 1,7 ms, 1080p 2,9 ms pro Bild)
- ✅ Core: 137 Tests grün, Zeilenabdeckung 97,4 %
- ✅ App: Kamera über `CameraService` (Rückkamera, 720p, YUV, ohne Ton, Blitz aus), Verarbeitung in einem eigenen Isolate, Bilder werden verworfen statt gestaut
- ✅ Berechtigungsablauf: erst Erklärung, dann Abfrage; „dauerhaft abgelehnt“ → Knopf zu den Systemeinstellungen, beim Zurückkommen neue Prüfung; „gesperrt“ und Fehler mit Erklärung
- ✅ Lebenszyklus: Kamera wird im Hintergrund freigegeben und beim Zurückkommen neu gestartet; mehrere Bildschirme teilen sich die Kamera
- ✅ Setup-Assistent (Bildschirm 3) mit Kreisschablone, Hinweisen, „Bild ist ruhig“-Anzeige und Aufbauanleitung (auch `docs/SETUP_GUIDE.md`)
- ✅ Messwerte-Bildschirm: Kamera- und Verarbeitungsrate, verworfene Bilder, Verarbeitungszeit, Bewegung mit Verlaufskurve, Speicher, Laufzeit, Regler für Schwellwerte, Protokoll
- ✅ Bildschirm bleibt an während Spiel und Kamera (`wakelock_plus`)
- ✅ Android: Mikrofon- und Speicherrechte des Kamera-Plugins entfernt; CI prüft, dass die APK kein Internet, Mikrofon und keinen Speicher anfordert
- ✅ App: 29 Tests grün (Berechtigungen, Lebenszyklus, Teilen der Kamera, Isolate)
- ⬜ Am Handy prüfen (Tim): Vorschau stabil, mindestens 15 verarbeitete Bilder pro Sekunde im Messwerte-Bildschirm, Speicher nach 10 Minuten nicht gewachsen, Kamera nach Verlassen frei
- ⬜ „Ganze Scheibe sichtbar“ prüft vorerst der Nutzer per Häkchen; nach der Kalibrierung prüft die App, ob der Rand der Scheibe im Bild liegt
- ✅ iPhone-App über die CI gebaut (2026-12-22, Commit 272f25c): Release, unsigniert, 20,3 MB, ab iOS 15; Kamera-Berechtigung nachweislich einkompiliert
- ⬜ iPhone-App auf Tims iPhone installiert (über AltStore)

## M4 Kalibrierung 🟡

- ✅ Core: Homographie per DLT mit Hartley-Normalisierung, Gauß mit Pivotisierung, Ausgleichsrechnung ab 5 Punkten, Inverse, JSON
- ✅ Core: Kalibrierung aus K1–K4 (+ Bull) mit Prüfungen (Reihenfolge, Linie, Determinante, Scheibe im Bild), Bull-Abweichung in mm mit Warnung ab 3 mm, Drahtmodell, Umriss als Polygon
- ✅ Core: Bewegung zählt nach der Kalibrierung nur im Bereich der Scheibe (`VisionPipeline.region`)
- ✅ Tests mit synthetischer Lochkamera: Rekonstruktion besser als 10⁻⁶, mit 0,5 px Rauschen im Mittel 0,42 mm, 95 % unter 0,91 mm (Ausreißer in THESIS_NOTES.md)
- ✅ Core: 154 Tests grün, Zeilenabdeckung 97,5 %
- ✅ Kalibrier-Bildschirm (Bildschirm 4): eingefrorenes Bild aus dem Bildstrom, Punkte antippen oder mit dem Finger setzen, 3-fach-Lupe, Punkte verschiebbar und pixelweise mit Pfeiltasten, Scheibengrafik zeigt den nächsten Punkt, Drahtmodell und Prüfmeldungen, „Neues Bild“, Rückgängig
- ✅ Speicherung als JSON; der Setup-Assistent bietet „Letzte Kalibrierung verwenden?“ mit Drahtmodell über der Vorschau an, wenn die Bildgröße passt
- ✅ Nach der Kalibrierung: Drahtmodell live über der Vorschau, Belichtung und Fokus gesperrt (auch nach dem Zurückkommen aus dem Hintergrund), Hinweis, falls das Handy das nicht kann
- ✅ Kamerabildschirme im Hochformat; Messwerte-Bildschirm zeigt Bildstrom-Größe, Drehung und Belichtungssperre
- ✅ App: 42 Tests grün (kompletter Kalibrierablauf, falsche Reihenfolge, Verschieben mit Lupe, Pfeiltasten, gespeicherte Kalibrierung, Hintergrund)
- ⬜ Am Handy prüfen (Tim): eingefrorenes Bild steht genauso wie die Vorschau; Drahtmodell liegt auf den Drähten (Screenshot für die Arbeit); Bull-Abweichung unter 3 mm; nach dem Bestätigen zeigt der Messwerte-Bildschirm „gesperrt“
- ⬜ Querformat für die Kamerabildschirme (siehe DECISIONS.md)
## M5 Aufnahme, Labeln, Auswertung 🟡

- ✅ Core: Wurf-Automat Stufe 1 (Bewegung → 400 ms ruhig → aufnehmen, „lange Bewegung“ ab 1,5 s)
- ✅ Core: Aufnahmeformat (Sitzung, Aufnahmen, Labels), Ausschnitt um die Scheibe, YUV → RGB nach BT.601, JPEG, Bildfolgen der letzten 2 s
- ✅ Core: Export-ZIP wie in der Spezifikation (`meta.json`, `throws.jsonl`, Bilder, Bildfolgen) plus `session.json`; Lesen des Exports; `bin/eval_sequences.dart` verarbeitet Ordner und Export-ZIPs
- ✅ Core: Auswertung (Feld-, Segment- und Ringgenauigkeit, Verwechslungen, Fehler in mm, Latenz mit 95-%-Wert, CSV); Darts im Spiel speichern ihre Vorhersage
- ✅ App: Aufnahmemodus mit Drahtmodell über der Vorschau, automatische und manuelle Aufnahme, Bildfolge optional, Farbbilder aus den YUV-Ebenen
- ✅ App: Sitzungsliste, Sitzung mit allen Aufnahmen, Labelmodus (Spitze antippen, Lupe beim Verschieben, Feld aus der Kalibrierung, Korrektur, Daneben, Pfeile gezogen, Nichts Neues, Vorher/Nachher)
- ✅ App: Export als ZIP über den Teilen-Dialog nur nach Hinweis auf den Datenschutz; Sitzung löschen
- ✅ App: Auswertungsbildschirm mit CSV-Export (seit M6 mit den Ergebnissen der Erkennung)
- ✅ `ml/scripts/convert_app_export.py`: Export → YOLO (cal1–cal4, tip), Aufteilung pro Sitzung; Python-Tests lesen eine vom Dart-Code geschriebene Testdatei, in der CI frisch erzeugt
- ✅ Messprotokoll für Tim: [EVALUATION.md](EVALUATION.md)
- ✅ Core: 175 Tests grün; App: 54 Tests grün; Python: 4 Tests grün
- ⬜ Am Handy prüfen (Tim): 50 Würfe aufnehmen, labeln und exportieren; die ZIP-Datei mit `bin/eval_sequences.dart` und `convert_app_export.py` lesen (Abnahme)
- ⬜ Farbbilder auf iOS (BGRA-Bildstrom; bisher grau)
## M6 Klassische Wurferkennung 🟡

- ✅ Core: Kameralage aus der Homographie, erwartete Pfeilrichtung für jeden Punkt der Scheibe
- ✅ Core: Differenzbild mit Helligkeitsausgleich, Kantentoleranz und zwei Schwellen; Pfeilsuche mit Modell (Pfeil und wahlweise Schatten), Feinbestimmung der Spitze, Feld, Konfidenz mit Gründen
- ✅ Core: Automat für ganze Aufnahmen: neue Pfeile, zwei auf einmal, Abpraller, verlorene Pfeile, Hand im Bild, vorzeitiges und vollständiges Ziehen, Licht wird nachgeführt
- ✅ Core: „Handy bewegt?“ über Bildausschnitte an den Kalibrierpunkten, auch mitten in einer Aufnahme
- ✅ Core: Testbild-Generator (Scheibe, Pfeile, Schatten, Hand), `bin/eval_synthetic.dart` (16 Aufbauten), Wiederholung der Erkennung auf exportierten Aufnahmen in `bin/eval_sequences.dart`, `benchmark/detection_benchmark.dart`
- ✅ App: Spiel mit Kamera als Eingabe: Vorschau mit Drahtmodell und Spitzen, Status in Worten, unsichere Darts gelb, Korrektur und Nachtragen per Antippen, Rückgängig und Eingabe von Hand jederzeit
- ✅ App: Sprachausgabe (Punkte und Rest, Bust, Leg, Spiel, „Bitte alle Pfeile ziehen“, „Handy bewegt?“), offline mit der Stimme des Handys
- ✅ App: Einstellungen (Sprachausgabe mit Probe, Schwelle für „unsicher“, erweiterte Werte, Datenschutz, Lizenzen), gespeichert
- ✅ App: Entwickleransicht mit Differenzbild, Pfeilachse, Spitze, erwarteter Richtung, Schwellwerten, Zeiten pro Schritt und Zeit vom Einschlag bis zum Ergebnis
- ✅ App: Der Aufnahmemodus speichert zu jeder Aufnahme mit, was die Erkennung sagt; die Auswertung vergleicht mit den Labels
- ✅ Core: 238 Tests grün, Zeilenabdeckung 98,9 %; App: 75 Tests grün, darunter ganze Aufnahmen mit künstlichen Kamerabildern durch die echte Oberfläche; Python: 4 Tests grün
- ✅ SYNTHETISCH: 1441 von 1600 Feldern richtig (90,1 %), kein Pfeil übersehen, 54 % der falschen Felder als unsicher markiert (Startwert 2026, Tabelle in THESIS_NOTES 5.6)
- ⬜ Am Handy prüfen (Tim): ein Leg mit der Kamera spielen; Ergebnis höchstens 1 s nach dem Einschlag; Sprachausgabe; „Handy bewegt?“ erscheint, wenn man das Handy verschiebt
- ⬜ Abnahme mit echten Aufnahmen (mindestens 50 gelabelte Würfe): mindestens 80 % richtige Felder; danach Schwellwerte nachstellen
- ⬜ Kotlin-Teil der Sprachausgabe ist einzeln übersetzt, der Swift-Teil noch nicht (braucht den macOS-Lauf der CI)
## M7 KI-Modell ⬜
## M8 Feinschliff und Veröffentlichung ⬜
