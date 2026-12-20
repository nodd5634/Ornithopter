"""Record an original flight sequence with Godot Movie Maker and the real pilot code.

Run from the project root. The temporary .avi files stay below .work, and
the output is an ordinary H.264/AAC MP4. No user settings are loaded.
"""

import argparse
import json
import os
from pathlib import Path
import subprocess

from audio_metrics import ffmpeg, measure

ROOT = Path(__file__).resolve().parents[1]
CAPTURE = ROOT / ".work" / "reel"
OUT = ROOT / "artifacts" / "paired"
RATE = 60
SIZE = "1600x900"

# Inputs are deterministic. Camera cuts in 'school' show the same moment of
# the same exercise from the chase rig, cockpit or exterior.
TAKES = {
    "menu": (2.9, ["--mode", "5"]),
    "hover": (2.85, ["--mode", "0", "--camera", "2", "--alt", "77", "--clean"]),
    "school": (30.8, ["--mode", "6", "--route", "school"]),
    "side": (18.1, ["--mode", "6", "--route", "school", "--camera", "4", "--clean"]),
    "pilot": (17.3, ["--mode", "6", "--route", "school", "--camera", "1"]),
    "dive": (6.55, ["--mode", "0", "--route", "dive", "--camera", "2", "--alt", "274", "--clean"]),
    "turn": (3.28, ["--mode", "0", "--route", "bank", "--alt", "266", "--clean"]),
}

CUTS = [
    ("menu", .17, 2.55),
    ("hover", .14, 2.58),
    ("school", .35, 5.82),
    ("side", 5.82, 8.12),
    ("school", 8.12, 10.55),
    ("pilot", 10.55, 13.78),
    ("side", 13.78, 17.76),
    ("school", 17.76, 20.26),
    ("dive", .16, 6.29),
    ("school", 26.28, 30.26),
    ("turn", .22, 3.06),
]

def record(engine, name, duration, flags):
    base = CAPTURE / name
    frames = round(duration * RATE)
    command = [
        str(engine), "--path", str(ROOT / "game"), "--position", "24000,24000",
        "--resolution", SIZE, "--write-movie", str(base.with_suffix(".avi")),
        "--fixed-fps", str(RATE), "--quit-after", str(frames+120), "--",
        "--test", "--render-size", SIZE, "--preset", "2",
        "--shot", str(base.with_suffix(".png")), "--frame", str(frames), *flags,
    ]
    print(f"Recording {name}  {duration:.2f}s", flush=True)
    log_path = base.with_suffix(".log")
    with log_path.open("wb") as log:
        subprocess.run(command, check=True, stdout=log, stderr=subprocess.STDOUT, cwd=ROOT)
    lines = log_path.read_text(encoding="utf-8", errors="replace")
    if "ERROR:" in lines or "SCREEN 0 " not in lines:
        raise RuntimeError(f"Inspect {log_path} before proceeding")

def render(cuts):
    command = [ffmpeg(), "-loglevel", "error", "-y"]
    filters, labels = [], []
    duration = 0.0
    for i, (name, start, stop) in enumerate(cuts):
        # Each trimmed frame was rendered in-engine. No time warping.
        span = stop - start
        duration += span
        command += ["-ss", str(start), "-t", f"{span:.6f}", "-i", str(CAPTURE / (name+".avi"))]
        filters += [f"[{i}:v]setpts=PTS-STARTPTS,setsar=1[v{i}]",
                    f"[{i}:a]asetpts=PTS-STARTPTS,afade=t=in:d=0.018,afade=t=out:st={span-.033:.5f}:d=0.030[a{i}]"]
        labels.append(f"[v{i}][a{i}]")
    filters.append("".join(labels)+f"concat=n={len(cuts)}:v=1:a=1[v][a]")
    filters += [f"[v]fade=t=in:d=0.18,fade=t=out:st={duration-.41:.4f}:d=0.4[outv]",
                f"[a]afade=t=out:st={duration-.57:.4f}:d=0.5[outa]"]
    dest = OUT / "Ornithopter-1.1.mp4"
    command += ["-filter_complex", ";".join(filters), "-map", "[outv]", "-map", "[outa]",
                "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p",
                "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", "-t", f"{duration:.6f}",
                "-metadata", "title=PROJECT ORNITHOPTER 1.1 | Flight trials", str(dest)]
    subprocess.run(command, check=True)
    details = measure(str(dest))
    details["cut_list"] = cuts
    (OUT / "movie.json").write_text(json.dumps(details, ensure_ascii=False, indent=2), encoding="utf8")
    if abs(details["seconds"] - duration)>.25 or details["clipped"] or details["peak_dbfs"] < -70:
        raise RuntimeError("Review recorded audio and duration")
    print(f"{dest}   {duration:.2f}s   {details['peak_dbfs']} dBFS", flush=True)

def training_take():
    dest = OUT / "Training-1.1.mp4"
    subprocess.run([
        ffmpeg(), "-loglevel", "error", "-y", "-i", str(CAPTURE / "school.avi"), "-t", "30.75",
        "-af", "afade=t=out:st=30.57:d=0.17", "-c:v", "libx264", "-threads", "6", "-crf", "18",
        "-preset", "veryfast", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k",
        "-movflags", "+faststart", "-metadata", "title=PROJECT ORNITHOPTER | Aerobatic school", str(dest)
    ], check=True)
    print(json.dumps(measure(str(dest)), indent=2), flush=True)

def main():
    default = ROOT / ".tools" / "godot" / "Godot_v4.6.3-stable_win64_console.exe"
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default=os.environ.get("GODOT", str(default)))
    parser.add_argument("--only", choices=list(TAKES))
    parser.add_argument("--edit-only", action="store_true")
    args = parser.parse_args()
    OUT.mkdir(parents=True, exist_ok=True)
    CAPTURE.mkdir(parents=True, exist_ok=True)
    if not args.edit_only:
        for name, (duration, flags) in TAKES.items():
            if args.only and args.only != name:
                continue
            record(args.godot, name, duration, flags)
    if not args.only:
        render(CUTS)
        training_take()

if __name__ == "__main__":
    main()
