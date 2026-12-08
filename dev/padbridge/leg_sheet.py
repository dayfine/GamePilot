"""Labelled contact sheet of a checkpoint's runs: one row per run, the last frame of each plan
step plus the final frame, to compare runs leg by leg with the user's recording.

usage: leg_sheet.py OUT.png "LABEL=RUN_DIR" ["LABEL=@frame1.jpg,frame2.jpg,..."] ...

RUN_DIR is a run folder with frames/index.jsonl; "@..." gives a row of explicit frames (the
user's recording). Draws an SVG and renders it with macOS qlmanage, cropped with ffmpeg.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile

W, H, LABEL_W, CAPTION_H = 256, 144, 170, 22


def run_frames(spec):
    if spec.startswith("@"):
        return [(os.path.basename(f), f) for f in spec[1:].split(",")]
    last, order, every = {}, [], []
    for line in open(os.path.join(spec, "frames", "index.jsonl")):
        r = json.loads(line)
        every.append(r["file"])
        if r["step"] not in last:
            order.append(r["step"])
        last[r["step"]] = r["file"]
    frame = lambda f: os.path.join(spec, "frames", f)
    return [(s, frame(last[s])) for s in order] + [("final", frame(every[-1]))]


def main(argv):
    out = argv[1]
    rows = [(a.split("=", 1)[0], run_frames(a.split("=", 1)[1])) for a in argv[2:]]
    cols = max(len(f) for _, f in rows)
    tw = LABEL_W + cols * (W + 4)
    th = len(rows) * (H + CAPTION_H + 6) + 4
    sq = max(tw, th)  # qlmanage renders a square thumbnail
    svg = [f'<svg xmlns="http://www.w3.org/2000/svg" width="{sq}" height="{sq}" '
           'font-family="Helvetica" font-size="13"><rect width="100%" height="100%" fill="white"/>']
    for r, (label, frames) in enumerate(rows):
        y = 4 + r * (H + CAPTION_H + 6)
        svg.append(f'<text x="6" y="{y + CAPTION_H + H / 2}" font-weight="bold">{label}</text>')
        for c, (caption, path) in enumerate(frames):
            x = LABEL_W + c * (W + 4)
            data = base64.b64encode(open(path, "rb").read()).decode()
            svg.append(f'<text x="{x}" y="{y + 15}" fill="#333">{caption} ({os.path.basename(path)})</text>')
            svg.append(f'<image x="{x}" y="{y + CAPTION_H}" width="{W}" height="{H}" '
                       f'href="data:image/jpeg;base64,{data}"/>')
    svg.append("</svg>")
    d = tempfile.mkdtemp()
    src = os.path.join(d, "sheet.svg")
    open(src, "w").write("\n".join(svg))
    subprocess.run(["qlmanage", "-t", "-s", str(sq), "-o", d, src], capture_output=True, check=True)
    png = src + ".png"
    width = int(subprocess.run(["sips", "-g", "pixelWidth", png], capture_output=True,
                               text=True, check=True).stdout.split()[-1])
    k = width / sq
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", png, "-vf",
                    f"crop={int(tw * k)}:{int(th * k)}:0:0", out], check=True)
    print(out)


if __name__ == "__main__":
    main(sys.argv)
