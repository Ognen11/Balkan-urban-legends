# Co-op

Up to four players join with a six-digit code.

## How it fits together
- `Multiplayer/party.gd`: the lobby, and sending and receiving
- `Multiplayer/party_relay.gd`: the room server that passes everything between players (UDP 24842)
- `Multiplayer/steam_rooms.gd`: lists and finds rooms on Steam. The leader's own game runs the relay, and Steam carries the guests' packets to it
- `Multiplayer/cloud_relay.gd`: the same server for a Linux machine
- `Multiplayer/online_chapter.gd`: connects each level to the party
- `Multiplayer/proximity_voice.gd`: voice, heard within 15 m
- `Multiplayer/phone_calls.gd`: calls on the [[Flip phone]]

## Rules
- The first player is the leader. Only the leader's game runs the monster.
- Loud talking attracts the monster.
- Every monster hunts and catches guests as well as the leader. The leader's game decides, and the guest's own screen plays the grab, the drag, the knockdown or the death.
- In the [[Dancing Lady level]] she goes for the nearest living player who is not hiding or in a safe house.
- A guest's raised cross and whistle work on [[Drekavac]].
- An item given to a player with a full bag waits until there is room.
- Dead players watch the others. When everyone is dead, the chapter starts over. Co-op has no mid-chapter retry, by Ogi's decision.
- A hosted relay must run the same version of the game as the players.

- A player's position packet has 11 values, and a 12th, the held item, only while something is held. A hosted relay from before 2026-12-23 drops those packets, so update it.
- The relay counts one press at an exit once: "advance" and "retry" name the chapter they leave. A relay from before 2026-12-23 and a newer game do not agree on this, so update both together.
- The relay drops a connection that joins no room within 10 s, or that sends more than 5000 packets in a second.

## Steam
- It runs on app ID 480, Valve's public test game, until ours exists. The number is `APP_ID` in `steam_rooms.gd`.
- A room is a public Steam lobby that holds the six-digit code. `GAME` in `steam_rooms.gd` separates our rooms from other developers' and from versions that cannot play together.
- Steam starts at the first Create or Join, never in solo.
- The leader plays through the local connection, so the relay serves two connections at once.
- Voice and movement are sent as plain unreliable over Steam. Its add-on would turn "unreliable ordered" into reliable, and they would lag behind every lost packet.
- When the leader quits, the session ends.
- No invites through Steam yet, only the code.

## Playing with friends
- Over Steam: `scripts/Package-SteamPlaytest.ps1` builds the ZIP
- Over Tailscale or the same Wi-Fi: `scripts/Start-FriendsPlaytest.ps1`
- On a cloud server: `scripts/Build-CloudRelay.ps1`, `Install-CloudRelay.sh`, then `Package-HostedPlaytest.ps1`

The README has the full steps.

Related: [[Saves and checkpoints]], [[Tests]]
