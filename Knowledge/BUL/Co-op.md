# Co-op

Up to four players join with a six-digit code.

## How it fits together
- `Multiplayer/party.gd`: the lobby, and sending and receiving
- `Multiplayer/party_relay.gd`: the room server that passes everything between players (UDP 24842)
- `Multiplayer/cloud_relay.gd`: the same server for a Linux machine
- `Multiplayer/online_chapter.gd`: connects each level to the party
- `Multiplayer/proximity_voice.gd`: voice, heard within 15 m
- `Multiplayer/phone_calls.gd`: calls on the [[Flip phone]]

## Rules
- The first player is the leader. Only the leader's game runs the monster.
- Loud talking attracts the monster.
- Dead players watch the others. When everyone is dead, the chapter starts over. Co-op has no mid-chapter retry, by Ogi's decision.
- A hosted relay must run the same version of the game as the players.

- A player's position packet has 11 values, and a 12th, the held item, only while something is held. A hosted relay from before 2026-12-23 drops those packets, so update it.

## Playing with friends
- Over Tailscale or the same Wi-Fi: `scripts/Start-FriendsPlaytest.ps1`
- On a cloud server: `scripts/Build-CloudRelay.ps1`, `Install-CloudRelay.sh`, then `Package-HostedPlaytest.ps1`

The README has the full steps.

Related: [[Saves and checkpoints]], [[Tests]]
