# ml/ – Daten und Training (Python)

Hier liegen die Python-Skripte für die KI-Erkennung (Meilenstein 7). Sie
laufen auf dem Laptop oder in Google Colab, nicht in der App.

| Datei | Zweck |
|---|---|
| `scripts/convert_app_export.py` | Export-ZIPs aus dem Aufnahmemodus der App (M5) → YOLO-Datensatz |
| `tests/` | Tests der Skripte; `fixtures/synthetic_export.zip` ist ein SYNTHETISCHER Export, geschrieben vom Dart-Code der App |

Folgt mit M7: `convert_deepdarts.py`, `make_golden.py`, `evaluate.py`,
`notebooks/train_colab.ipynb`.

## Export der App umwandeln

Nur die Python-Standardbibliothek wird gebraucht (Python 3.10 oder neuer).

```bash
python3 ml/scripts/convert_app_export.py dartvision_export_*.zip --out ml/data/yolo
```

- Pro Sitzung (eine ZIP-Datei) entscheidet `--split auto` fest anhand der
  Sitzungs-ID, ob sie zu `train`, `val` oder `test` gehört (etwa 70/15/15).
  Bei wenigen Sitzungen besser selbst festlegen, z. B. `--split test`.
  Nie einzelne Bilder einer Sitzung auf verschiedene Teile verteilen, sonst
  sind Test- und Trainingsbilder fast gleich.
- Ein Trainingsbild ist das Bild *nach* einer gelabelten Aufnahme. Es enthält
  alle Spitzen seit dem letzten „Pfeile gezogen“, nicht nur die neuen.
  Nach einer ungelabelten Aufnahme ist unklar, was steckt; bis zum nächsten
  „Pfeile gezogen“ werden die Bilder übersprungen. Darum beim Aufnehmen jede
  Aufnahme labeln und das Ziehen mitaufnehmen.
- Klassen: `cal1`–`cal4` (die Kalibrierpunkte K1–K4 der Sitzung) und `tip`.
  Ob sie zu den Punkten des DeepDarts-Datensatzes passen, wird in M7 geprüft.
- Boxen: feste Kantenlänge, Standard 2,5 % der längeren Bildseite (`--box`).

Ausgabe: `images/{train,val,test}/`, `labels/{train,val,test}/`, `data.yaml`
und `manifest.csv` (welche Datei aus welcher Sitzung stammt).

## Tests

```bash
python3 -m unittest discover ml/tests -v
```

Die CI schreibt die Testdatei vorher mit `packages/core/tool/make_export_fixture.dart`
neu, damit Dart-Export und Python-Leser nicht auseinanderlaufen.
