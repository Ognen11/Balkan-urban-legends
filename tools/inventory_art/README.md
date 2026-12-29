# Pictures of the inventory

| File | Makes | Run |
| --- | --- | --- |
| `bag.py` | the bag behind the slots | `blender -b -P tools/inventory_art/bag.py`, then turn `bag.png` in the temp folder into `UI/Bag/bag.jpg` (ffmpeg `-q:v 2 -pix_fmt yuvj420p`) |
| `item_icons.py` | `Items/Icons/` for the items that are plain models | `blender -b -P tools/inventory_art/item_icons.py` |
| `game_icons.gd` | `Items/Icons/` for the items with a Godot scene or shader | `godot --path . --windowed --script res://tools/inventory_art/game_icons.gd` |

- `items.py` is shared by the two Blender scripts.
- The pockets in the picture and the slots in `Items/adventure_menu.gd` (`POCKET`, `FIRST_POCKET`, `STRAP_Y`) must match. One pocket is 1.06 units wide, and 12.6 units are 1920 pixels.
- The picture is 2560 x 1200, larger than the 1920 x 1080 page, so the table also fills wide and tall screens.
- Do not save the JPEG from Blender: Godot could not import it.
- Turn on mipmaps when a new icon is imported, or it flickers in the small quick slots.
