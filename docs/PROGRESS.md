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
- ⬜ CI läuft grün auf GitHub (wartet auf das Repository)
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

## M2 Spiellogik und manuell spielbare App ⬜
## M3 Kamera und Pipeline-Grundgerüst ⬜
## M4 Kalibrierung ⬜
## M5 Aufnahme, Labeln, Auswertung ⬜
## M6 Klassische Wurferkennung ⬜
## M7 KI-Modell ⬜
## M8 Feinschliff und Veröffentlichung ⬜
