#!/usr/bin/env bash
# Renders the product demo from the app's own views with made-up accounts (no screen recording)
# into docs/demo.mp4 (60 fps) and docs/demo.gif. Needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build
mkdir -p docs
.build/debug/DesktopAuthenticator --record-demo | ffmpeg -loglevel error -y \
    -f rawvideo -pixel_format rgba -video_size 1920x1200 -framerate 60 -i - \
    -c:v libx264 -pix_fmt yuv420p -crf 16 -preset slow -tune animation -movflags +faststart docs/demo.mp4
ffmpeg -loglevel error -y -i docs/demo.mp4 \
    -vf "fps=25,scale=800:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=192:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
    docs/demo.gif
ls -lh docs/demo.mp4 docs/demo.gif
