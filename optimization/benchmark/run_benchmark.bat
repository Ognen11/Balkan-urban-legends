@echo off
rem Balkan Urban Legends - location benchmark (Drekavac level).
rem Double-click to measure FPS, 1% lows, frame-time percentiles, CPU/GPU render time, draw calls,
rem primitives and memory at every benchmark location, for each graphics preset.
rem Results: optimization\reports\benchmarks\benchmark_<preset>_<time>.json (+ screenshots).
setlocal
set "GODOT=C:\Games\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
if not "%~1"=="" set "GODOT=%~1"
set "PROJECT=%~dp0..\.."
set "OUT=%~dp0..\reports\benchmarks"
if not exist "%GODOT%" (
  echo Godot was not found at "%GODOT%".
  echo Drag your Godot .exe onto this file, or edit the GODOT line above.
  pause
  exit /b 1
)
for %%P in (Potato Low Medium High Ultra) do (
  echo Benchmarking %%P ...
  "%GODOT%" --path "%PROJECT%" --resolution 1920x1080 res://optimization/benchmark/location_benchmark.tscn -- --preset=%%P --frames=300 --warmup=180 --shots --out="%OUT%"
)
echo Done. Results are in "%OUT%".
pause
