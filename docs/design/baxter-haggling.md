# Haggling with Baxter

Rules: `scripts/story/haggle.gd`. Panel: `haggle()` in `scripts/ui/stash_panel.gd`. Host logic: `sell_from_crate()` in
`scripts/story/shift.gd`, and the Baxter section of `scripts/story/night_events.gd`. Test: `tools/baxter_test.gd`.

## How a deal goes

1. Tick what to show him from the crate. He makes an offer for the lot.
2. Name your price. Close to what he can do: he takes it. A bit steep: he meets you part way. Silly: he's insulted, and it
   costs double.
3. Shake on it, show him something else, or walk away.

He only puts up with so much. His lines and how he stands are the only sign of it: nothing on the screen says how much is
left, or what his limit is. Run out, and he goes back to his first offer, take it or leave it (or, if he's jumpy, leaves).

## Moods (one a night, never the same twice running)

| Mood | From the booth | Starts at | Stops at | Pushes | Walk away |
|---|---|---|---|---|---|
| Steady | smokes slowly | 85% | 120% | 3 | he lets you |
| Greedy | hardly bothers with the cigarette | 60% | 130% | 4 | calls you back |
| Jumpy | smokes fast, looks over his shoulder | 90% | 110% | 1 | he's gone for the night |
| Desperate | walks up and down | 100% | 160% | 3 | calls you back |
| Rough (ill) | sways, shivers | 75% | 125% | 2 | calls you back |

- The first time you ever deal with him he's steady.
- Jumpy: he won't be seen carrying anything that takes two spaces.
- Rough: ask if he's all right. He goes up a coin, and he remembers it.
- If his file's been sold in the back room, or he's been written to, he's jumpy the next time and says why.
- A policeman within 12 m: he doesn't know you, and any deal stops.

## What carries over between nights

- `baxter_trust` (-2 to 4): up when you leave him something, down when you wear him out. 4% on his opening price each.
- `baxter_want`: one thing somebody's asked him for. Worth 60% more to him next time. It goes in the notepad.
- `baxter_mood`: last time's mood, so it changes.

## Co-op

The host has the only `haggle.gd`. The guard doing the talking gets `n3_haggle` with `view()` (plain data, never his limit)
and answers with `n3_haggle_do`. Everybody else follows it in the feed (`n3_overheard`). 90 seconds of nothing, or leaving
the game, ends it.
