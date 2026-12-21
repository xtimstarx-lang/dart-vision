"""Tests for convert_app_export.py.

The fixture synthetic_export.zip is written by the Dart code of the app
(packages/core/tool/make_export_fixture.dart), so these tests also check
that Python reads exactly the format the app exports. It is SYNTHETIC:
gray frames with white dots, no photos.

Run from the repository root:  python3 -m unittest discover ml/tests
"""

import io
import json
import sys
import tempfile
import unittest
import zipfile
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "scripts"))

import convert_app_export as conv  # noqa: E402

FIXTURE = HERE / "fixtures" / "synthetic_export.zip"

# The SYNTHETIC board: centre (160, 90) in a 320 x 180 frame, 0.45 px/mm.
T20 = (160.0, 90 - 0.45 * 103)
S3 = (160.0, 90 + 0.45 * 130)


def read_labels(path: Path) -> list[list[float]]:
    return [
        [float(v) for v in line.split()]
        for line in path.read_text().splitlines()
        if line.strip()
    ]


class ConvertFixtureTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.out = Path(self.tmp.name) / "yolo"

    def tearDown(self):
        self.tmp.cleanup()

    def run_main(self, *args):
        stdout, stderr = io.StringIO(), io.StringIO()
        with redirect_stdout(stdout), redirect_stderr(stderr):
            code = conv.main([str(a) for a in args])
        return code, stdout.getvalue(), stderr.getvalue()

    def test_fixture_becomes_yolo_dataset(self):
        code, out, err = self.run_main(FIXTURE, "--out", self.out, "--split", "val")
        self.assertEqual(code, 0, err)
        self.assertIn("4 Bilder", out)

        images = sorted((self.out / "images" / "val").glob("*.jpg"))
        # Captures 1-3 and 6; 4 is not labelled, 5 follows it (state unknown).
        self.assertEqual(
            [p.stem for p in images],
            [f"s-2026-12-21-01_00000{i}" for i in (1, 2, 3, 6)],
        )
        for p in images:
            self.assertEqual(p.read_bytes()[:2], b"\xff\xd8")  # JPEG

        with zipfile.ZipFile(FIXTURE) as z:
            session = json.loads(z.read("session.json"))
        x0, y0, w, h = session["captures"][0]["crop"]

        labels = self.out / "labels" / "val"
        first = read_labels(labels / "s-2026-12-21-01_000001.txt")
        self.assertEqual([int(l[0]) for l in first], [0, 1, 2, 3, 4])
        tip = first[4]
        self.assertAlmostEqual(tip[1] * w + x0, T20[0], places=3)
        self.assertAlmostEqual(tip[2] * h + y0, T20[1], places=3)
        self.assertAlmostEqual(tip[3] * w, 0.025 * max(w, h), places=3)

        # Calibration points come from the session, in crop coordinates.
        k = session["meta"]["calibration"]["points"]
        for cls in range(4):
            self.assertAlmostEqual(first[cls][1] * w + x0, k[cls][0], places=3)
            self.assertAlmostEqual(first[cls][2] * h + y0, k[cls][1], places=3)

        # After the second throw both tips are visible (the miss has none).
        second = read_labels(labels / "s-2026-12-21-01_000002.txt")
        tips = [(l[1] * w + x0, l[2] * h + y0) for l in second if l[0] == 4]
        self.assertEqual(len(tips), 2)
        self.assertAlmostEqual(tips[1][1], S3[1], places=3)

        # After pulling the darts only the calibration points remain.
        for stem in ("s-2026-12-21-01_000003", "s-2026-12-21-01_000006"):
            self.assertEqual(len(read_labels(labels / f"{stem}.txt")), 4)

        data = (self.out / "data.yaml").read_text()
        self.assertIn("4: tip", data)
        self.assertIn("val: images/val", data)
        manifest = (self.out / "manifest.csv").read_text().splitlines()
        self.assertEqual(len(manifest), 5)
        self.assertIn("val,images/val/s-2026-12-21-01_000002.jpg", manifest[2])

        # Converting again replaces the rows instead of doubling them.
        self.run_main(FIXTURE, "--out", self.out, "--split", "val")
        self.assertEqual(
            len((self.out / "manifest.csv").read_text().splitlines()), 5
        )

    def test_auto_split_is_per_session_and_stable(self):
        code, _, err = self.run_main(FIXTURE, "--out", self.out)
        self.assertEqual(code, 0)
        self.assertIn("--split", err)  # few sessions: hint
        split = conv.split_for("s-2026-12-21-01")
        self.assertEqual(len(list((self.out / "images" / split).glob("*.jpg"))), 4)
        self.assertEqual(conv.split_for("s-2026-12-21-01"), split)
        counts = {s: 0 for s in conv.SPLITS}
        for i in range(1000):
            counts[conv.split_for(f"s-2027-01-01-{i:03d}")] += 1
        self.assertGreater(counts["train"], 600)
        self.assertGreater(counts["val"], 100)
        self.assertGreater(counts["test"], 100)

    def test_unreadable_file(self):
        bad = Path(self.tmp.name) / "bad.zip"
        bad.write_bytes(b"no zip")
        code, _, err = self.run_main(bad, "--out", self.out)
        self.assertEqual(code, 1)
        self.assertIn("nicht lesbar", err)


class LabelLinesTest(unittest.TestCase):
    def test_points_outside_the_picture_are_left_out(self):
        s = conv.Sample(1, "f.jpg", 200, 100, [(4, 50, 25), (4, -1, 10), (0, 10, 100)])
        lines = conv.yolo_lines(s, 0.05)
        self.assertEqual(lines, ["4 0.250000 0.250000 0.050000 0.100000"])
        self.assertEqual(s.tips, 2)


if __name__ == "__main__":
    unittest.main()
