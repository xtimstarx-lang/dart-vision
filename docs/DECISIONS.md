# Entscheidungen

Jede Entscheidung, die die Spezifikation (BAU_PROMPT.md) offenlässt oder abweichend trifft, steht hier mit Begründung. Neueste unten.

## 2026-12-20 · Flutter 3.50.3 und `material_ui`

Flutter 3.50 liefert Material als eigenes Paket `material_ui` aus; `flutter create` verwendet es standardmäßig, und `go_router` hängt ebenfalls davon ab. Die App importiert deshalb `package:material_ui/material_ui.dart` statt `package:flutter/material.dart`, damit nicht zwei verschiedene Material-Bibliotheken im Spiel sind. Die Flutter-Version ist in CI und `tool/setup_cloud.sh` fest auf 3.50.3 gesetzt, damit Golden-Tests überall gleich rendern.

## 2026-12-20 · Lints

`lints`/`flutter_lints` plus strenge Analyzer-Optionen (`strict-casts`, `strict-inference`, `strict-raw-types`) und einige zusätzliche Regeln, statt `very_good_analysis`. Grund: eine Abhängigkeit weniger, trotzdem streng. Das Core-Paket verlangt zusätzlich Doc-Kommentare für alle öffentlichen APIs (`public_member_api_docs`), weil es die Grundlage der Diplomarbeit ist.

## 2026-12-20 · Paket-ID und Name (Platzhalter)

Arbeitstitel „DartVision“, Android `applicationId` und iOS-Bundle-ID `at.dartvision.app`. Der Kotlin-Namespace bleibt `at.dartvision.dartvision_app` (wie von `flutter create` erzeugt), weil er nur intern ist. Tim kann Name und ID bis zur ersten Store-Veröffentlichung noch ändern.

## 2026-12-20 · Datentyp `DartField` und `BoardRegion`

`DartField` ist eine sealed class mit 62 Trefferfeldern plus Miss; inneres und äußeres Single sind dasselbe Feld (gleiche Punkte). Die feinere geometrische Unterscheidung steckt in `BoardRegion` (inner/outer single, Ringe, Bulls, Miss), die `Dartboard.hitAt` zusätzlich liefert. So bleibt die Spiellogik einfach, und die Statistik kann trotzdem nach Bereichen auswerten.

## 2026-12-20 · Zielpunkt für Singles

`Dartboard.centerOf(SingleField)` liefert die Mitte des äußeren Single-Bereichs, weil dieser die größere Fläche hat (Radien 107–162 mm gegenüber 15,9–99 mm, Fläche ∝ r₂² − r₁²: 14 795 gegenüber 9 548). Gebraucht für Marker und Tests.

## 2026-12-20 · Release-APK mit Debug-Schlüssel in der CI

Die CI baut `flutter build apk --release`, signiert mit dem Debug-Schlüssel (Vorgabe von `flutter create`). Eine Release-APK ist kleiner und schneller als eine Debug-APK, was später für die Kamera wichtig ist. Für den Store kommt in Meilenstein 8 ein eigener Schlüssel als GitHub-Secret dazu.

## 2026-12-20 · Generierte Übersetzungsdateien nicht im Repository

`lib/l10n/app_localizations*.dart` erzeugt Flutter bei `flutter pub get` aus `app_de.arb` neu. Sie stehen deshalb in `.gitignore` und sind von Formatierungs- und Analyseprüfung ausgenommen.

## 2026-12-20 · Spiele als JSON-Dateien statt drift (M2)

Die Spezifikation sieht `drift` (SQLite) vor. Ein Spiel ist aber vollständig durch Einstellungen plus Ereignisliste beschrieben, und der Zustand wird ohnehin daraus berechnet. Deshalb speichert `MatchRepository` jedes Spiel als eine JSON-Datei im App-Dokumentenordner, nach jedem Dart, über eine temporäre Datei und Umbenennen (kein halb geschriebenes Spiel nach einem Absturz). Vorteile: keine Codegenerierung, keine Migrationen, Dateien sind lesbar und lassen sich leicht exportieren. Die Statistik über alle Spiele rechnet beim Öffnen alles neu; bei einigen hundert Spielen ist das schnell genug. Sobald in M5 Bilder, Labels und Auswertungen dazukommen und Abfragen nötig werden, wird `drift` erneut geprüft; die Repository-Schnittstelle bleibt dann gleich.

## 2026-12-20 · Aufnahmeende als eigenes Ereignis (M2)

Jede Aufnahme endet mit einem `TurnEnded`-Ereignis, auch wenn sie nach drei Darts, durch Bust oder Checkout automatisch endet (`auto: true`). Dadurch bleiben die Grenzen der Aufnahmen erhalten, wenn ein früherer Dart korrigiert wird: Aus einem Bust wird z. B. ein normaler Wurf, ohne dass die Darts des nächsten Spielers plötzlich dem falschen Spieler zugerechnet werden. Darts, die nach einer Korrektur hinter einem Bust oder Checkout derselben Aufnahme liegen, werden als ungültig markiert und durchgestrichen angezeigt. Rückgängig entfernt ein automatisches Aufnahmeende zusammen mit dem Dart davor.

## 2026-12-20 · Vorzeitig beendete Aufnahme zählt drei Darts (M2)

„Aufnahme beenden“ nach einem oder zwei Darts zählt die fehlenden Darts als geworfen (Fehlwürfe). So bleibt der 3-Dart-Average vergleichbar, wenn jemand einen Dart nicht einträgt. Ausnahme: Bust und Checkout zählen nur die tatsächlich geworfenen Darts, wie in der Spezifikation verlangt.

## 2026-12-20 · Double-In und Bust (M2)

Wird in der Aufnahme, in der ein Spieler mit dem Doppel eröffnet hat, überworfen, gilt auch die Eröffnung als nicht geschehen. Das entspricht der üblichen Regel „die ganze Aufnahme zählt nicht“.

## 2026-12-20 · Bewertung der Checkout-Wege (M2)

Die Spezifikation verlangt: wenigste Darts, dann bevorzugtes Doppel, dann Vorbereitung über T20/T19. Streng in dieser Reihenfolge ergab das ungewöhnliche Wege, z. B. 141 → T17 Bull D20 statt T20 T19 D12, weil D20 vor allem anderen gewinnt. Jetzt zählt nach der Dartanzahl eine Summe: 2 × Rang des Abschlussfelds plus Rang jedes Vorbereitungsdarts (T20…T16 vor Singles, Singles vor kleinen Triples, Bull nur als letzter Ausweg). Bei Gleichstand entscheiden die Vorbereitungsdarts, dann das Abschlussfeld. Alle Tests der Spezifikation bleiben grün; ein zusätzlicher Test prüft 12 Werte, bei denen sich die üblichen Checkout-Tabellen einig sind (u. a. 141, 132, 90, 80, 61, 41, 9).

## 2026-12-20 · Revanche mit gedrehter Reihenfolge (M2)

„Revanche“ startet ein neues Spiel mit denselben Einstellungen; der bisher zweite Spieler beginnt. Sonst hätte bei zwei Spielern immer derselbe den Anwurf im ersten Leg.

## 2026-12-20 · Integrationstest als Widget-Test (M2)

Der verlangte Integrationstest „manuelles 501-Spiel“ läuft als Widget-Test durch die komplette App (Start → Einrichten → Spiel → Spielende → Statistik), mit einem Speicher im Arbeitsspeicher statt Dateien. Er braucht kein Handy und läuft deshalb bei jedem Push in der CI. Tests auf dem echten Gerät (`integration_test`) folgen ab M3, weil die Kamera ohne Gerät nicht testbar ist.

## 2026-12-21 · Kamera-Pakete (M3)

- `camera` 0.12.2 (offizielles Plugin, Android über CameraX, iOS über AVFoundation): Vorschau und Bildstrom.
- `permission_handler` 13.1.1: Kamerarecht abfragen, „dauerhaft abgelehnt“ erkennen und die Systemeinstellungen öffnen. Das Kamera-Plugin allein kann auf Android „dauerhaft abgelehnt“ nicht von „abgelehnt“ unterscheiden.
- `wakelock_plus` 1.8.2: Bildschirm bleibt an, solange Spiel oder Kamera laufen.

Alle drei sind gepflegt (pub.dev-Punkte 150–160 von 160) und unterstützen Android und iOS. Flutter 3.50 baut iOS standardmäßig mit dem Swift Package Manager; `permission_handler` schaltet die Kamera-Abfrage dann selbst frei, weil `NSCameraUsageDescription` in `Info.plist` steht. Eine Podfile-Anpassung ist nicht nötig.

## 2026-12-21 · 720p-Bildstrom und Bewegung auf 1/4 Auflösung (M3)

Die Kamera liefert `ResolutionPreset.high` (720p) im YUV-Format; die Y-Ebene ist bereits das Graustufenbild. Die Bewegung wird auf etwa 320 Pixel Breite gemessen (Faktor 4 bei 720p). Ob 1080p die Pfeilerkennung verbessert, wird in M6 gemessen; der Benchmark zeigt, dass auch 1080p für die Bewegung schnell genug wäre.

## 2026-12-21 · Schwelle des Bewegungsmaßes (M3)

Die Spezifikation nennt „Median + 4·MAD“. Wörtlich auf die Beträge der Differenzen angewandt, liegt die Schwelle bei starkem Rauschen nur bei etwa 2,3 σ; rechnerisch gelten dann rund 2 % der Pixel als bewegt, obwohl sich nichts bewegt. Ein synthetischer Test mit starkem Rauschen (σ = 40) meldete tatsächlich Bewegung. Umgesetzt ist deshalb: Median m der vorzeichenbehafteten Differenzen, MAD = Median von |d − m|, σ ≈ 1,4826 · MAD, Schwelle T = max(6, 4 · σ), bewegt ist ein Pixel bei |d − m| > T. Das Abziehen von m hat einen zweiten Vorteil: Wird das ganze Bild heller oder dunkler (Belichtungsautomatik, Wolke), zählt das nicht als Bewegung. T wird über die ruhigen Bilder der letzten 2 s gemittelt (Median), damit ein Wurf die Schwelle nicht selbst anhebt.

## 2026-12-21 · Bilder verwerfen statt stauen (M3)

Ist das Verarbeitungs-Isolate noch beschäftigt, wird ein neues Kamerabild sofort verworfen. Eine Warteschlange würde nur dafür sorgen, dass die Ergebnisse immer älter werden. Die Zahl der verworfenen Bilder steht im Messwerte-Bildschirm. Das Kamerabild wird genau einmal kopiert (als `TransferableTypedData`), und zwar nur, wenn es auch verarbeitet wird.

## 2026-12-21 · Aufzeichnungsformat für Bildfolgen (M3)

Ein Ordner mit einer PGM-Datei (Graustufen, „P5“) pro Bild und einer `sequence.json` mit Dateinamen, Zeitstempeln und Metadaten. PGM ist trivial zu lesen und zu schreiben (kein zusätzliches Paket), und Python (Pillow, OpenCV) öffnet es direkt. Der Aufnahmemodus in M5 schreibt dieses Format, `bin/eval_sequences.dart` und die Tests lesen es.

## 2026-12-21 · „Ganze Scheibe sichtbar“ vorerst per Häkchen (M3)

Eine automatische Prüfung braucht die Lage der Scheibe im Bild, die erst die Kalibrierung (M4) liefert. Bis dahin bestätigt der Nutzer im Setup-Assistenten, dass die Scheibe zwischen den beiden Kreisen der Schablone liegt. Die Kreise stehen für 50 % und 92 % der kürzeren Bildseite.

## 2026-12-21 · Berechtigungen der Android-App (M3)

Das Kamera-Plugin (CameraX) meldet für Videoaufnahmen auch Mikrofon- und Speicherrechte an. DartVision braucht beides nicht; die Rechte werden im Manifest mit `tools:node="remove"` entfernt. Die CI prüft nach jedem Build mit `aapt2`, dass die Release-APK weder Internet noch Mikrofon noch Speicher anfordert.

## 2026-12-21 · Kamerabildschirme im Hochformat (M4)

Bildschirme mit Kamera (Setup-Assistent, Kalibrierung, Messwerte) halten das Handy im Hochformat (`OrientationLock`, gezählt wie die Bildschirmsperre). Dann ist die Drehung zwischen Kamerabild und Bildschirm fest, und Antippen, Lupe und Drahtmodell müssen nicht der Geräteausrichtung folgen. Die Spezifikation verlangt Hoch- und Querformat; für die übrigen Bildschirme gilt das weiter. Querformat für die Kamerabildschirme kommt, sobald die Umrechnung auf echten Handys geprüft ist (spätestens M8). Die Kalibrierung selbst hängt nicht davon ab: Sie rechnet in Sensorkoordinaten, und eine Drehung ändert weder Abstände noch den Umlaufsinn der Punkte.

## 2026-12-21 · Drehung zwischen Bildstrom und Bildschirm (M4)

Android liefert die Bilder in Sensor-Ausrichtung (Querformat, `sensorOrientation` meist 90°); das Kamera-Plugin für iOS dreht den Bildstrom dagegen auf die Geräteausrichtung. Regel (`DisplayRotation.portrait`): Ist das Bild breiter als hoch, wird es um `sensorOrientation` im Uhrzeigersinn gedreht; ist es schon hochkant, gar nicht. Das muss auf beiden Plattformen am Gerät bestätigt werden: Der Messwerte-Bildschirm zeigt Bildgröße und Drehung, und das eingefrorene Bild der Kalibrierung muss genauso aussehen wie die Vorschau. Das Drahtmodell über der Vorschau setzt außerdem voraus, dass Vorschau und Bildstrom denselben Bildausschnitt haben (beide 16:9 bei `ResolutionPreset.high`).

## 2026-12-21 · Kalibrieren auf einem Bild aus dem Bildstrom (M4)

Eingefroren wird das nächste Bild des Graustufen-Bildstroms in voller Auflösung, kein Foto über `takePicture`. Ein Foto hätte eine andere Auflösung und oft einen anderen Ausschnitt; die Punkte müssten umgerechnet werden. Nachteil: Das Bild ist grau. Für das Antippen der Drähte reicht das. Ein „Neues Bild“ behält die Punkte, solange die Bildgröße gleich bleibt, damit man nach einem kurzen Wackeln nicht neu anfangen muss.

## 2026-12-21 · Bullpunkt als Kontrolle, Genauigkeitstest (M4)

Mit fünf Punkten würde eine Ausgleichsrechnung den Fehler auf alle Punkte verteilen und dadurch verstecken. Deshalb wird die Bull-Abweichung mit der Homographie aus nur den vier Randpunkten gemessen; die endgültige Matrix nutzt danach alle fünf Punkte. Der Genauigkeitstest „0,5 px Rauschen < 1 mm“ prüft den mittleren Fehler je Kalibrierung und das 95-%-Quantil über alle Prüfpunkte; die Ausreißer (größter Wert 2,7 mm bei flachem Blick aus fast 1 m) stehen in THESIS_NOTES.md.

## 2026-12-21 · Was nach der Kalibrierung gilt (M4)

Bewegung zählt nur noch im Bereich der ganzen Scheibe mit Zahlenring (r = 225 mm), damit ein ankommender Pfeil schon vor dem Einschlag gesehen wird. Belichtung und Fokus werden gesperrt; wo das Handy das nicht kann, steht das im Setup-Assistenten, und die Bewegungsmessung gleicht Helligkeitsänderungen über den Median der Differenzen aus. Wer neu kalibriert, verlässt zuerst die alte Kalibrierung (Sperre aufgehoben), damit sich die Kamera auf das aktuelle Licht einstellt. Wird die neue nicht bestätigt, bietet der Assistent die gespeicherte wieder an.

## 2026-12-21 · Pakete für Aufnahme und Export (M5)

- `archive` 4.7.1 (Core): ZIP-Export und das Lesen von Exporten in `bin/eval_sequences.dart`. Reines Dart, pub.dev 150/160.
- `image` 4.13.1 (Core): JPEG-Kodierung der Vorher/Nachher-Bilder, reines Dart, 160/160. In der App nur als Test-Abhängigkeit, um die erzeugten JPEGs zu prüfen (ist ohnehin schon über das Core-Paket dabei).
- `share_plus` 13.3.1 (App): der Teilen-Dialog des Systems für ZIP und CSV, Flutter Favorite, 140/160.
- `device_info_plus` 13.3.0 (App): Gerätemodell für `meta.json`, 150/160.

Alle vier stehen so in der Paket-Tabelle der Spezifikation. Keines meldet eine Android-Berechtigung an (Manifeste geprüft); die CI-Prüfung mit `aapt2` bleibt.

## 2026-12-21 · Aufnahmeformat (M5)

- Bilder: der Ausschnitt um die ganze Scheibe mit Zahlenring (r = 225 mm, umschließendes Rechteck plus 5 % Rand) in der vollen Auflösung des Bildstroms (720p), JPEG Qualität 90. Fotos über `takePicture` hätten eine andere Auflösung und einen anderen Ausschnitt als die Kalibrierung.
- Alle Pixelkoordinaten (Spitzen, Kalibrierung) beziehen sich auf das ganze Kamerabild in Sensor-Ausrichtung; der Ausschnitt steht als `crop` [x, y, Breite, Höhe] in `session.json` und `throws.jsonl`. So bleibt die Kalibrierung ohne Umrechnung gültig.
- Neben den Dateien aus der Spezifikation enthält der Export `session.json` mit allen Aufnahmen und Labels (auch „Pfeile gezogen“ und „Nichts Neues“). `throws.jsonl` hat eine Zeile pro gelabeltem Dart, zusätzlich `tipMm` (Spitze auf der Scheibe), `fieldCorrected` und `dartIndexInTurn` (beginnt nach „Pfeile gezogen“ neu); ungelabelte Aufnahmen stehen mit `groundTruth: null` darin.
- Farbe: aus den YUV-Ebenen nach BT.601 (volle Bandbreite, wie JPEG) in Festkomma. Liefert die Kamera BGRA (iOS), sind die Bilder vorerst grau; das reicht zum Labeln. Das JPEG-Modul von `image` liest auch bei einkanaligen Bildern R, G und B und färbt Graubilder dadurch rot; Graubilder werden deshalb dreikanalig geschrieben (gefunden durch einen App-Test).
- Bildfolgen optional (Schalter „Bildfolge mitspeichern“): die verkleinerten, ungeglätteten Graubilder der letzten 2 s als PGM, Format wie in M3.

## 2026-12-21 · Wurf-Automat, Stufe 1 (M5)

Der Automat kennt nur „Bewegung → wieder ruhig“: 400 ms ohne Bewegung beenden eine Bewegung, länger als 1,5 s heißt „lange Bewegung“ (Hand, Pfeile ziehen) und wird markiert, aber trotzdem aufgenommen. Das Vorher-Bild einer Aufnahme ist das Nachher-Bild der vorigen, so fehlt zwischen zwei Würfen nichts. Aufnahmen werden nacheinander gespeichert (Warteschlange), damit ein schneller zweiter Wurf nicht verloren geht. Der Knopf „Wurf jetzt aufnehmen“ nimmt ohne Bewegung auf. Wer den Bildschirm verlässt, beendet die Sitzung; Gespeichertes bleibt.

## 2026-12-21 · Labeln (M5)

Bis zu drei Pfeile pro Aufnahme; die Spitze wird auf dem Nachher-Bild angetippt (Lupe beim Verschieben), das Feld folgt aus der Kalibrierung der Sitzung und kann korrigiert werden (`fieldCorrected`). „Daneben“ ist ein Pfeil ohne Spitze im Bild. „Pfeile gezogen“ und „Nichts Neues“ speichern eine Aufnahme ohne neue Pfeile. Das schwache Drahtmodell über dem Bild hilft beim Prüfen. Für das KI-Training muss bekannt sein, welche Pfeile auf einem Bild stecken; das ergibt sich aus allen Labels seit dem letzten „Pfeile gezogen“. Deshalb jede Aufnahme labeln und das Ziehen mitaufnehmen (steht in EVALUATION.md).

## 2026-12-21 · Export nur auf Klick (M5)

Export erst nach einem Hinweis, dass die Bilder auch den Raum oder Personen zeigen können; die ZIP-Datei entsteht im temporären Ordner der App (vor jedem Export geleert) und geht an den Teilen-Dialog. Die App selbst lädt nichts hoch. Die Auswertung (Feld-, Segment- und Ringgenauigkeit, Verwechslungen, Fehler in mm, Latenz) rechnet über alle gelabelten Aufnahmen mit Vorhersage und alle erkannten Darts aus Spielen; vor M6 gibt es noch keine Vorhersagen, der Bildschirm sagt das.

## 2026-12-21 · Umwandlung für das KI-Training (M5)

`ml/scripts/convert_app_export.py` braucht nur die Python-Standardbibliothek. Klassen `cal1`–`cal4` (K1–K4 der Sitzung) und `tip`, Boxen mit fester Kantenlänge (2,5 % der längeren Bildseite), Aufteilung in train/val/test pro Sitzung (fest aus der Sitzungs-ID oder per `--split`). Ob K1–K4 zu den Kalibrierpunkten von DeepDarts passen, wird in M7 geprüft. Die Python-Tests lesen eine SYNTHETISCHE Export-Datei, die der Dart-Code schreibt (`packages/core/tool/make_export_fixture.dart`); die CI erzeugt sie bei jedem Lauf neu.

## 2026-12-22 · Pfeilspitze über ein Modell statt über das äußerste Pixel (M6)

Die Spezifikation nimmt als Spitze das Ende der geänderten Fläche, das entlang der erwarteten Pfeilrichtung d am tiefsten in der Scheibe liegt. Mit Schatten geht das schief: Der Schatten beginnt ebenfalls an der Spitze und läuft bei einer Lampe über der Scheibe und einem Handy darunter genau in die Gegenrichtung, das „tiefste“ Pixel ist dann das Ende des Schattens. Stattdessen wird ein einfaches Modell angepasst: ein Pfeil ab dem Punkt T in einer Richtung nahe d(T), wahlweise mit einer Schattenlinie, die im selben T beginnt. Es gewinnt das Modell, das die meisten geänderten Pixel erklärt; ein Schatten muss mindestens 14 mm zusätzlich erklären, damit er angenommen wird. Die Gegenprobe aus der Spezifikation (das Ende muss schmal sein) steckt in der Bewertung: Pixel, die neben der Spitze zu breit sind, zählen negativ.

Die Mindest-Länglichkeit steht auf 2 statt „ca. 3“: Flights sind breit, künstliche Pfeile liegen nach Herausrechnen der Perspektive bei 2,5 bis 4,5.

## 2026-12-22 · Konfidenz und gelbe Markierung (M6)

Die Konfidenz ist die Wahrscheinlichkeit, dass die Spitze auf dieser Seite des nächsten Drahts liegt (Normalverteilung, σ = 1,5 mm, größer bei verdeckter Spitze oder flachem Schatten), mal Abschlägen für unpassende Form und Lücken. Die Schwelle für „unsicher“ steht auf 70 %: Auf künstlichen Bildern (Startwerte 11 und 12, 1920 Würfe) sind damit etwa 16 % der Darts gelb, und darunter sind rund 59 % der falschen Felder. Bei 60 % wären nur 35 % der Fehler markiert, bei 80 % wären 23 % aller Darts gelb. Gegenprobe mit Startwert 2026: 14,6 % gelb, 54 % der Fehler markiert. In den Einstellungen verstellbar; mit Tims Aufnahmen wird der Wert überprüft. Ein gelber Dart zählt trotzdem sofort; Antippen bestätigt oder ändert ihn.

## 2026-12-22 · „Scheibe ist leer“ bestätigt der Spieler (M6)

Die App kann nicht wissen, ob beim Start schon Pfeile stecken. Deshalb beginnt die Erkennung erst nach dem Knopf „Scheibe ist leer“. Danach erkennt sie das Ziehen selbst: Sieht die Scheibe wieder aus wie leer, ist die Aufnahme beendet, auch nach einem oder zwei Darts (mit Hinweis und „Rückgängig“). Nach dem dritten Dart oder einem Bust zählen neue Pfeile erst, wenn alle gezogen sind. Abpraller zählt die App nicht von selbst als Fehlwurf, weil sie sie nicht von einer Bewegung ohne Wurf unterscheiden kann; der Spieler tippt „Daneben“.

## 2026-12-22 · Verdeckte Scheibe und bewegtes Handy (M6)

Ändert sich mehr als 15 % des Bereichs oder eine zusammenhängende Fläche über 9000 mm² (Pfeil mit Schatten: höchstens etwa 3500 mm²), steht jemand davor; die App wartet und schaut jede Sekunde neu. Nach jeder Bewegung vergleicht sie außerdem Bildausschnitte um die Kalibrierpunkte (normierte Kreuzkorrelation, Median der Verschiebungen). Ab 2 px kommt „Handy bewegt? Bitte neu kalibrieren.“ Rutscht das Handy so weit, dass die Ausschnitte nicht wiedergefunden werden, sieht das aus wie eine verdeckte Scheibe; dauert das 8 s, kommt derselbe Hinweis und verschwindet wieder, falls es doch nur eine Person war.

## 2026-12-22 · Verarbeitung läuft beim Pausieren weiter (M6)

Geht die App in den Hintergrund, wird die Kamera freigegeben, das Isolate mit Referenzbildern und Pfeilzahl bleibt aber bestehen, solange die Erkennung läuft. Sonst müsste man nach jedem Anruf alle Pfeile ziehen und neu anfangen. Eine neue Kalibrierung beendet die Erkennung, weil die Referenz dann nicht mehr passt.

## 2026-12-22 · Sprachausgabe über einen eigenen Kanal (M6)

Vorgesehen war `flutter_tts`. Version 4.2.5 ist gepflegt, unterstützt auf iOS aber nur CocoaPods, nicht den Swift Package Manager, mit dem dieses Projekt baut; Flutter warnt, dass daraus ein Fehler wird. Gebraucht werden nur „sprechen“ und „anhalten“. Das sind rund 80 Zeilen Kotlin (`Speech.kt`, `TextToSpeech`) und 25 Zeilen Swift (`AVSpeechSynthesizer`) hinter dem Kanal `at.dartvision/speech`. Auf Android wird eine auf dem Handy gespeicherte deutsche Stimme bevorzugt, die App braucht weiterhin kein Internet. Kann das Handy kein Deutsch sprechen, läuft das Spiel stumm weiter. Im Android-Manifest steht nur eine `<queries>`-Angabe, keine Berechtigung.

## 2026-12-22 · Einstellungen (M6)

Gespeichert in `settings.json`: Sprachausgabe, letzte Eingabeart, Schwellwerte. Von den Schwellwerten werden nur geänderte gespeichert, damit bessere Standardwerte einer neuen Version ankommen. Die Regler im Messwerte-Bildschirm ändern jetzt dieselben Werte. Der Blickwinkel der Kamera (Standard 65° entlang der langen Bildseite) ist einstellbar, weil die Kamera-Schnittstelle ihn nicht liefert; er bestimmt nur die erwartete Pfeilrichtung, nicht die Lage der Felder.

## 2026-12-22 · Vorerst 720p (M6)

Mit 1080p wäre die Spitze feiner aufgelöst, die Rechenzeit pro Wurf stiege aber auf mehr als das Doppelte. Entschieden wird das mit echten Aufnahmen und der gemessenen Zeit auf Tims Handy (Messwerte-Bildschirm, „Vom Einschlag bis zum Ergebnis“; Ziel höchstens 1 s).

## 2026-12-22 · Synthetische Auswertung mit eigenem Startwert (M6)

Die Schwellwerte wurden an künstlichen Würfen mit Startwert 5 eingestellt; dort waren am Ende 97,2 % der Felder richtig (622 von 640). Mit einem frischen Startwert sind es deutlich weniger (siehe THESIS_NOTES 5.6). In die Arbeit gehören nur Zahlen mit einem Startwert, der nicht zum Einstellen benutzt wurde, und auch die sind als SYNTHETISCH zu kennzeichnen.

## 2026-12-22 · Übersetzt wird gegen Android API 37 (M0)

Der erste Bau auf GitHub brach ab: `permission_handler_android` 14.2.1 verlangt `compileSdk` 37, Flutter 3.50.3 gibt 36 vor. Die App setzt den Wert deshalb selbst auf 37. Welche Handys die App ausführen können (`minSdk` 24) und welches Verhalten Android ihr gegenüber zeigt (`targetSdk` 36), ändert sich dadurch nicht.

## 2026-12-22 · Gebaut wird mit Java 21 (M0)

Der zweite Bau auf GitHub brach in der Lint-Prüfung des Kamera-Plugins ab (`NoSuchMethodError: List.removeLast`). Diese Methode gibt es erst ab Java 21, die CI nutzte Java 17. Statt Lint abzuschalten, läuft Gradle jetzt mit Java 21. Der App-Code wird weiterhin für Java 17 übersetzt (`compileOptions`, `jvmTarget`).

## 2026-12-22 · iPhone-Tests zuerst über AltStore (M0)

Tim testet auf einem iPhone und hat einen Windows-PC. Für die ersten Tests baut die CI eine unsignierte IPA, die AltStore mit einer kostenlosen Apple-ID signiert (Tims Entscheidung). Nachteil: Die App muss alle 7 Tage erneuert werden. Für TestFlight und den App Store ist später das bezahlte Entwicklerkonto nötig.
