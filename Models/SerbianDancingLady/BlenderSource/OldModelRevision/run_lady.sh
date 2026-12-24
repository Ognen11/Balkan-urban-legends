#!/bin/sh
# Rebuild the revised Dancing Lady from the untouched working copy.
B="C:/Program Files/Blender Foundation/Blender 5.3/blender.exe"
cd "$(dirname "$0")"
[ -f SerbianDancingLady_Revised_uv.blend ] || "$B" -b SerbianDancingLady_Revised_base.blend --python lady_bake_maps.py 2>&1 | grep -E "Error|Traceback"
"$B" -b --python lady_paint.py 2>&1 | grep -E "Error|Traceback|done" || exit 1
"$B" -b SerbianDancingLady_Revised_uv.blend --python lady_revise.py -- "$PWD/SerbianDancingLady_Revised.blend" 2>&1 | grep -E "Error|Traceback|SAVED"
