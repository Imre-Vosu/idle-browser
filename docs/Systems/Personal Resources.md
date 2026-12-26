---
tags: [system]
status: planned
---
# Personal Resources

Every player has their own resources, everywhere in the game. Nobody has to fight over a rock, and a full server is good company instead of competition.

## The rule

- A vein stands in the same place for everyone.
- How much is left in it is different for each player.
- Other players are always visible, and so is what they are doing.

## How it would work

*Suggestion for when [[Mining]] is built.*

1. The map lists every vein with a fixed name and a kind. See [[Maps]].
2. The server stores the state of a vein per player, and only once that player has touched it.
3. That state is sent to its owner only. Others just see the owner mining.

This keeps traffic low too, since a busy cave sends no more about veins than an empty one. See [[Multiplayer]].

Used by: [[Mining]], and every gathering skill after it.
