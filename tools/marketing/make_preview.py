#!/usr/bin/env python3
"""App Store preview video from a simulator recording, with the game's own sounds.

The simulator records without sound. A build with COSMO_SHOT_TOUR=video logs every
sound it plays (`[SFX] <name> <epoch ms>`), so they can be put back where they were.

    make_preview.py <recording.mp4> <flutter log> <recording start, epoch ms> \
        <out.mp4> <WxH> <start-end> [<start-end> ...]

Times are seconds in the recording. Apple takes 15 to 30 s: 1920x886 or 1600x1200,
H.264, 30 fps, stereo sound.
"""
import re
import subprocess
import sys
from pathlib import Path

AUDIO = Path(__file__).resolve().parents[2] / "assets/audio"
MUSIC = 0.4  # as in audio_service.dart


def main(rec, log, start_ms, out, size, *cuts):
    w, h = size.split("x")
    cuts = [tuple(map(float, c.split("-"))) for c in cuts]
    total = sum(b - a for a, b in cuts)
    assert 15 <= total <= 30, f"{total:.1f} s: Apple takes 15 to 30"
    text = Path(log).read_text(encoding="utf8", errors="replace")
    sounds = [(m[1], (int(m[2]) - int(start_ms)) / 1000) for m in re.finditer(r"\[SFX\] (\w+) (\d+)", text)]

    args, video, at, placed = ["-i", rec], [], 0.0, []
    for i, (a, b) in enumerate(cuts):
        video.append(f"[0:v]trim={a}:{b},setpts=PTS-STARTPTS,fps=30,"
                     f"scale={w}:{h}:force_original_aspect_ratio=increase:flags=lanczos,crop={w}:{h},setsar=1[v{i}]")
        placed += [(n, at + t - a) for n, t in sounds if a <= t < b and (AUDIO / f"{n}.wav").exists()]
        at += b - a
    video.append("".join(f"[v{i}]" for i in range(len(cuts))) + f"concat=n={len(cuts)}:v=1[v]")

    args += ["-stream_loop", "-1", "-i", str(AUDIO / "background_music.wav")]
    names = sorted({n for n, _ in placed})
    for n in names:
        args += ["-i", str(AUDIO / f"{n}.wav")]
    audio, mix = [f"[1:a]volume={MUSIC},aformat=sample_rates=48000:channel_layouts=stereo,atrim=0:{total}[m]"], ["[m]"]
    for k, n in enumerate(names):
        times = [t for m, t in placed if m == n]
        audio.append(f"[{k + 2}:a]aformat=sample_rates=48000:channel_layouts=stereo,asplit={len(times)}"
                     + "".join(f"[s{k}_{j}]" for j in range(len(times))))
        for j, t in enumerate(times):
            audio.append(f"[s{k}_{j}]adelay={int(t * 1000)}:all=1[d{k}_{j}]")
            mix.append(f"[d{k}_{j}]")
    audio.append("".join(mix) + f"amix=inputs={len(mix)}:normalize=0:duration=first,alimiter=limit=0.9,"
                 f"afade=t=out:st={total - 0.6}:d=0.6[a]")

    graph = Path(out).with_suffix(".graph.txt")
    graph.write_text(";\n".join(video + audio))
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args, "-filter_complex_script", str(graph), "-map", "[v]", "-map", "[a]",
                    "-t", str(total), "-c:v", "libx264", "-profile:v", "high", "-level", "4.0", "-pix_fmt", "yuv420p",
                    "-b:v", "11M", "-maxrate", "12M", "-bufsize", "24M", "-r", "30",
                    "-c:a", "aac", "-b:a", "256k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", out], check=True)
    graph.unlink()
    print(f"{out}: {total:.1f} s, {len(placed)} sounds")


if __name__ == "__main__":
    main(*sys.argv[1:])
