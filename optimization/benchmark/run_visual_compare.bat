@echo off
rem Before/after pictures and GPU cost of the visual upgrade. Opens the game in a window for about 2 minutes, then closes it.
set "GODOT=C:\Games\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
set "PROJECT=C:\Games\Balkan_Urban_Legends\horor-game-project"
set "VU=C:\Games\Balkan_Urban_Legends\tmp\visual_upgrade"
if not exist "%VU%\out" mkdir "%VU%\out"
echo importing > "%VU%\out\STATUS.txt"
rem New textures are only importable by the editor or this step; without it they would be missing.
"%GODOT%" --headless --path "%PROJECT%" --import --log-file "%VU%\out\import.log"
echo running > "%VU%\out\STATUS.txt"
"%GODOT%" --path "%PROJECT%" --windowed --resolution 1920x1080 --log-file "%VU%\out\godot.log" res://optimization/benchmark/visual_compare.tscn -- --config=C:/Games/Balkan_Urban_Legends/tmp/visual_upgrade/config.json --out=C:/Games/Balkan_Urban_Legends/tmp/visual_upgrade/out
echo done > "%VU%\out\STATUS.txt"
