# PetAtlas_Spawns

Where the creatures of the PetAtlas addon spawn, so that PetAtlas can pin them on the world map
and set waypoints when Questie isn't installed.

## Where the data is from

`Spawns.lua` is generated from [QuestieDB](https://github.com/Questie/QuestieDB), the database of
the [Questie](https://github.com/Questie/Questie) addon. The version it was built from is on the
`source` line of the file. The spawn points are the work of the Questie contributors; they were
changed in these ways:

- only the points of creatures in PetAtlas' own list were taken,
- each point was rounded to a tenth of a map unit and given the map it's shown on,
- a creature with more than 80 points keeps the 80 most spread out,
- the points were packed four characters each.

The script that does it is `Tools/build_spawns.py` in PetAtlas' repository.

This addon isn't made or endorsed by the Questie team, and it isn't Questie.

## Licence

Questie's team lets its repository be copied under the terms of the GNU General Public License,
version 3 (see the `LICENSE.md` of Questie and of QuestieDB for the whole of what they say,
including what they can't promise for every past contributor). This addon, all of it, is
therefore under the same licence:

> This program is free software: you can redistribute it and/or modify it under the terms of the
> GNU General Public License as published by the Free Software Foundation, version 3.
>
> This program is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY;
> without even the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See
> the GNU General Public License for more details.

The licence is in `gpl-3.0.md`.

It covers this folder only. PetAtlas is a separate addon that reads this one's `PetAtlasSpawns`
table when it's there; nothing of this folder is in PetAtlas, and PetAtlas' own data isn't under
this licence.
