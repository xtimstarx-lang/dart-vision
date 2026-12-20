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
