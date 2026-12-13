# AGENTS.md

Godot **4.7.2** / GDScript 3D game. `README.md` covers players, controls and commands; this file
covers working on the code. Both are living notes: when the code and a sentence here disagree,
rewrite the sentence.

## Commands

```sh
./build.sh setup          # mise installs Godot 4.7.2, then imports (REQUIRED after clone: the
                          # class_name cache is empty until the first import)
./build.sh check          # the verification step: screens, pad navigation, a bot in every stage
./build.sh run -- --demo lucy --kid charlie --seconds 60   # watch the bot play
./build.sh run -- --play koga --shot /tmp/k.png --shot-at 8 # screenshot for visual checks
./build.sh install        # export + install into ~/.local (needs the 4.7.2 export templates)
```

- Args after `--` are read by the game (`src/main.gd`); engine flags (`--resolution`,
  `--headless`) go before it.
- **No linter or formatter.** `./build.sh check` fails on any `SCRIPT ERROR` / `ERROR:` line, and
  the Sara run also requires the bot to deposit at least one meat.
- **Warnings are errors for type inference.** `var x := dict["k"]` or `:= some_array[i]` does not
  parse ("inferred from a Variant"). Write `var x: String = dict["k"]`. Same for `{...}.get()`.
- `AABB.intersects_segment` returns the hit point or `null`, not a bool.

## Architecture (the parts filenames don't tell you)

- **One scene file**: `src/main.tscn`. Every screen and the whole world are built in code;
  `Game.goto(name)` swaps screens (`SCREENS` in `src/autoload/game.gd`). Cross-file references
  use `class_name` globals, no preloads (same style as PJ-Racing and PJ's Clash).
- **All tuning lives in `src/autoload/catalog.gd`**: meat values, cook times and rarities, kid
  stats, stage speeds/sight/leash/spawn pools, upgrade prices. Balance there first.
- **The player's pen is the save file.** `Pen.entries` for a player *is*
  `Save.prof(slot)["pen"]` (same Array), so cooking and buddies carry across stages and
  sessions. Player 1's wallet is the top level of `Save.data`, player 2's is `Save.data["p2"]`;
  every economy call takes the slot (`Save.coins(slot)`, `level(up, slot)`, ...). Rival pens are
  throwaway arrays.
- **Animals don't use physics.** `Chaser` is a plain `Node3D` that walks on `NavGrid`
  (AStarGrid2D, 1 m cells, y = 0). Anything solid must be added through `Builder.solid()`,
  `Builder.wall()` or `Stage.add_solid()` so it gets a collider **and** blocks the grid; a
  collider alone lets cats walk through it, a grid block alone lets kids walk through it.
- **Kids are `CharacterBody3D` (`Actor`)** driven by a controller that sets `move_dir` and the
  `want_*` flags each physics frame: `Stage._read_player_input()` for the player, `Brain` for
  CPU kids and for `--autoplay`/`--demo`. Stage runs before its children, so inputs are fresh.
- **Input is per player.** Controls makes `p0_*` and `p1_*` actions, each bound to one
  device ("any", "kb" or "padN"; `Controls.assign`). Use `Controls.act(slot, "jump")`, never a
  bare action name, in gameplay code. Menus use the `ui_*` actions (every pad). The 2-player lobby
  (`players_screen.gd`) reads raw events per device instead, so the pads don't mix.
- **2 players is split-screen.** `Stage.players`, `cams` and `huds` are parallel arrays (index =
  `Actor.slot`). With 2 players each camera sits in its own SubViewport over the same world;
  the HUD is laid out for full screen and scaled into its half (`Hud._fit_root`). Send messages
  through `Stage.msg` / `Stage.tip` (everyone) or `stage.hud_of(actor)` (one player), not
  `stage.hud`. Each player has their own pen (`actor.pen`, P2's at x = 30) and money; they can
  raid and bat each other.
- **Owners are Chasers.** `HouseOwner` extends `Chaser` (a minifig instead of a `Critter`) via
  the hooks `_body`, `_animate`, `_idle_voice`, `_spot_sound`, `_pounce`, `_wander_goal`. It
  sits in `Stage.chasers` too, so bats, traps, specials and the chase music all apply. Spawn
  data is `Builder.owner_spawn`; tuning is `"owner"` in each stage in the catalog.
- **Random events** live in `Stage._spawning`: Supers (`PowerUp`, kinds in
  `Catalog.POWERS`, effects in `Actor.give_power` and the `power` checks) and supper feasts
  (`Feast`). `SAM_EVENTS=1` spawns them right away (and puts the player at the feast) for
  screenshots; the test summary prints an `EVENTS {...}` line with counts.
- **Walls that can hide the player are separate meshes** with their own material
  (`Builder.wall`, height ≥ 1 m) and fade in `Stage._fade_walls`. Everything else is merged into
  one `LegoMesh` per stage; `Builder.commit()` must run after the location is built.
- **Stealing is hold-to-fill** (`Stage._steal_tick`), shared by the player and the bots
  (`Stage.bot_steal`). Deposits happen automatically when a carrier stands in its own pen.
- **The brick-movie look**: `Figure` (minifig: hip piece, tapered torso with prints, claw
  hands, head stud, moulded hair) and `Critter` pose in stop-motion steps
  (`Figure.STOP_MOTION_STEP`, toggled by the `stop_motion` setting). Effects in `Fx` are real
  brick pieces (`Fx.piece("brick"|"plate"|"coin")`), not soft particles. Keep new effects brick-built.
- **Lighting** follows PJ-Racing: ACES, low sky ambient, glow only at night, depth fog by day.
  Strong exponential fog or high plastic specular washes every color out; check with `--shot`.
- **Sound** is synthesized in `Sfx._make_sounds()`; `Sfx.play_at(name, dist)` fakes distance.
  Music crossfades to the chase song while an animal chases the player (`Sfx.set_chase`).
