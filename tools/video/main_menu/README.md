# Films behind the main menu

Each level has a film of ten seconds that repeats without a visible cut. The main menu plays the one for the level that was last saved in.
Film a level again when the place, its light or its monster changes.

1. Film it, about five minutes. LEVEL is `baba`, `drekavac`, `karakundzula` or `lady`:
   `godot --path . --windowed --resolution 1920x1080 --write-movie FOLDER/f.png --fixed-fps 30 --script res://tools/video/main_menu/film.gd -- LEVEL`
2. The script prints `FIRST n`. Lay the last second over the start and encode, with A = n + 300 and B = n:
   `ffmpeg -framerate 30 -start_number A -t 1 -i FOLDER/f%08d.png -framerate 30 -start_number B -t 10 -i FOLDER/f%08d.png -filter_complex "[0]settb=AVTB,fps=30[a];[1]settb=AVTB,fps=30[b];[a][b]xfade=transition=fade:duration=1:offset=0,format=yuv420p" -an -frames:v 300 -c:v libtheora -q:v 7 -g 24 UI/Menu/LEVEL.ogv`
3. Delete the PNG files.

`UI/Menu/book.jpg`, for a player without a save, is a brighter frame of the closed book from `tools/video/book_of_legends`.
