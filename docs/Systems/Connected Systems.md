---
tags: [system]
status: idea
---
# Connected Systems

The heart of the game: features aren't separate minigames, they keep making each other better.

> [!important] Rule for new features
> A feature is ready to build when its note says what it **needs** from others and what it **gives** back.

## Example

*Only an example of the shape. The connections themselves aren't decided.*

```mermaid
graph LR
    Mining -->|ore| Production[Ship production]
    Production -->|parts| Ship[Ship upgrades]
    Ship -->|bonuses| Mining
    Ship -->|reach| Planets[New planets]
    Planets -->|new resources| Skills[More skills]
    Skills -->|better goods| Production
```

## The map so far

| Feature | Needs | Gives |
| --- | --- | --- |
| [[Mining]] | A place with veins | Resources |
| [[Spaceship]] | Resources | Items, bonuses, storage |

Keep this table up to date as features are added.
