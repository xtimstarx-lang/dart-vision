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

