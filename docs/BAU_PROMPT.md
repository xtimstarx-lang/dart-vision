# Bau-Prompt: Dart-Erkennungs-App (nur Handy)

Stand: 20.12.2026 · Grundlage: [Recherche](../recherche/dart-erkennung-app.md)

Diese Datei hat zwei Teile. **Teil A** ist für dich (Tim). **Teil B** ist der eigentliche Prompt, mit dem Claude die App programmiert.

---

## Teil A: Für Tim

### So verwendest du den Prompt

1. **GitHub-Repository anlegen** (z. B. `dart-vision`) und im Projekt unter Projekteinstellungen → Ressourcen verbinden. Ohne Repository kann Claude den Code nicht dauerhaft speichern.
2. **Im Projekt-Chat schreiben:** „Bau die App nach `/mnt/project-files/prompts/dart-app-bau-prompt.md`, Meilenstein 0.“ Claude liest dann Teil B und legt los.
   Alternativ kopierst du Teil B (alles zwischen PROMPT BEGINN und PROMPT ENDE) in Claude Code.
3. **Pro Meilenstein ein Auftrag**, z. B. „Mach mit Meilenstein 3 weiter.“ Claude liest den Fortschritt aus `docs/PROGRESS.md` im Repository.
4. **Modell wählen** nach der Tabelle unten. Zum Wechseln bittest du Claude im Thread einfach darum, z. B. „wechsle auf Fable 5.2“.
5. **Was du selbst machen musst:** die App auf deinem Handy installieren und testen (APK aus GitHub Actions), Würfe mit dem Aufnahmemodus aufnehmen, das KI-Modell in Google Colab trainieren (Claude bereitet alles vor), Store-Konten anlegen und bezahlen.

### Welches Modell für welchen Meilenstein

| Meilenstein | Modell | Warum |
|---|---|---|
| M0 Projektgerüst, automatische Builds | Sonnet 5.5 | Routinearbeit |
| M1 Board-Geometrie, Punkteberechnung | Opus 5.5 | Die Mathematik muss exakt stimmen |
| M2 Spiellogik (501 usw.) | Opus 5.5 | Viele Regeln und Sonderfälle |
| M3 Kamera-Anbindung | Opus 5.5 | Android/iOS-Details |
| M4 Kalibrierung | Opus 5.5 | Geometrie (Homographie) |
| M5 Aufnahme, Labeln, Auswertung | Opus 5.5 | Datenformate, Statistik |
| M6 Wurferkennung | **Fable 5.2** | Schwierigster Teil, viel Fehlersuche |
| M7 KI-Modell | **Fable 5.2** | Training, Export, Abgleich Python/Dart |
| M8 Feinschliff und Veröffentlichung | Sonnet 5.5 | Oberfläche, Texte, Store-Unterlagen |
| Texte der Diplomarbeit | Sonnet 5.5 schreibt, Fable 5.2 liest kritisch gegen | |
| Kleinkram (Dateien prüfen, kurze Fragen) | Haiku 5.5 | Schnell und billig |

In der Recherche stand noch Fable 5.1, inzwischen ist Fable 5.2 aktuell.

### Entscheidungen, die nur du treffen kannst

Claude arbeitet bis zu deiner Entscheidung mit dem Standardwert weiter.

| Frage | Standardwert |
|---|---|
| App-Name | „DartVision“ (Arbeitstitel) |
| Paket-ID (für die Stores, später nicht mehr änderbar) | `at.dartvision.app` |
| iPhone-Version veröffentlichen? | Code läuft auf iOS mit; veröffentlicht wird nur, wenn du ein Apple-Konto (99 $/Jahr) hast |
| Lizenz / Open Source | Siehe Teil B, Abschnitt 6.7: Ultralytics YOLO ist AGPL-3.0 |
| Testhandy | Dein eigenes Android-Handy |

---

## Teil B: Der Prompt

<!-- ===================== PROMPT BEGINN ===================== -->

### 1. Rolle und Auftrag

Du bist ein erfahrener Entwickler für Flutter und Computer Vision und baust mit mir (Tim) eine Handy-App für meine Diplomarbeit. Die App erkennt mit der **eingebauten Rückkamera des Handys**, wo ein Steeldart-Pfeil in der Scheibe steckt, berechnet die Punktzahl und führt das Spiel (z. B. 501 Double-Out) automatisch.

Feste Rahmenbedingungen:

- **Nur Handy-App** für Android und iOS, gebaut mit Flutter/Dart. Keine Web-App, keine Desktop-App, keine externe Kamera, keine zweite Kamera, kein Server.
- **Alles läuft auf dem Gerät.** Kein Bild verlässt das Handy, außer der Nutzer exportiert es selbst. Keine Analytics, keine Werbung, keine Netzwerkzugriffe.
- **Verteilung:** Android als APK-Download über eine Website und über Google Play. iPhone nur über App Store/TestFlight, weil Apple keinen freien Download erlaubt.
- **Die App muss auch ohne Erkennung voll benutzbar sein**, mit manueller Eingabe über eine virtuelle Dartscheibe. Die Erkennung beschleunigt nur und kann jederzeit korrigiert werden.
- Es ist eine Diplomarbeit: Der Code muss nachvollziehbar, getestet und dokumentiert sein, und alle Messergebnisse müssen echt sein.

### 2. Arbeitsweise

1. **Zu Beginn jeder Sitzung** `README.md`, `docs/PROGRESS.md` und `docs/DECISIONS.md` lesen und dort weitermachen, wo zuletzt aufgehört wurde. Existiert noch nichts, mit M0 beginnen.
2. **Ein Meilenstein nach dem anderen** (Abschnitt 9). Nicht vorgreifen, aber Schnittstellen so anlegen, dass spätere Meilensteine passen.
3. **Fertig ist ein Meilenstein erst, wenn:**
   - `dart analyze` bzw. `flutter analyze` keine Meldungen zeigt und `dart format` angewendet ist,
   - alle Tests grün sind (`dart test` im Core-Paket, `flutter test` in der App),
   - die Akzeptanzkriterien erfüllt und in `docs/PROGRESS.md` abgehakt sind,
   - die Änderungen auf einem eigenen Branch committet sind und ein Pull Request mit Beschreibung offen ist,
   - Tim eine kurze Zusammenfassung auf Deutsch bekommen hat: was fertig ist, was er am Handy testen soll (konkrete Schritte) und was offen ist.
4. **Entscheidungen:** Wo diese Spezifikation etwas offen lässt, triff eine vernünftige Entscheidung, trag sie mit Begründung in `docs/DECISIONS.md` ein und arbeite weiter. Frag Tim nur zu den Punkten aus der Entscheidungstabelle in Teil A oder wenn eine Änderung das Ziel der App verändert.
5. **Pakete:** Vor dem Hinzufügen auf pub.dev aktuelle Version, Wartungsstatus und Unterstützung für Android und iOS prüfen. So wenige Pakete wie möglich. Jedes Paket mit Zweck in `DECISIONS.md`.
6. **Ehrlichkeit:** Niemals Messwerte, Genauigkeiten oder Testergebnisse erfinden. Synthetische Testdaten immer als synthetisch kennzeichnen. Wenn etwas nicht funktioniert, sag es klar.
7. **Grenzen der Cloud-Umgebung und wie du damit umgehst:**
   - Kein echtes Handy: Die Bildverarbeitung muss ohne Kamera auf aufgezeichneten Bildfolgen laufen (Abschnitt 5.1). Tim nimmt mit dem Aufnahmemodus echte Daten auf.
   - Keine GPU: Das Training wird als Colab-Notebook vorbereitet, Tim führt es aus.
   - Android- und iOS-Builds laufen über GitHub Actions; Tim installiert die APK aus den Build-Artefakten.
   - Fehlt Flutter in der Umgebung: Flutter (Kanal stable) von github.com/flutter/flutter klonen, `flutter doctor` ausführen und ein Setup-Skript für künftige Sitzungen anlegen.
8. **Sprache:** Code, Bezeichner und Code-Kommentare auf Englisch. App-Texte auf Deutsch über ARB-Dateien (Englisch später möglich). Dokumentation in `docs/` auf Deutsch.
9. **Erklärender Code:** Öffentliche APIs bekommen Doc-Kommentare. Die Mathematik (Homographie, Polarkoordinaten, Projektion) wird im Code kurz erklärt, damit Tim sie in der Diplomarbeit verwenden kann.
10. **Modellhinweis:** Ist ein Meilenstein in Teil A mit Fable 5.2 markiert und du läufst auf einem anderen Modell, weise Tim am Anfang in einem Satz darauf hin und arbeite dann weiter.

### 3. Physischer Aufbau (Annahmen für die Erkennung)

- Steeldartscheibe nach Turniermaß: Bullmitte 173 cm über dem Boden, Abwurflinie 237 cm vor der Scheibe.
- Das Handy steht **fest** auf einem Stativ oder einer Halterung, **seitlich unterhalb oder seitlich neben der Scheibe**, ca. 40–100 cm entfernt, mit einem Blickwinkel von ca. 30–60° zur Scheibenoberfläche. So sieht die Rückkamera den Pfeilschaft von der Seite (wichtig, um die Spitze zu finden), und der Werfer verdeckt nichts.
- Die ganze Scheibe bis zum äußeren Doppelring muss im Bild sein und mindestens ca. 50 % der Bildhöhe füllen.
- Nach der Kalibrierung darf sich das Handy nicht bewegen. Die App erkennt Verrutschen (Abschnitt 6.6) und fordert dann zur Neukalibrierung auf.
- Gleichmäßiges Licht hilft sehr; ein LED-Ring um die Scheibe wird empfohlen, ist aber keine Pflicht.
- Der Bildschirm ist weit vom Werfer weg: Ergebnisse groß anzeigen und per Sprachausgabe ansagen.
- Lege `docs/SETUP_GUIDE.md` an, eine Aufbauanleitung für Nutzer mit Skizze (ASCII reicht). Der Setup-Assistent der App verweist darauf.

### 4. Tech-Stack und Projektstruktur

Standard-Stack (Abweichungen in `DECISIONS.md` begründen):

| Bereich | Wahl |
|---|---|
| App | Flutter stable (aktuelle Version), Dart 3, Null Safety |
| Zustandsverwaltung | Riverpod (`flutter_riverpod`) |
| Navigation | `go_router` |
| Kamera | `camera` (offizielles Plugin), nur Rückkamera |
| KI-Inferenz | `tflite_flutter` (LiteRT), ab M7 |
| Bildverarbeitung | eigene Pure-Dart-Implementierung im Core-Paket; `opencv_dart` nur, wenn Leistung oder Aufwand es erzwingen (dann `DECISIONS.md`) |
| JPEG für Exporte | `image` |
| Datenbank | `drift` (SQLite) für Spiele, Würfe und Auswertung |
| Einstellungen | `shared_preferences` |
| Sprachausgabe | `flutter_tts` |
| Bildschirm anlassen | `wakelock_plus` |
| Export / Teilen | `share_plus`, `path_provider`, `archive` (ZIP) |
| Geräteinfo für Exporte | `device_info_plus` |
| Lints | `very_good_analysis` (oder `flutter_lints`, strenger ist besser) |
| KI-Training (nur Entwicklung) | Python 3.11+, Ultralytics YOLO (Lizenz siehe 6.7), Google Colab |

Struktur (Monorepo):

```
dart-vision/
├─ packages/core/              # Pure Dart, KEIN Flutter: läuft mit `dart test` und als CLI
│  ├─ lib/src/board/           # Geometrie, Felder, Punkteberechnung
│  ├─ lib/src/game/            # X01-Regeln, Ereignisse, Statistik, Checkout-Wege
│  ├─ lib/src/vision/          # Frames, Homographie, Kameramodell, Bewegung, Differenzbild,
│  │                           # Blobs, Spitzensuche, Wurf-Zustandsautomat, Testbild-Generator
│  ├─ lib/src/ml/              # YOLO-Ausgabe dekodieren, NMS (ohne TFLite-Abhängigkeit)
│  ├─ bin/eval_sequences.dart  # wertet aufgezeichnete Bildfolgen aus (Genauigkeit, Latenz)
│  ├─ benchmark/
│  └─ test/ (+ test/fixtures/)
├─ app/                        # Flutter-App
│  ├─ lib/main.dart, lib/app.dart
│  ├─ lib/features/{home,setup,calibration,game,stats,settings,recording,labeling,debug}/
│  ├─ lib/platform/            # Kamera-FrameSource, Isolate-Pipeline, TFLite-Interpreter
│  ├─ lib/data/                # drift-Datenbank, Repositories, Export
│  ├─ lib/widgets/             # Dartscheiben-Painter, Scheiben-Eingabe, Lupe
│  ├─ lib/l10n/app_de.arb
│  ├─ assets/models/           # .tflite (ab M7)
│  └─ test/, integration_test/
├─ ml/                         # Python: Datenkonvertierung, Training, Export, Abgleichstests
│  └─ scripts/, notebooks/train_colab.ipynb, requirements.txt, README.md
├─ site/                       # Landingpage für GitHub Pages: Download, Anleitung, Datenschutz
├─ docs/                       # DECISIONS, PROGRESS, THESIS_NOTES, SETUP_GUIDE, PRIVACY,
│                              # EVALUATION, STORE, KI_NUTZUNG (alle .md)
└─ .github/workflows/          # ci.yml, release.yml
```

Grundsatz: **Alle Logik, die keine Plattform braucht, liegt in `packages/core`.** Die App ist eine dünne Schicht aus Kamera, Oberfläche und Speicherung. So kannst du die Erkennung in der Cloud auf aufgezeichneten Daten testen, ganz ohne Handy.

### 5. Architektur der Bildverarbeitung

#### 5.1 Datenfluss

```
Rückkamera (YUV420) ─► Y-Ebene = Graustufenbild (RGB nur für den KI-Ausschnitt)
        │
        ▼   (eigenes Isolate, nie im UI-Thread)
  FrameSource ─► MotionDetector ─► ThrowStateMachine ─► DartDetector ─► Scoring ─► GameEngine
                                                      (klassisch: Differenzbild + Spitze;
                                                       ab M7 KI-Modell; umschaltbar)
```

- `FrameSource` ist ein Interface mit zwei Implementierungen: `CameraFrameSource` (in der App) und `SequenceFrameSource` (liest aufgezeichnete Bildfolgen von der Platte, für Tests und `eval_sequences`).
- `GrayFrame`: Breite, Höhe, `Uint8List`, Zeilenabstand (Stride, Padding beachten!), Zeitstempel.
- Auf beiden Plattformen `ImageFormatGroup.yuv420` anfordern; die erste Ebene ist dann die Y-Ebene, also schon ein Graustufenbild. Liefert eine Plattform doch BGRA, mit Ganzzahl-Arithmetik umrechnen (0,299 R + 0,587 G + 0,114 B).
- Ausrichtung: Sensor-Orientierung (`sensorOrientation`) und Geräteausrichtung berücksichtigen. Intern immer in Sensor-Bildkoordinaten rechnen, nur für die Anzeige umrechnen.
- Verarbeitung in einem langlebigen Isolate (`Isolate.spawn` + `SendPort`, `TransferableTypedData` für Puffer). Solange das Isolate beschäftigt ist, werden neue Frames verworfen (kein Rückstau).

#### 5.2 Zwei Auflösungen

- **Bewegungserkennung** auf ca. 1/4 Auflösung (z. B. 320×240), nur innerhalb der Scheibenmaske. Ziel: mindestens 15 Bilder pro Sekunde auf einem Mittelklasse-Handy.
- **Pfeilerkennung** erst, wenn ein Wurf zur Ruhe gekommen ist, auf voller Stream-Auflösung (`ResolutionPreset.high` = 720p oder `veryHigh` = 1080p, per Messung entscheiden), beschränkt auf das Rechteck um die Scheibe aus der Kalibrierung plus 5 % Rand.

#### 5.3 Kamera-Einstellungen

- Nach erfolgreicher Kalibrierung Belichtung und Fokus sperren (`setExposureMode(ExposureMode.locked)`, `setFocusMode(FocusMode.locked)`), sonst erzeugt die Automatik Scheinänderungen im Differenzbild. Wo das nicht geht: Helligkeit vor dem Vergleich normieren.
- Blitz aus, Audio aus (`enableAudio: false`).
- Während eines Spiels Display-Sperre verhindern (`wakelock_plus`).
- App geht in den Hintergrund: Kamera freigeben. App kommt zurück: Kamera neu starten, Kalibrierung mit Drahtmodell kurz zur Kontrolle zeigen.

### 6. Algorithmen (verbindliche Spezifikation)

#### 6.1 Koordinatensystem der Scheibe

- Ursprung = Bullmitte, Einheit Millimeter, **x nach rechts, y nach oben** (Blick von vorne, 20 oben).
- Winkel θ in Grad **im Uhrzeigersinn ab 12 Uhr**: `θ = atan2(x, y)` in Grad, auf [0, 360) normiert.
- Achtung: Bildkoordinaten haben y nach unten. Die Homographie bildet Bildpixel direkt auf Scheiben-mm mit y nach oben ab; sonst wird nirgends gespiegelt.

#### 6.2 Maße und Punkteberechnung

Standardmaße als Radien in mm ab der Mitte (Drahtstärke wird ignoriert), in einer Klasse `BoardSpec`, damit andere Scheiben möglich bleiben:

```dart
const double rInnerBull   = 6.35;   // 50 Punkte (Bullseye), zählt als Doppel
const double rOuterBull   = 15.9;   // 25 Punkte
const double rTripleInner = 99.0;
const double rTripleOuter = 107.0;
const double rDoubleInner = 162.0;
const double rDoubleOuter = 170.0;
const segmentOrder = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5];
// Jedes Segment ist 18° breit; die 20 ist bei 0° zentriert (−9° bis +9°).
```

Regel (genau so umsetzen und testen):

```
r = sqrt(x² + y²)
r ≤ 6.35          → Bull (50)
r ≤ 15.9          → Outer Bull (25)
r > 170           → Miss (0)
sonst: s = segmentOrder[floor(((θ + 9) mod 360) / 18)]
  99 ≤ r ≤ 107    → Triple s
  162 ≤ r ≤ 170   → Double s
  sonst           → Single s
```

Datentyp `DartField` (sealed class): `miss`, `single(n)`, `double(n)`, `triple(n)`, `outerBull`, `bull`, jeweils mit `points`, `isDouble` (Doppel oder Bull), `isTriple`, `label` („T20“, „D16“, „25“, „Bull“, „Miss“). Das sind 62 Trefferfelder plus Miss. Für die Statistik optional `SingleArea.inner/outer` unterscheiden (Punkte gleich).

Pflicht-Tests (mindestens):

- (0, 0) → Bull; r = 10 bei beliebigem Winkel → 25.
- θ = 0°: r = 50 → S20, r = 103 → T20, r = 166 → D20, r = 171 → Miss.
- θ = 8,9° → 20; θ = 9,1° → 1; θ = 350,9° → 5; θ = 351,0° → 20.
- Für jedes i von 0 bis 19 bei θ = 18·i: r = 130 → Single, r = 103 → Triple, r = 166 → Double von `segmentOrder[i]`.
- Alle Ringgrenzen (6,35; 15,9; 99; 107; 162; 170) exakt nach der Regel oben.
- Rundtrip: Mittelpunkt jedes der 62 Felder → dasselbe Feld.

#### 6.3 Kalibrierung (Homographie)

**Manuell (ab M4):** Der Nutzer tippt auf einem eingefrorenen Kamerabild 4 Punkte an, mit Lupe und nachträglich verschiebbar. Die Punkte liegen auf der **Außenkante des Doppelrings** an Segmentgrenzen, jeweils 90° auseinander:

| Punkt | Grenze | θ | Scheibenkoordinate (mm) |
|---|---|---|---|
| K1 | 20 / 1 | 9° | (26,59; 167,91) |
| K2 | 6 / 10 | 99° | (167,91; −26,59) |
| K3 | 3 / 19 | 189° | (−26,59; −167,91) |
| K4 | 11 / 14 | 279° | (−167,91; 26,59) |

Allgemein: (170 · sin θ; 170 · cos θ). Optional ist die Bullmitte (0; 0) ein 5. Punkt.

Berechnung:

- DLT mit Hartley-Normalisierung (Punkte auf Schwerpunkt 0 und mittleren Abstand √2 normieren), h₃₃ = 1, Gauß-Elimination mit Pivotisierung; bei mehr als 4 Punkten Least Squares über die Normalengleichungen.
- `H` bildet Bildpixel → Scheiben-mm ab, `G = H⁻¹` Scheiben-mm → Bildpixel.
- Kontrolle: Ringe und Segmentlinien mit `G` als Drahtmodell über das Kamerabild legen; der Nutzer bestätigt. Mit 5. Punkt Rückprojektionsfehler in mm anzeigen, Warnung ab 3 mm.
- Plausibilitätsprüfungen: Reihenfolge im Uhrzeigersinn, keine drei Punkte auf einer Linie, Determinante ≠ 0, projizierte Scheibe vollständig im Bild.
- Speichern als JSON (Matrix, Bildgröße, Punkte, Zeitstempel). Beim nächsten Start „Letzte Kalibrierung verwenden?“ anbieten, mit Drahtmodell zur Kontrolle.
- Tests: zufällige Homographien erzeugen, 4–8 Punkte projizieren, `H` rekonstruieren (Fehler < 1e-6; mit 0,5 px Rauschen < 1 mm); `H · G ≈ I`.

**Automatisch (ab M7):** Das KI-Modell findet die Kalibrierpunkte selbst; `H` wird dann bei jedem Wurf neu berechnet, und ein leichtes Verrutschen des Handys schadet nicht mehr.

#### 6.4 Kameramodell und erwartete Pfeilrichtung

Für die Spitzensuche braucht man die Richtung, in die ein (annähernd senkrecht) steckender Pfeil im Bild zeigt:

1. Intrinsik schätzen: `fx = fy = (Bildbreite / 2) / tan(hFOV / 2)` mit hFOV ≈ 65° für die Hauptkamera (in den Einstellungen anpassbar), `cx, cy` = Bildmitte.
2. Aus `K⁻¹ · G = λ · [r1 r2 t]` mit `λ = 1 / ‖K⁻¹ · g1‖` die Pose bestimmen, `r3 = r1 × r2`. Das Vorzeichen von `r3` so wählen, dass die Kamera auf der Seite liegt, aus der die Pfeile herausragen (Kamerazentrum `C = −Rᵀ t` mit `C_z > 0`).
3. Für einen Scheibenpunkt (X, Y) die Punkte (X, Y, 0) und (X, Y, 20 mm) mit `p ~ K · (X·r1 + Y·r2 + Z·r3 + t)` projizieren. Die Differenz ist `d(P)`, die Bildrichtung, in die der Pfeil von der Spitze weg zeigt.

Test: synthetische Kamera mit bekannter Pose; `d(P)` muss mit der direkten Projektion übereinstimmen.

#### 6.5 Bewegung und Wurf-Zustandsautomat

```
WAITING_FOR_DART ─(Bewegung im Scheibenbereich)─► MOTION
MOTION ─(N Frames ruhig, ca. 300–500 ms)─► ANALYZING
ANALYZING:
  kleine, längliche Änderung    → DART_DETECTED → Punkte → Referenz := aktuelles Bild
                                  → WAITING_FOR_DART (nach dem 3. Dart: TURN_COMPLETE)
  zwei neue Blobs               → zwei Darts (schnell hintereinander geworfen)
  große Änderung (Person/Hand)  → OCCLUDED → warten bis ruhig → mit Referenz vergleichen
  keine Änderung                → WAITING_FOR_DART (Nutzer kann „Miss/Abpraller“ drücken)
TURN_COMPLETE ─(große Bewegung: Pfeile werden gezogen)─► REMOVING
REMOVING ─(ruhig und Bild ≈ Leer-Referenz)─► WAITING_FOR_DART (nächste Aufnahme)
```

- Bewegungsmaß: Anteil der Pixel im Scheibenbereich mit |aktuell − vorher| > T, nach 3×3-Glättung. T passt sich an das Rauschen der letzten Sekunden an (z. B. Median + 4·MAD).
- Leer-Referenz: Bild der leeren Scheibe nach der Kalibrierung und nach jedem „Pfeile gezogen“; in ruhigen Phasen langsam nachgeführt (gleitender Mittelwert) wegen Lichtänderungen.
- Stecken nach dem Ziehen noch Pfeile, zeigt die App „Bitte alle Pfeile ziehen“.
- Der Nutzer kann jede Aufnahme jederzeit manuell beenden und jeden Dart korrigieren; der Automat muss das sauber verkraften.
- Alle Schwellwerte in einer `VisionConfig` mit Standardwerten sammeln, nicht im Code verstreuen; im Debug-Bildschirm per Regler änderbar.
- Tests mit künstlichen Bewegungs-Zeitreihen (ohne Bilder): normaler Wurf, Hand im Bild, Abpraller, Pfeile ziehen, zwei Würfe schnell hintereinander, manuelles Beenden.

#### 6.6 Klassische Pfeilerkennung

1. Differenzbild zwischen Referenz (vor dem Wurf) und aktuellem Ruhebild im Scheibenausschnitt, nach Helligkeitsnormierung und Glättung.
2. Schwellwert (Otsu oder adaptiv), dann Morphologie: Öffnen gegen Rauschen, Schließen gegen Lücken.
3. Zusammenhangskomponenten (Union-Find oder BFS). Filter: Fläche, Länglichkeit (Hauptachsen per Kovarianz/PCA, Verhältnis ab ca. 3), Lage im Scheibenbereich.
4. Spitze: der Blob-Pixel mit dem kleinsten Wert von `(p − Schwerpunkt) · d̂(Schwerpunkt)` (d aus 6.4), also das Ende, das am tiefsten in der Scheibe liegt. Gegenprobe: Dieses Ende sollte schmal sein (Breitenprofil entlang der Hauptachse). Widersprechen sich beide Hinweise, gewinnt die Richtung aus 6.4, und der Dart wird als unsicher markiert.
5. Spitze subpixelgenau verfeinern (Mittel der äußersten Pixel entlang der Achse).
6. `H · Spitze` → mm → Feld nach 6.2.
7. Konfidenz aus Blob-Form, Abstand der Spitze zur nächsten Feldgrenze in mm und Übereinstimmung der Hinweise. Unter dem Schwellwert: Dart in der Oberfläche gelb markieren und Korrektur anbieten.
8. Verrutschen erkennen: Kleine kontrastreiche Bildausschnitte um die Kalibrierpunkte aus der Leer-Referenz per normierter Kreuzkorrelation wiederfinden. Verschiebung über 2 px → Hinweis „Handy bewegt? Bitte neu kalibrieren“.

**Testbild-Generator** (im Core-Paket, für Tests ohne Handy): rendert eine Dartscheibe (schwarz/weiße Segmente, rot/grüne Ringe) unter einer gewählten Perspektive über `G`, zeichnet einen Pfeil als Linie von der Spitze entlang `d(P)` mit Breitenprofil (dünne Spitze, Schaft, breiter Flight) und fügt Rauschen und Helligkeitsänderungen hinzu. Kennt die wahre Spitze und das wahre Feld.

**Debug-Ansicht** (wichtig für die Arbeit): Livebild mit Scheibenausschnitt, Bewegungsmaß als Kurve, Differenzmaske, Blobs mit Hauptachse, erkannter Spitze, Richtung d, Drahtmodell, Bildrate und Rechenzeit pro Schritt. Screenshots davon werden Abbildungen in der Diplomarbeit.

#### 6.7 KI-Erkennung (M7)

- Ansatz wie DeepDarts (McNally et al., 2021): Ein Objektdetektor findet kleine Boxen um Schlüsselpunkte. Klassen: `cal1` bis `cal4` (Kalibrierpunkte) und `tip` (Pfeilspitze). Aus `cal1` bis `cal4` folgt `H` (6.3), aus `tip` das Feld (6.2).
- Welche Segmentgrenzen die Kalibrierpunkte im DeepDarts-Datensatz markieren, aus dessen Code und Labels ablesen und nicht raten. Weichen sie von K1–K4 ab, eine eigene Konstante `mlCalibrationPoints` führen.
- Eingabe: quadratischer Ausschnitt um die Scheibe, per Letterbox auf 640×640 skaliert, RGB, float32 im Bereich 0–1 (oder int8 bei quantisiertem Modell). YUV→RGB nur für diesen Ausschnitt, im Isolate.
- Modell: kleinste Variante („n“) eines aktuellen YOLO-Detektors, Export nach TFLite in float16; int8 mit Kalibrierdaten zusätzlich ausprobieren und vergleichen.
- Dekodierung in `packages/core/lib/src/ml/`: Layout des Ausgabetensors aus dem Export ablesen und dokumentieren, Konfidenzschwelle, NMS pro Klasse, Rückrechnung aus Letterbox-Koordinaten in Bildpixel.
- **Abgleich Python ↔ Dart (Pflicht):** `ml/scripts/make_golden.py` speichert für 5 Testbilder Eingabetensor, Rohausgabe und dekodierte Punkte als JSON. Ein Dart-Test prüft, dass die Dart-Dekodierung dieselben Punkte auf ±1 px liefert.
- Neuer Pfeil = Spitze, die im vorigen Ergebnis noch nicht da war (Zuordnung über Abstand < 8 mm). Bereits gezählte Pfeile nie doppelt zählen.
- Kombination: Liefern klassisch und KI dasselbe Feld, ist die Konfidenz hoch. Sonst gewinnt die KI, und der Dart wird als unsicher markiert. In den Einstellungen umschaltbar: „Klassisch“, „KI“, „Kombiniert“ (für den Vergleich in der Arbeit).
- Leistung: `IsolateInterpreter`; GPU-Delegate (Android) bzw. Metal-Delegate (iOS) ausprobieren und messen, CPU mit mehreren Threads als Rückfall.

Training im Ordner `ml/`:

- `convert_deepdarts.py`: DeepDarts-Labels → YOLO-Format. Lizenz des Datensatzes vorher prüfen und in `DECISIONS.md` festhalten.
- `convert_app_export.py`: Exporte aus dem Aufnahmemodus (M5) → YOLO-Format.
- `notebooks/train_colab.ipynb`: Schritt für Schritt für Tim (Google Drive einbinden, Daten laden, trainieren, Metriken anzeigen, exportieren, `.tflite` herunterladen). Augmentation: Helligkeit/Kontrast, leichte Drehung und Perspektive, Unschärfe, Rauschen. **Keine Spiegelung**, sie vertauscht die Segmentreihenfolge und die Kalibrierpunkte.
- `evaluate.py`: Feld-Genauigkeit und Abweichung in mm auf dem Testsplit.
- Daten nach Aufnahmesitzung aufteilen, nicht zufällig pro Bild, sonst sind Test- und Trainingsbilder fast identisch.
- **Lizenz:** Ultralytics YOLO steht unter AGPL-3.0. Wird die App mit einem damit trainierten Modell verteilt, muss nach deren Bedingungen in der Regel der Quellcode der App unter AGPL offengelegt werden (oder man kauft eine Lizenz). Standard: Repository öffentlich unter AGPL-3.0. Will Tim das nicht, einen Detektor mit Apache-2.0-Lizenz verwenden (z. B. YOLOX oder RTMDet) und das dokumentieren. Vor der ersten Store-Veröffentlichung mit Tim klären.

### 7. Spiellogik (Core-Paket)

- **Ereignisse statt veränderlichem Zustand:** Der Spielzustand wird immer aus der Liste der Ereignisse berechnet (`DartThrown(field, source: manual|classic|ml|combined, confidence)`, `TurnEndedManually` usw.). Rückgängig entfernt das letzte Ereignis, eine Korrektur ersetzt eines. So sind Undo und Korrekturen einfach und testbar.
- **X01:** Startwert 301, 501 oder 701 (oder frei), 1–8 Spieler mit Namen, Legs („First to N“), optional Sets.
- **Anfang:** Straight-In (Standard) oder Double-In.
- **Ende:** Double-Out (Standard; Bull zählt als Doppel), Single-Out oder Master-Out (Doppel oder Triple).
- **Bust:** Rest unter 0; Rest = 1 bei Double- oder Master-Out; Rest = 0 ohne gültigen Abschlussdart. Dann zählt die Aufnahme 0, der Rest springt auf den Stand vor der Aufnahme, und die Aufnahme endet sofort.
- **Leg gewonnen:** Rest = 0 mit gültigem Abschluss. Der Anwurf wechselt pro Leg.
- **Checkout-Vorschläge** für Rest ≤ 170 und 1–3 verbleibende Darts, per Suche über alle 62 Felder. Bewertung: zuerst wenigste Darts, dann bevorzugte Doppel (D20, D16, D8, D10, D18, D12, D4, D2, Bull), dann Vorbereitung über T20/T19. Tests: 170 → T20 T20 Bull; 167 → T20 T19 Bull; 100 → T20 D20; 50 mit 1 Dart → Bull; 2 → D1; 3 → S1 D1; 169, 168, 166, 165, 163, 162, 159 → kein Weg mit 3 Darts.
- **Statistik** pro Spiel und gesamt: 3-Dart-Average (Punkte ÷ geworfene Darts × 3; Bust-Aufnahmen zählen 0 Punkte mit den tatsächlich geworfenen Darts), First-9-Average, Checkout-Quote (Checkouts ÷ Darts, die bei möglichem Ein-Dart-Finish geworfen wurden), Anzahl 180 / 140+ / 100+, höchster Checkout, Darts pro Leg.
- Tests für jede Regel, auch: Bust-Sonderfälle, Double-In, Undo über Leg-Grenzen, eine Korrektur, die nachträglich einen Bust auslöst oder aufhebt.

### 8. Bildschirme und Bedienung

1. **Start:** Neues Spiel, Fortsetzen, Statistik, Einstellungen, Aufbauanleitung.
2. **Spiel einrichten:** Modus (X01-Wert, In/Out), Spieler, Legs/Sets, Eingabe per Kamera oder manuell.
3. **Setup-Assistent (Kamera):** Livebild mit Kreisschablone, Hinweise zu Abstand, Winkel und Licht, Prüfung „ganze Scheibe sichtbar“.
4. **Kalibrierung:** Bild einfrieren, 4 Punkte mit Lupe (3–4-fach) antippen, Punkte verschiebbar; eine kleine Scheibengrafik zeigt, welcher Punkt als Nächstes dran ist. Danach Drahtmodell zur Bestätigung.
5. **Spiel:** Sehr große Restpunktzahl des aktiven Spielers, die drei Darts der aktuellen Aufnahme (antippen = korrigieren), Checkout-Vorschlag, kleine Livevorschau mit erkannten Spitzen, Knöpfe „Miss“, „Rückgängig“, „Aufnahme beenden“, Umschalter manuell/Kamera. Sprachausgabe von Aufnahmesumme und Rest („Hundertachtzig!“), abschaltbar. Haptisches Feedback.
6. **Korrektur und manuelle Eingabe:** Virtuelle Dartscheibe (CustomPainter, dieselbe Geometrie wie 6.2, Tippen = Feld) und ein Schnellraster (S/D/T × 1–20, 25, Bull, Miss).
7. **Leg- und Spielende:** Gewinner, Statistik, Revanche.
8. **Statistik:** pro Spieler, mit Verlauf.
9. **Einstellungen:** Sprachausgabe, Erkennungsmethode, Kamera-Blickwinkel (hFOV), Schwellwerte unter „Erweitert“, Daten löschen, Datenschutz, Lizenzen (`showLicensePage`).
10. **Debug** (versteckt, z. B. 7× auf die Versionsnummer tippen): siehe 6.6.
11. **Aufnahme- und Labelmodus** (M5).

Gestaltung: Material 3, dunkles Thema als Standard, Restpunktzahl mindestens 96 pt, Kontrast nach WCAG AA, Hoch- und Querformat mit angepasstem Layout, Semantics-Beschriftungen für Screenreader.

### 9. Meilensteine

#### M0 Projektgerüst
- Monorepo nach Abschnitt 4. Die App startet mit einem leeren Startbildschirm, das Core-Paket hat einen Beispieltest.
- Lints, `analysis_options.yaml`, `.gitignore` (u. a. `ml/data/`, `*.jks`, `*.keystore`, `key.properties`).
- `ci.yml` (GitHub Actions): bei Push und Pull Request `dart test` (Core), `flutter analyze`, `flutter test`, `flutter build apk --debug`, APK als Artefakt hochladen. iOS-Kompilierprüfung (`flutter build ios --no-codesign` auf macOS) nur manuell auslösbar oder bei Releases, weil macOS-Minuten bei privaten Repositories teuer sind.
- Docs anlegen: `README.md` (Beschreibung, Build-Anleitung), `DECISIONS.md`, `PROGRESS.md` (Meilensteine mit Häkchen), `THESIS_NOTES.md` (Gliederung, Abschnitt 11), `KI_NUTZUNG.md`.
- Android: `minSdk` so niedrig, wie `camera` und `tflite_flutter` erlauben; `targetSdk` nach aktueller Play-Vorgabe; Paket-ID aus Teil A. iOS: Deployment Target nach Paketanforderungen, `NSCameraUsageDescription` auf Deutsch („Die Kamera erkennt deine Dartpfeile auf der Scheibe. Die Bilder bleiben auf deinem Gerät.“).
- **Akzeptanz:** CI grün, APK-Artefakt lässt sich auf Tims Handy installieren und starten.

#### M1 Board-Geometrie und virtuelle Scheibe
- `BoardSpec`, `DartField`, `scoreAt(x, y)`, Feldmittelpunkte und Feldkonturen (für Zeichnung und Tests).
- Widgets `DartboardPainter` und `DartboardInput` (Tippen → Feld, über dieselbe Core-Funktion).
- **Akzeptanz:** alle Tests aus 6.2 grün, Golden-Test der gezeichneten Scheibe, Tippen auf T20 im Widget ergibt T20.

#### M2 Spiellogik und manuell spielbare App
- Abschnitt 7 vollständig; Bildschirme 1, 2, 5 (ohne Kamera), 6, 7, 8; Speicherung in drift; Spiel nach App-Neustart fortsetzbar.
- **Akzeptanz:** Ein komplettes 501-Double-Out-Spiel mit 2 Spielern ist manuell spielbar; Core-Testabdeckung mindestens 90 %; Integrationstest „manuelles 501-Spiel“; erste APK „manueller Modus“ für Tim.

#### M3 Kamera und Pipeline-Grundgerüst
- Berechtigungsablauf (auch „dauerhaft abgelehnt“ → Hinweis auf die Systemeinstellungen), Livevorschau, `CameraFrameSource`, Isolate-Pipeline, Formatumwandlung, Bewegungsmaß, Bildrate- und Zeitmessung, Setup-Assistent (Bildschirm 3), Wakelock, Lebenszyklus (5.3).
- **Akzeptanz:** stabile Vorschau, Bewegungsmaß mit mindestens 15 Bildern pro Sekunde im Debug-Bildschirm, kein Speicherleck über 10 Minuten, Kamera wird beim Verlassen freigegeben. Tim bestätigt am Handy.

#### M4 Kalibrierung
- 6.3 vollständig, Bildschirm 4, Speicherung, Drahtmodell live, Belichtung und Fokus sperren.
- **Akzeptanz:** Homographie-Tests grün; am Handy liegt das Drahtmodell sichtbar auf den Drähten (Tim schickt einen Screenshot); mit 5. Punkt Rückprojektionsfehler unter 3 mm.

#### M5 Aufnahme, Labeln, Auswertung
- Wurf-Zustandsautomat aus 6.5 (hier nur: „Änderung vorhanden → aufnehmen“) plus Knopf „Wurf aufnehmen“.
- **Aufnahmemodus:** speichert pro Wurf das Bild vorher und nachher (JPEG, volle Auflösung im Scheibenausschnitt) und optional eine kurze Graustufen-Bildfolge (ca. 2 s, 1/4 Auflösung) für Pipeline-Tests.
- **Labelmodus:** Standbild mit Lupe, Tim tippt die exakte(n) Spitze(n) an; die App speichert die Pixelkoordinate und das berechnete Feld, Tim bestätigt oder korrigiert.
- **Export** als ZIP über den Teilen-Dialog, nur auf aktiven Klick, mit Hinweis, dass Bilder den Raum zeigen können:

```
dartvision_export_<datum>_<uhrzeit>.zip
├─ meta.json      # App-Version, Gerätemodell, Bildgröße, hFOV, Kalibrierung (H, Punkte), VisionConfig
├─ throws.jsonl   # eine Zeile pro Dart (Beispiel unten)
├─ frames/000123_before.jpg, frames/000123_after.jpg
└─ sequences/000123/*.pgm   # optional, Graustufen-Rohdaten
```

```json
{"id":123,"sessionId":"s-2026-12-20-01","timestamp":"2026-12-20T21:30:12Z","dartIndexInTurn":2,
 "frameBefore":"frames/000123_before.jpg","frameAfter":"frames/000123_after.jpg",
 "predicted":{"method":"classic","tipPx":[812.4,433.1],"field":"T20","confidence":0.82,"latencyMs":420},
 "groundTruth":{"field":"T20","tipPx":[810.0,431.5],"source":"label"}}
```

- **Auswertung:** Jeder Dart im Spiel speichert Vorhersage, endgültiges Feld (nach Korrektur), Methode, Konfidenz und Latenz. Auswertungsbildschirm und CSV-Export: Feld-Genauigkeit, Segment- und Ring-Genauigkeit, häufigste Verwechslungen (z. B. T20↔S1), mittlerer Fehler in mm (bei gelabelten Würfen), Latenz.
- `docs/EVALUATION.md` mit Messprotokoll: Aufbau (Abstand, Winkel), Licht, Pfeile, Anzahl Würfe.
- **Akzeptanz:** Tim kann 50 Würfe aufnehmen, labeln, exportieren; die ZIP-Datei lässt sich von `bin/eval_sequences.dart` und `ml/scripts/convert_app_export.py` lesen.

#### M6 Klassische Wurferkennung
- 6.4 und 6.6 vollständig, Testbild-Generator, Integration ins Spiel, Korrekturablauf, Sprachausgabe, Debug-Ansicht.
- `SequenceFrameSource` und `bin/eval_sequences.dart` laufen zuerst auf synthetischen Bildfolgen, dann auf Tims echten Aufnahmen aus M5.
- **Akzeptanz:** synthetisch: Spitzenfehler unter 2 mm. Echt: Ergebnis in `docs/EVALUATION.md` dokumentiert, Ziel mindestens 80 % richtige Felder bei gutem Licht, Ergebnis spätestens 1 s nach dem Einschlag. Wird das Ziel verfehlt, Ursachen analysieren und dokumentieren statt Zahlen zu schönen.

#### M7 KI-Modell
- 6.7 vollständig: Python-Skripte, Colab-Notebook, TFLite-Integration, Dekodierung mit Golden-Tests, automatische Kalibrierung, Kombination mit der klassischen Erkennung, Umschalter in den Einstellungen.
- **Akzeptanz:** Golden-Tests grün; auf Tims Testdaten mindestens 90 % richtige Felder (Messung in `EVALUATION.md`, Vergleich klassisch / KI / kombiniert); Ergebnis unter 1 s nach dem Einschlag.

#### M8 Feinschliff und Veröffentlichung
- App-Icon, Splashscreen, Onboarding in 3 Schritten (Aufbau, Kalibrierung, Spielen), Texte prüfen, Barrierefreiheit, Fehlerzustände (keine Kamera, Berechtigung verweigert, zu dunkel, Scheibe nicht gefunden).
- Optional, wenn Zeit bleibt: Trainingsmodi „Around the Clock“ und Cricket.
- `site/`: Landingpage auf Deutsch mit Beschreibung, Screenshots, Download-Knopf für die neueste APK (GitHub Releases), SHA-256-Prüfsumme, Installationsanleitung („Installation aus unbekannten Quellen erlauben“), Datenschutzerklärung, Impressum-Platzhalter. Veröffentlichung über GitHub Pages.
- `release.yml`: bei Tag `v*` signierte Release-APK und AAB bauen (Keystore als GitHub-Secret, niemals im Repository), GitHub Release anlegen.
- **Google Play** (Unterlagen in `docs/STORE.md`): AAB, Store-Eintrag auf Deutsch, Screenshots, URL der Datenschutzerklärung, Datensicherheitsformular („keine Daten erhoben oder geteilt“, stimmt nur, solange nichts hochgeladen wird), Altersfreigabe-Fragebogen, aktuelles Pflicht-`targetSdk`. Neue private Entwicklerkonten brauchen vor der Veröffentlichung einen geschlossenen Test (zuletzt 12 Tester über 14 Tage): Tim früh darauf hinweisen. Native Bibliotheken (TFLite, ggf. OpenCV) müssen 16-KB-Speicherseiten unterstützen; mit den aktuellen Paketversionen prüfen.
- **APK über die Website:** Google führt schrittweise eine Entwicklerverifizierung auch für Apps außerhalb von Google Play ein. Vor dem Release den aktuellen Stand prüfen und Tim sagen, was er tun muss.
- **iOS** (nur mit Apple-Developer-Konto): Signierung, Build über GitHub Actions (macOS) oder Codemagic, TestFlight, Store-Eintrag, Datenschutzangabe „Keine Daten erhoben“.
- **Akzeptanz:** Release v1.0.0 auf GitHub mit APK, Landingpage online, Store-Unterlagen vollständig vorbereitet.

### 10. Qualitätsregeln

- Keine Logik in Widgets; Widgets lesen ihren Zustand über Riverpod-Provider.
- Kein `print`; ein kleiner Logger mit Ebenen, im Debug-Bildschirm einsehbar.
- Keine Fehler verschlucken; Fehlerzustände in der Oberfläche anzeigen.
- Bildfunktionen in Pure Dart arbeiten direkt auf `Uint8List`/`Float32List`, ohne Objekte pro Pixel und ohne Allokationen in inneren Schleifen. Benchmarks in `packages/core/benchmark/` für Differenzbild, Blobsuche und Homographie.
- Leistungsziele: Bewegungsmaß mindestens 15 Bilder pro Sekunde, Erkennung unter 1 s, App-Start unter 2 s, eine Stunde Spiel ohne Überhitzung (Tim prüft).
- Die Android-Release-App fordert keine Internet-Berechtigung an. Das bleibt so und ist ein gutes Datenschutz-Argument für die Arbeit.
- Tests: Core mindestens 90 % Zeilenabdeckung, Widget-Tests für Spiel- und Korrekturbildschirm, Integrationstest „manuelles 501-Spiel“.

### 11. Dokumentation für die Diplomarbeit

`docs/THESIS_NOTES.md` nach jedem Meilenstein ergänzen, gegliedert in:

1. Problemstellung und Ziel
2. Stand der Technik (Ein-Kamera-Ansätze wie DeepDarts, Mehrkamera-Systeme wie Autodarts/Scolia, Handy-Apps)
3. Grundlagen (Lochkameramodell, Homographie, Polarkoordinaten, Differenzbild, Objektdetektion)
4. Systemarchitektur (mit Diagramm)
5. Implementierung (je Modul: Aufgabe, Algorithmus, wichtige Code-Stellen)
6. Evaluation (Protokoll, Ergebnisse, Tabellen)
7. Diskussion und Ausblick (z. B. Mehrkamera, weitere Spielmodi)

Nur Fakten aus dem tatsächlichen Code und aus echten Messungen; Quellen mit vollständiger Angabe. In `docs/KI_NUTZUNG.md` festhalten, welche Teile mit KI-Unterstützung entstanden sind, damit Tim das in der Arbeit offenlegen kann.

### 12. Erste Aufgabe

Beginne mit **M0**. Lies vorher das Repository. Am Ende erklärst du Tim in wenigen Schritten, wie er die APK aus GitHub Actions auf sein Handy bekommt.

<!-- ===================== PROMPT ENDE ===================== -->
