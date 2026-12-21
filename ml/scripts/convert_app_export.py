#!/usr/bin/env python3
"""Converts export ZIPs of the app's recording mode (M5) into a YOLO dataset.

Each ZIP holds one recording session (see docs/BAU_PROMPT.md, M5):
meta.json, session.json, throws.jsonl and frames/NNNNNN_{before,after}.jpg.
The pictures show only the board area (the crop in session.json); all
pixel coordinates in the files refer to the whole camera frame.

For every labelled capture whose board state is known, the picture *after*
the capture becomes one training image. Its labels are:

* classes 0-3 (cal1-cal4): the calibration points K1-K4 of the session,
* class 4 (tip): every dart tip visible in the picture, i.e. the tips
  labelled since the last "darts pulled" capture, not only the new ones.

After a capture without a label the state of the board is unknown, so the
following captures are skipped until the next "darts pulled".

Note: cal1-cal4 are the app's calibration points K1-K4 (outer edge of the
double ring at the wires 20|1, 6|10, 3|19, 11|14). Whether they match the
points of the DeepDarts data set is checked in milestone M7.

The split into train/val/test is done per session (never per picture),
otherwise nearly identical pictures end up in training and test.

Usage:
    python3 ml/scripts/convert_app_export.py EXPORT.zip [EXPORT2.zip ...] \\
        --out data/yolo [--split auto|train|val|test] [--box 0.025]

Only the Python standard library is needed.
"""

from __future__ import annotations

import argparse
import csv
import hashlib
import json
import sys
import zipfile
from dataclasses import dataclass, field
from pathlib import Path

CLASSES = ["cal1", "cal2", "cal3", "cal4", "tip"]
TIP_CLASS = 4
SPLITS = ("train", "val", "test")


@dataclass
class Sample:
    """One training image with its keypoints in crop pixels."""

    capture_id: int
    frame: str
    width: int
    height: int
    keypoints: list[tuple[int, float, float]] = field(default_factory=list)

    @property
    def tips(self) -> int:
        return sum(1 for c, _, _ in self.keypoints if c == TIP_CLASS)


def split_for(session_id: str) -> str:
    """Deterministic split of a session: about 70 % train, 15 % val, 15 % test."""
    h = int(hashlib.sha1(session_id.encode("utf-8")).hexdigest()[:8], 16)
    u = h / 0xFFFFFFFF
    if u < 0.70:
        return "train"
    if u < 0.85:
        return "val"
    return "test"


def samples_from_session(session: dict) -> list[Sample]:
    """The training images of one session (see the module docstring)."""
    calibration = session["meta"]["calibration"]
    cal_points = calibration["points"][:4]
    samples: list[Sample] = []
    visible: list[tuple[float, float]] = []
    known = True  # the board is empty when a session starts
    for capture in session["captures"]:
        label = capture.get("label")
        if label is None:
            known = False
            continue
        if label.get("removal"):
            visible = []
            known = True
        else:
            for dart in label.get("darts", []):
                tip = dart.get("tipPx")
                if tip is not None:
                    visible.append((float(tip[0]), float(tip[1])))
        if not known:
            continue
        x0, y0, w, h = capture["crop"]
        sample = Sample(capture["id"], capture["frameAfter"], w, h)
        for cls, (px, py) in enumerate(cal_points):
            sample.keypoints.append((cls, px - x0, py - y0))
        for px, py in visible:
            sample.keypoints.append((TIP_CLASS, px - x0, py - y0))
        samples.append(sample)
    return samples


def yolo_lines(sample: Sample, box: float) -> list[str]:
    """YOLO label lines `class cx cy w h` (normalised); points outside the
    picture are left out."""
    side = box * max(sample.width, sample.height)
    bw = side / sample.width
    bh = side / sample.height
    lines = []
    for cls, x, y in sample.keypoints:
        if not (0 <= x < sample.width and 0 <= y < sample.height):
            continue
        lines.append(
            f"{cls} {x / sample.width:.6f} {y / sample.height:.6f} "
            f"{bw:.6f} {bh:.6f}"
        )
    return lines


def convert(zip_path: Path, out: Path, split: str, box: float) -> list[dict]:
    """Converts one export ZIP; returns the manifest rows."""
    with zipfile.ZipFile(zip_path) as z:
        session = json.loads(z.read("session.json"))
        session_id = session["meta"]["sessionId"]
        target = split_for(session_id) if split == "auto" else split
        rows = []
        for sample in samples_from_session(session):
            name = f"{session_id}_{sample.capture_id:06d}"
            image = out / "images" / target / f"{name}.jpg"
            labels = out / "labels" / target / f"{name}.txt"
            image.parent.mkdir(parents=True, exist_ok=True)
            labels.parent.mkdir(parents=True, exist_ok=True)
            image.write_bytes(z.read(sample.frame))
            lines = yolo_lines(sample, box)
            labels.write_text("".join(f"{line}\n" for line in lines))
            rows.append(
                {
                    "split": target,
                    "image": str(image.relative_to(out)),
                    "session": session_id,
                    "capture": sample.capture_id,
                    "tips": sample.tips,
                    "width": sample.width,
                    "height": sample.height,
                }
            )
    return rows


def write_data_yaml(out: Path) -> None:
    names = "\n".join(f"  {i}: {n}" for i, n in enumerate(CLASSES))
    (out / "data.yaml").write_text(
        f"path: {out.resolve()}\n"
        "train: images/train\n"
        "val: images/val\n"
        "test: images/test\n"
        f"names:\n{names}\n"
    )


def write_manifest(out: Path, rows: list[dict]) -> None:
    path = out / "manifest.csv"
    old = []
    if path.exists():
        with path.open(newline="") as f:
            new_images = {r["image"] for r in rows}
            old = [r for r in csv.DictReader(f) if r["image"] not in new_images]
    fields = ["split", "image", "session", "capture", "tips", "width", "height"]
    with path.open("w", newline="") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(old + rows)


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    p.add_argument("exports", nargs="+", type=Path, help="Export-ZIP(s) der App")
    p.add_argument("--out", type=Path, required=True, help="Zielordner")
    p.add_argument(
        "--split",
        choices=("auto",) + SPLITS,
        default="auto",
        help="Aufteilung pro Sitzung (auto: fest aus der Sitzungs-ID)",
    )
    p.add_argument(
        "--box",
        type=float,
        default=0.025,
        help="Kantenlänge der Boxen als Anteil der längeren Bildseite",
    )
    args = p.parse_args(argv)

    rows: list[dict] = []
    for path in args.exports:
        try:
            converted = convert(path, args.out, args.split, args.box)
        except (OSError, KeyError, zipfile.BadZipFile, json.JSONDecodeError) as e:
            print(f"{path}: nicht lesbar ({e})", file=sys.stderr)
            return 1
        session = converted[0]["session"] if converted else path.name
        split = converted[0]["split"] if converted else "-"
        tips = sum(r["tips"] for r in converted)
        print(f"{path.name}: Sitzung {session}, {len(converted)} Bilder, "
              f"{tips} Spitzen -> {split}")
        rows.extend(converted)
    args.out.mkdir(parents=True, exist_ok=True)
    write_data_yaml(args.out)
    write_manifest(args.out, rows)
    if args.split == "auto" and len({r["session"] for r in rows}) < 5:
        print(
            "Hinweis: Bei wenigen Sitzungen die Aufteilung lieber mit "
            "--split selbst festlegen.",
            file=sys.stderr,
        )
    return 0


if __name__ == "__main__":
    sys.exit(main())
