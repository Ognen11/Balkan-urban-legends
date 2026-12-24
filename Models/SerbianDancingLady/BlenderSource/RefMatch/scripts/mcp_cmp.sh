#!/bin/bash
# mcp_cmp.sh PREFIX head|body [views...]  -> renders/mcp/PREFIX_*  (renders data/stage6_mcp.blend against the plates)
cd "$(dirname "$0")/.."
B="/c/Program Files/Blender Foundation/Blender 5.3/blender.exe"
OUT=$(cygpath -m "$PWD/renders/mcp"); P=$1; W=$2
H='["Layered hair","Dress and sash","Seams and frayed threads"]'
if [ "$W" = head ]; then F='"spx":0.000277,"cx":-0.0014,"cz":1.5631'; V='[["front","01_DancingLady_Head_Front.png",0],["side","02_DancingLady_Head_Left_Profile.png",90]]'
else F='"spx":0.001408,"cx":0,"cz":0.873'; V='[["front","03_DancingLady_Body_Front.png",0],["side","04_DancingLady_Body_Left_Profile.png",90]]'; fi
"$B" -b data/stage6_mcp.blend --python scripts/view.py -- "$OUT" "$P" "{$F,\"soft\":1,\"world\":1.8,\"hide\":$H,\"views\":$V}" 2>&1 | grep -E "Error|DONE"
