#!/bin/sh
# A tiny local proof, not a benchmark or a substitute for testing the deliverable.
set -eu
usage() {
    printf '%s\n' 'Usage: sh smoke.sh media|blender|glb' \
        'Run in a writable scratch directory. Retains a unique evidence folder.' \
        'media tests H.264 video and AAC sound. blender tests Cycles CPU. glb tests export and reimport.'
}
case ${1-} in -h|--help) usage; exit 0;; esac
if [ "$#" -ne 1 ]; then usage >&2; exit 2; fi
case "$1" in
    media) needs='ffmpeg ffprobe';;
    blender|glb) needs=blender;;
    *) usage >&2; exit 2;;
esac
for exe in mktemp $needs; do
    command -v "$exe" >/dev/null 2>&1 || { printf 'Missing required executable: %s\n' "$exe" >&2; exit 1; }
done
umask 077
out=$(mktemp -d ./artefact-check.XXXXXXXX)
printf 'Evidence folder: %s\n' "$out"
cd "$out"
case "$1" in
    media)
        ffmpeg -nostdin -v error -n -f lavfi -i 'testsrc2=size=128x96:rate=12:duration=1' \
            -f lavfi -i 'sine=frequency=440:sample_rate=48000:duration=1' \
            -c:v libx264 -pix_fmt yuv420p -c:a aac sample.mp4
        ffprobe -v error -show_streams -show_format -of json sample.mp4 > streams.json
        frames=$(ffprobe -v error -select_streams v:0 -count_frames -show_entries stream=nb_read_frames -of csv=p=0 sample.mp4)
        [ "$frames" = 12 ] || { printf 'Expected 12 decoded frames, got %s\n' "$frames" >&2; exit 1; }
        ffmpeg -nostdin -v error -xerror -i sample.mp4 -map 0:v:0 -map 0:a:0 -f null -
        printf 'PASS: 12 frames and audio decoded. Check the streams report for exact settings.\n'
        ;;
    blender|glb)
        export ARTEFACT_TEST="$1"
        cat > check.py <<'PY'
import bpy
import os
from pathlib import Path

scene = bpy.context.scene
if scene.camera is None or not any(o.type == "MESH" for o in scene.objects):
    raise RuntimeError("The factory scene requires a camera and a mesh")
if os.environ["ARTEFACT_TEST"] == "glb":
    path = Path.cwd() / "sample.glb"
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB")
    if path.read_bytes()[:4] != b"glTF":
        raise RuntimeError("Expected a binary glTF export")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    if not any(o.type == "MESH" and len(o.data.vertices) for o in bpy.context.scene.objects):
        raise RuntimeError("No geometry survived reimport")
else:
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 1
    scene.cycles.use_denoising = False
    scene.render.resolution_percentage = 100
    scene.render.resolution_x = scene.render.resolution_y = 64
    scene.render.image_settings.file_format = "PNG"
    path = Path.cwd() / "sample.png"
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
    image = bpy.data.images.load(str(path))
    pixels = list(image.pixels)[::4]
    if tuple(image.size) != (64, 64) or max(pixels) - min(pixels) < 0.01:
        raise RuntimeError("Unexpected size or blank frame")
Path("verified").write_text(os.environ["ARTEFACT_TEST"])
PY
        blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python check.py
        [ -s verified ] || { printf 'Blender did not finish the check.\n' >&2; exit 1; }
        printf 'PASS: %s sample verified.\n' "$1"
        ;;
esac
