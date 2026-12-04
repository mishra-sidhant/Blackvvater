"""Encode the unaltered Godot JPEG sequence. Requires PyAV and Pillow."""
import argparse
from pathlib import Path
import av
from PIL import Image

parser = argparse.ArgumentParser()
parser.add_argument("frames", type=Path)
parser.add_argument("movie", type=Path)
args = parser.parse_args()
frames = sorted(args.frames.glob("[0-9][0-9][0-9][0-9].jpg"))
if [f.stem for f in frames] != [f"{i:04d}" for i in range(312)]:
    raise ValueError("Expected 312 consecutive Godot frames")
with av.open(str(args.movie), mode="w", options={"movflags":"+faststart"}) as output:
    stream = output.add_stream("libx264", rate=30)
    stream.width, stream.height = 1920, 1080
    stream.pix_fmt = "yuv420p"
    stream.options = {"crf": "17", "preset": "medium"}
    for path in frames:
        with Image.open(path) as image:
            if image.size != (stream.width, stream.height):
                raise ValueError(path)
            frame = av.VideoFrame.from_image(image.convert("RGB"))
        for packet in stream.encode(frame):
            output.mux(packet)
    for packet in stream.encode():
        output.mux(packet)
with av.open(str(args.movie)) as movie:
    count = sum(1 for frame in movie.decode(video=0))
    if count != len(frames):
        raise ValueError(f"Decoded {count} of {len(frames)} frames")
print(f"Verified {count} frames, 1920 × 1080, 30 fps")
