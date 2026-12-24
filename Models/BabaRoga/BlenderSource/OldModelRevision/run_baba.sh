#!/bin/sh
# Rebuild the revised Baba Roga from the untouched working copy, then render concepts.
B="C:/Program Files/Blender Foundation/Blender 5.3/blender.exe"
cd "$(dirname "$0")"
"$B" -b BabaRoga_Revised_base.blend --python revise_baba_face.py -- "$PWD/BabaRoga_Revised_face.blend" 2>&1 | grep -E "Error|Traceback|SAVED|  File|^[A-Za-z]*Error" || exit 1
"$B" -b BabaRoga_Revised_face.blend --python revise_baba_cloth.py -- "$PWD/BabaRoga_Revised_cloth.blend" 2>&1 | grep -E "Error|Traceback|SAVED|  File" || exit 1
"$B" -b BabaRoga_Revised_cloth.blend --python revise_baba_body.py -- "$PWD/BabaRoga_Revised_body.blend" 2>&1 | grep -E "Error|Traceback|SAVED|  File" || exit 1
"$B" -b BabaRoga_Revised_body.blend --python revise_baba_hair.py -- "$PWD/BabaRoga_Revised_hair.blend" 2>&1 | grep -E "Error|Traceback|SAVED|  File|added" || exit 1
"$B" -b BabaRoga_Revised_hair.blend --python revise_baba_materials.py -- "$PWD/BabaRoga_Revised_mat.blend" 2>&1 | grep -E "Error|Traceback|SAVED|  File" || exit 1
"$B" -b BabaRoga_Revised_mat.blend --python baba_finalize.py -- "$PWD/BabaRoga_Revised.blend" "$POSECHECK" 2>&1 | grep -E "Error|Traceback|SAVED|  File"
