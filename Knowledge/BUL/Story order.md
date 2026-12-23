# Story order

| # | Chapter | Scene | How you leave it |
| --- | --- | --- | --- |
| 1 | [[Baba Roga level]] | `baba_roga.tscn` | Place all four offerings and enter the ritual hollow |
| 2 | [[Drekavac level]] | `Drekavac.tscn` | Follow the forest trail sign |
| 3 | [[Karakundzula level]] | `Karakundzula.tscn` | No way out yet, see [[What is left]] |
| 4 | [[Dancing Lady level]] | `SerbianDancingLady.tscn` | Upload the photo of the last dance, then the ending and credits |

- The order is set in one place, `Multiplayer/party_relay.gd` (`CHAPTERS` and `EXITS`).
- Because chapter 3 has no exit, a campaign cannot reach the city today. Open `SerbianDancingLady.tscn` directly to play it.
- After the credits the game returns to the main menu and the campaign is marked finished.

Related: [[Cutscenes]], [[Saves and checkpoints]]
