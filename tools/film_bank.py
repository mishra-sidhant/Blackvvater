"""Encode two synchronized 1080p Godot passes, with a closing wipe to the control."""
import argparse
from pathlib import Path

import av
from PIL import Image, ImageDraw


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("frames", type=Path, help="Directory containing cut/ and control/")
    parser.add_argument("movie", type=Path)
    parser.add_argument("loop", type=Path)
    args = parser.parse_args()
    sequence = [f"{i:04d}.jpg" for i in range(390)]
    for branch in ("cut", "control"):
        if sorted(p.name for p in (args.frames / branch).glob("*.jpg")) != sorted(sequence+["end.jpg"]):
            raise ValueError(f"Incomplete 13-second recording for {branch}")
    frames = []
    durations = []
    args.movie.parent.mkdir(exist_ok=True, parents=True)
    args.loop.parent.mkdir(exist_ok=True, parents=True)
    with av.open(str(args.movie), "w", options={"movflags": "+faststart"}) as movie:
        video = movie.add_stream("libx264", rate=30)
        video.width, video.height = 1920, 1080
        video.pix_fmt = "yuv420p"
        video.thread_count = 3
        video.options = {"crf": "17", "preset": "medium"}
        # The closing two seconds hold the exact 12 s endpoint of both runs.
        film = sequence + ["end.jpg"]*60
        for i, name in enumerate(film):
            with Image.open(args.frames / "cut" / name) as shot:
                if shot.size != (1920, 1080):
                    raise ValueError(shot.size)
                frame = shot.convert("RGB")
            # Both sides always show the same replay time and camera.
            if i >= 403:
                t = min(1, (i-403)/31)
                x = round(1920*t*t*(3-2*t))
                with Image.open(args.frames / "control" / name) as control:
                    frame.paste(control.crop((0, 0, x, 1080)), (0, 0))
                if 0 < x < 1920:
                    ImageDraw.Draw(frame).line((x, 0, x, 1080), fill=(208, 210, 181), width=2)
            for packet in video.encode(av.VideoFrame.from_image(frame)):
                movie.mux(packet)
            if i % 3 == 0:
                frames.append(frame.resize((832, 468), Image.Resampling.LANCZOS))
                durations.append(100)
        for packet in video.encode():
            movie.mux(packet)
    frames[0].save(args.loop, save_all=True, append_images=frames[1:], duration=durations,
                   loop=0, quality=78, method=5)
    with Image.open(args.loop) as loop:
        decoded_webp = loop.n_frames
        assert decoded_webp >= 130 and loop.info["loop"] == 0
        duration_ms = 0
        for i in range(decoded_webp):
            loop.seek(i)
            loop.load()
            duration_ms += loop.info["duration"]
        assert duration_ms == sum(durations)
    with av.open(str(args.movie)) as movie:
        stream = movie.streams.video[0]
        assert (stream.width, stream.height, stream.average_rate) == (1920, 1080, 30)
        assert sum(1 for _ in movie.decode(video=0)) == len(film)
    print(f"Verified {len(film)} 1080p movie frames and {decoded_webp} WebP frames over {duration_ms} ms")


if __name__ == "__main__":
    main()
