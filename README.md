# Lore Map

A turn-based sandbox for generating history. You are not any one nation: you play
every nation's cards, let time pass, then write about what happened.

Made for Godot 4.8. Open `project.godot` and press F5.

## The files

| File | Its job |
|---|---|
| `project.godot` | Project settings: window size and which scene starts |
| `main.tscn` | The start scene. It is one empty Control with `main.gd` attached |
| `main.gd` | Turns, cards, buttons, chronicle, notes and export |
| `world.gd` | The map, the nations, the simulation and the event log |
| `map_view.gd` | Draws the map and turns clicks into tile numbers |

The interface is built in code (`_build_interface` in `main.gd`), so you will not
see buttons or panels in the 2D editor.

## How they connect

```
main.tscn
   |
   v
main.gd  -- creates --> world.gd     (the facts)
   |                        ^
   |                        | reads
   +----- creates --> map_view.gd    (the picture)
                            |
          tile_clicked      |
main.gd <-------------------+
```

- `main.gd` tells `world` what to do: `start_resolution`, `step`, `end_year`.
- `main.gd` tells `map` to redraw: `draw_world`.
- `map_view.gd` reports clicks with the `tile_clicked` signal.
- `world.gd` knows nothing about the screen.

One exception to "only `world` changes things": renaming a nation is done
directly in `main.gd`.

## A round, start to finish

1. `_start_turn` deals the current nation 2 cards (60% Expand, 40% Attack).
2. `_on_card` queues Expand at once. Attack waits for `_on_tile_clicked`.
3. Queued cards go into the `queued` list. Nothing on the map changes yet.
4. `_on_next` moves to the next living nation. After the last, it calls
   `world.start_resolution(queued)`.
5. `_process` calls `world.step()` about every 0.05 seconds and redraws.
6. When `step()` returns false, `_finish_round` updates the chronicle, grows
   troops with `world.end_year()` and starts the next year.

## The data

**Map.** 160 x 100 tiles, stored as flat lists. Tile number = `y * W + x`.

- `terrain[i]`: 0 water, 1 plains, 2 hills, 3 mountains
- `tile_owner[i]`: 0 unclaimed, 1 to 4 a nation

**Nations.** `nations[id]` holds `name`, `troops` and `tiles`. Slot 0 is empty,
so ids match `tile_owner`.

**Events.** `events` is the history. Each record holds `year`, `type`, `actor`,
`target`, `tiles` and `where`. Types: `founded`, `expand`, `attack`, `repelled`,
`stalled`, `fell`. `describe()` turns a record into a sentence using current
names, so a rename also rewrites the past.

**Notes.** `notes[year]` in `main.gd`. They are separate from events.

## How expansion works

- Each card commits 40% of the nation's remaining troops.
- Two identical cards merge into one attack. Two nations attacking each other
  cancel troops one for one.
- Each attack keeps a priority queue (`heap`) of bordering tiles. The lowest
  number is taken first. Rough terrain waits longer, and tiles with more
  friendly neighbours go sooner.
- Empty land costs 1, 2 or 4 troops by terrain. Enemy land costs more the more
  troops the defender has per tile, and the defender loses troops too.
- Leftover troops go home.
- Each year a nation gains `30 + 0.4 * tiles` troops, capped at `200 + 3 * tiles`.

## Where to change things

| To change | Look at |
|---|---|
| Map size | `W`, `H` in `world.gd` |
| Map shape | `_make_terrain` |
| Nations | `START_NAMES`, plus a colour in `NATION_COLOURS` |
| Hand size and card odds | `_start_turn` |
| Troops per card | `0.4` in `start_resolution` |
| Shape of the front | `_queue_neighbours` |
| Speed of the animation | `0.05` in `_process`, `0.15` in `step` |
| Growth | `end_year` |
| Chronicle wording | `describe` |

## Adding a card

1. Add its name to `CARD_NAMES` in `main.gd`.
2. Let `_start_turn` deal it.
3. In `_on_card`, say whether it needs a target. It currently treats anything
   that is not `expand` as needing one.
4. Give it an effect in `start_resolution`. It currently treats every card as
   an attack or expansion.
5. Record what happened with `record()`, and add a sentence in `describe()`.

Once you have more than three or four cards, move each into its own file so
these functions stay small.

## Not there yet

- Saving and loading (export keeps the text only, at `user://chronicle.md`,
  and each export overwrites it)
- Pan and zoom
- Timeline replay and branching
