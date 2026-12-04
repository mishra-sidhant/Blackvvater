"""Measure a 1080p economy patch against static ground, in three balanced rounds."""
import argparse
import json
from pathlib import Path
from statistics import median
import subprocess


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--godot", default="godot")
    parser.add_argument("--gpu-index", type=int, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    output = args.output.resolve()
    scratch = root / ".godot" / "timing"
    scratch.mkdir(exist_ok=True, parents=True)
    modes = ["terrain_probe", "core", "active"]
    records = []
    for n in range(9):
        mode = modes[(n//3 + n%3) % 3]
        command = [args.godot, "--path", str(root), "--gpu-index", str(args.gpu_index),
                   "--rendering-driver", "vulkan", "--audio-driver", "Dummy",
                   "--position", "-18000,-18000", "--disable-vsync",
                   "--log-file", str(scratch / f"{n}-{mode}.log"),
                   "--script", "res://tests/benchmark.gd", "--", f"--mode={mode}",
                   "--grid=64", "--economy", "--width=1920", "--samples=360"]
        run = subprocess.run(command, cwd=root, capture_output=True, text=True,
                             encoding="utf-8", errors="replace", timeout=300)
        if run.returncode or "ERROR:" in run.stdout + run.stderr:
            raise RuntimeError((run.stderr + run.stdout)[-1800:])
        data = json.loads(next(line[6:] for line in run.stdout.splitlines() if line.startswith("BENCH ")))
        assert data["samples"] == 360 and data["panorama_lighting"] and data["resolution"] == "(1920, 1080)"
        data["round"] = 1+n//3
        records.append(data)
        print(f"Round {data['round']}  {mode}  {data['wall_ms']['p50']:.3f} ms", flush=True)
    stats = {mode: {p: median(run["wall_ms"][p] for run in records if run["mode"] == mode)
                    for p in ("p50", "p95", "p99")} for mode in modes}
    device = next(line.strip() for line in run.stdout.splitlines() if "Using Device #" in line)
    version = next(line.strip() for line in run.stdout.splitlines() if line.startswith("Godot Engine"))
    report = {"godot": version, "device": device,
              "method": "Three balanced rounds of the free-play forest, 1920x1080, 180 warm-up and 360 measured frames per launch. No image capture within measured intervals. Median of per-run percentiles. Core is the portable add-on; active includes reflected demo scenery.",
              "wall_ms": stats, "portable_increment_ms": round(stats["core"]["p50"]-stats["terrain_probe"]["p50"], 3),
              "runs": records}
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(report, indent=2)+"\n", encoding="utf-8")
    print(json.dumps(stats), flush=True)


if __name__ == "__main__":
    main()
