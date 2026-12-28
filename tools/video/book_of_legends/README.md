# The book of legends

Makes `Models/BookOfLegends/Videos/book_of_legends.ogv`, the film that opens the game. Every drawing is inked from the
game's own models and level: `ink.py` lays thousands of separate pen strokes along the form, and does it again eight
times a second, so that the lines tremble like a hand-drawn film. No picture comes from an image generator.

Needs Blender 5.3, Godot and ffmpeg. Run in this order from an empty work folder, with `S` for this folder and
`blender` for `blender -b --python`. First make the folders `p4`, `last`, `tex/art`, `tex/last`, `fr` and `done`.

1. `blender S/passes.py -- <plate> p4 1080 1400 0 1 2 ...` renders the creatures. The plates are `baba` and `lady`
   (0 to 43), `drekavac` and `karakondzula` (0 to 40).
2. `godot --path <repo> --script res://tools/video/book_of_legends/summit.gd -- <work>/last 1920 1080 50 60 <shots>`
   films the last page in the Baba Roga level. The shots are the words in `summit_shots.txt`.
3. `blender S/pages.py -- tex last/last_00_c.png` makes the paper, the writing and the cover.
4. `blender S/seq.py -- creature <plate> <part> <parts>` and `blender S/seq.py -- last <part> <parts>` ink the drawings.
   Parts let several run at once.
5. `blender S/book.py -- tex fr E 40 100 0 851 1` films the book, 24 pictures a second. Run one at a time: three overfill 4 GB of graphics memory.
6. `blender S/film.py -- fr done 0 1` goes into the last drawing and out again as the player's own eyes.
7. `blender S/sound.py -- <repo>/SFX book.wav` mixes the sound, and
   `ffmpeg -framerate 24 -i done/f_%04d.png -i book.wav -c:v libtheora -q:v 7 -g 24 -pix_fmt yuv420p -c:a libvorbis -b:a 192k book_of_legends.ogv`
   joins the two. Ask for a quality (`-q:v`), not a bitrate: a bitrate broke the colours up as the last drawing appears.

The words on the pages are in `WORDS` in `pages.py`. The times of the page turns are in `book.py`, and `sound.py`
repeats them. If the player's starting place in the level changes, do steps 2, 3, 4 (`last`), 5 and 6 again, or the
last drawing will not match the view the game fades to.
