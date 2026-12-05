# PetAtlas

A hunter pet database for World of Warcraft: Forever, in the game. Find the pet you want by its
look, its family, what it teaches or where it lives, see it in 3D, and go and tame it.

**Not for publishing.** The pet data is third-party material, used with permission for this
addon. Everything under `Data/` belongs to its original owners: it isn't covered by any licence
here and mustn't be redistributed.

`PetAtlas_Spawns/` is another matter, and another addon: spawn points copied from Questie's
database, under the GPLv3 as Questie's team allows (see `PetAtlas_Spawns/LICENSE.md`). It's kept
out of PetAtlas, as an addon in its own folder with its own licence; the release zip holds the two
folders side by side.

## What it does

- **Pets tab** (`/pets`): every tameable look as a grid of 3D models. Filter by family, zone,
  ability and rank taught, attack speed, diet, level, rares, outdoors only, your wishlist, or by
  typing (`/pets cat 1.3 stranglethorn`). The chosen look lists the creatures that have it, with
  level, place, what each teaches and creature notes.
- **Abilities tab** (`/pets abilities`): each ability's ranks with pet level and training point
  cost, which ranks you know, and who to tame to learn the others.
- **Tooltips**: mouse over a beast in the world for its family, look, attack speed, diet and the
  ranks it teaches, with the ones you don't know yet marked new.
- **Here** (`/pets here`, or shift-click the minimap button): what's tameable in your zone.
- **Hunters only**: an option turns PetAtlas off on your characters that aren't hunters: no minimap
  button, nothing in tooltips, no window. `/pets options` still opens the options.
- **Map**: "Show on map" pins a creature's known places on the world map; "Waypoint" sets a
  TomTom waypoint. Places come, in this order, from:
  1. the creature's notes, when they name coordinates (13 creatures);
  2. Questie when it's installed, or its database addon QuestieDB on its own (asked at run time,
     can be turned off in the options);
  3. the **PetAtlas_Spawns** addon, for people with neither: up to 80 spawn points a creature,
     for 588 of the 594 tameable creatures that live outdoors.

  Creatures in dungeons and raids have no place on a world map.

The ranks you know are read from the Beast Training window every time you open it, and can be
ticked by hand in the Abilities tab.

## Layout

It follows MyAccountant: Ace3, a `private` table shared between files, one toc per game version.

| | |
| --- | --- |
| `Core.lua`, `Config.lua`, `Events.lua` | the addon, its options, its events |
| `Constants/` | constants and default settings |
| `Data/` | the database, **generated**: don't edit |
| `API/Atlas.lua` | queries on the database, plain Lua |
| `API/Hunter.lua` | this character: class, level, known ranks |
| `API/Models.lua` | 3D models from npc ids |
| `API/Maps.lua` | zones, spawn points, pins, waypoints |
| `GUI/` | the window, its two tabs, the widgets, the tooltip |
| `Tools/` | builds `Data/` from cached source pages, and `PetAtlas_Spawns/` from QuestieDB |
| `PetAtlas_Spawns/` | the spawn points addon, **generated**, GPLv3 |
| `Tests/` | tests, with a stand-in for the game client |

## Working on it

```sh
lua Tests/RunTests.lua        # run the tests (Lua 5.1)
./install.sh                  # copy into the game's AddOns folder, then /reload
```

To update the data, provide the base URL of a compatible source with the expected Forever
page layout (one request a second, cached in `Tools/.cache/pages`):

```sh
python3 Tools/fetch_data.py --base-url "$PETATLAS_DATA_URL" --refresh
python3 -I Tools/build_data.py
```

The builder prints what it found and anything on the pages it couldn't read the usual way.

To update the spawn points, after the data and with QuestieDB for Forever installed in the game
(it's read, not run):

```sh
python3 -I Tools/build_spawns.py --questiedb "/path/to/Interface/AddOns/QuestieDB"
```

It prints how many creatures it placed and which it couldn't. `./install.sh` copies both addons;
`PETATLAS_SPAWNS=0 ./install.sh` leaves the spawn points out, to see PetAtlas without them.
