---
tags: [system]
status: planned
---
# Idle Progress

The game has a lot of idle mechanics: progress continues without constant input, and [[Skills]] and the [[Spaceship]] should keep working for you.

## Three ways to play

| | What happens |
| --- | --- |
| Playing | You walk, choose what to do and see others |
| Idle, game open | Your character keeps doing the last thing you chose |
| Away | Progress is worked out when you come back |

*Suggestion:* away progress is slower or capped, so that being there still counts. See [[Open Questions]].

## Ready for it

- The server saves when each player was last online.
- A hidden tab costs almost nothing, and catches up when it returns.
- The server decides everything, so idle gains can't be faked. See [[Multiplayer]].

## Needed to build it

- [ ] One place on the server that turns elapsed time into progress, used for idle and away alike
- [ ] A "while you were away" summary
