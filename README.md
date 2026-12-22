# DartVision

Handy-App für Android und iOS, die mit der eingebauten Rückkamera erkennt, wo ein Steeldart-Pfeil in der Scheibe steckt, die Punkte berechnet und das Spiel (z. B. 501 Double-Out) automatisch zählt. Entsteht im Rahmen einer Diplomarbeit.

Die vollständige Spezifikation steht in [docs/BAU_PROMPT.md](docs/BAU_PROMPT.md), der Fortschritt in [docs/PROGRESS.md](docs/PROGRESS.md).

## Aufbau des Repositorys

| Ordner | Inhalt |
|---|---|
| `packages/core/` | Pure-Dart-Paket ohne Flutter: Scheibengeometrie, Punkteberechnung, X01-Spielregeln, Checkout-Wege, Statistik, Kalibrierung und Wurferkennung. Läuft mit `dart test` und als Kommandozeilenwerkzeug. |
| `app/` | Flutter-App (Android, iOS): Kamera, Oberfläche, Speicherung. |
| `ml/` | Python-Skripte: Export der App in einen YOLO-Datensatz umwandeln (M5), ab Meilenstein 7 Training und Colab-Notebook. Siehe [ml/README.md](ml/README.md). |
| `site/` | (ab Meilenstein 8) Landingpage mit APK-Download. |
| `docs/` | Entscheidungen, Fortschritt, Notizen für die Diplomarbeit. |
| `tool/` | Hilfsskripte: `setup_cloud.sh` (Umgebung einrichten), `check_coverage.sh` (Core-Tests mit Abdeckung). |

Im Core-Paket außerdem: `dart run bin/eval_sequences.dart <Ordner|Export.zip>` (wertet aufgezeichnete Bildfolgen oder einen Export des Aufnahmemodus aus, auch mit der aktuellen Wurferkennung), `dart run bin/eval_synthetic.dart 100 2026` (Wurferkennung auf künstlichen Bildern) und die Rechenzeiten in `benchmark/`. Wie Aufnahmen für die Arbeit entstehen, steht in [docs/EVALUATION.md](docs/EVALUATION.md).

## App auf das Handy bringen (Android)

1. Auf GitHub im Repository auf **Actions** gehen und den neuesten grünen Lauf von **CI** öffnen.
2. Unten bei **Artifacts** `DartVision-APK` herunterladen und entpacken.
3. Die Datei `app-release.apk` aufs Handy kopieren (oder direkt am Handy herunterladen) und öffnen.
4. Beim ersten Mal fragt Android, ob Installationen aus dieser Quelle erlaubt sind: zulassen.

Bis Meilenstein 8 signiert jeder Bau mit einem eigenen Testschlüssel. Eine neuere Version lässt sich deshalb erst installieren, wenn die alte gelöscht ist, und dabei gehen Spiele, Kalibrierung und Aufnahmen verloren. Aufnahmen also vorher exportieren.

## App auf das iPhone bringen (Windows-PC, ohne Entwicklerkonto)

Die iPhone-App entsteht nur auf Wunsch, weil macOS-Zeit bei GitHub teuer ist: **Actions → CI → Run workflow**, Haken bei „iPhone-App statt der APK bauen“. Sie ist nicht signiert; das übernimmt AltStore mit einer kostenlosen Apple-ID.

1. [AltStore nach der offiziellen Anleitung einrichten](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows) (iTunes, AltServer, AltStore auf dem iPhone). Am iPhone danach der Apple-ID vertrauen und den Entwicklermodus einschalten.
2. Am iPhone den Lauf auf GitHub öffnen, unten `DartVision-iPhone` laden und die ZIP in „Dateien“ antippen.
3. `DartVision.ipa` über „Teilen“ mit AltStore öffnen. AltServer muss dabei am PC laufen, iPhone und PC im selben WLAN oder per Kabel verbunden.

Mit einer kostenlosen Apple-ID läuft die App 7 Tage und muss dann in AltStore erneuert werden; höchstens 3 solche Apps passen gleichzeitig auf ein iPhone.

## Entwickeln

Voraussetzung: Flutter 3.50.3 (stable). In einer frischen Linux-Umgebung richtet `tool/setup_cloud.sh` alles ein.

```bash
# Core-Paket
cd packages/core
dart pub get
dart test

# App
cd app
flutter pub get
flutter analyze
flutter test
flutter run            # mit angeschlossenem Handy
```

Bei jedem Push und Pull Request prüft GitHub Actions Formatierung, Analyse und Tests und baut eine APK (siehe `.github/workflows/ci.yml`).

## Datenschutz

Alles läuft auf dem Gerät. Die App braucht keinen Server und schickt keine Bilder oder Daten ins Internet. Bilder aus dem Aufnahmemodus verlassen das Handy nur, wenn man sie selbst über „Exportieren“ und den Teilen-Dialog weitergibt; vorher weist die App darauf hin, dass die Bilder auch den Raum zeigen können.
