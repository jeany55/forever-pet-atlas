#!/usr/bin/env python3
"""Builds PetAtlas_Spawns/Spawns.lua: where the creatures of Data/Creatures.lua spawn.

The points are copied from an installed QuestieDB addon (the database Questie consumes), which
is GPLv3: so is the file this writes, and the PetAtlas_Spawns addon it's part of. PetAtlas
itself holds none of it and only reads PetAtlas_Spawns when it's installed.

Run from the repository root, after Tools/build_data.py:

    python3 -I Tools/build_spawns.py --questiedb "<AddOns>/QuestieDB"

It reads QuestieDB's Forever toc (each creature's spawn list is a base64 CBOR value in it) and
its table of which map an area is shown on. Nothing of QuestieDB is run. A creature with many
spawn points keeps the MAX_POINTS that are most spread out.
"""
import argparse
import base64
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
CREATURES = os.path.join(ROOT, "Data", "Creatures.lua")
OUT = os.path.join(ROOT, "PetAtlas_Spawns", "Spawns.lua")
TOC = "QuestieDB_Forever.toc"
AREA_MAPS = os.path.join("support", "Forever", "Zones", "areaIdToUiMapId.lua")
SPAWNS_FIELD = 7  # npcKeys.spawns in QuestieDB's src/meta/npcMeta.lua
# As many as PetAtlas pins on the map for one creature (MAX_PINS in API/Maps.lua)
MAX_POINTS = 80
# Two of these for a coordinate in tenths, 0 to 1000: the same alphabet is in API/Maps.lua
DIGITS = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
OTHER_MAP = 1e9


class Cbor:
    """Just enough CBOR to read a spawn list: integers, floats, arrays, maps and strings."""

    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, count):
        if self.at + count > len(self.data):
            raise ValueError("cut short")
        piece = self.data[self.at : self.at + count]
        self.at += count
        return piece

    def length(self, info):
        if info < 24:
            return info
        if info > 27:
            raise ValueError(f"length form {info}")
        return int.from_bytes(self.take(1 << (info - 24)), "big")

    def value(self):
        head = self.take(1)[0]
        major, info = head >> 5, head & 31
        if major == 0:
            return self.length(info)
        if major == 1:
            return -1 - self.length(info)
        if major in (2, 3):
            return self.take(self.length(info))
        if major == 4:
            return [self.value() for _ in range(self.length(info))]
        if major == 5:
            return dict((self.value(), self.value()) for _ in range(self.length(info)))
        if major == 7:
            if info in (25, 26, 27):
                return struct.unpack({25: ">e", 26: ">f", 27: ">d"}[info], self.take(1 << (info - 24)))[0]
            if info in (20, 21, 22):
                return {20: False, 21: True, 22: None}[info]
        raise ValueError(f"CBOR type {major}/{info}")


def read_creatures():
    """Npc id → name, of every creature in the database."""
    creatures = {}
    with open(CREATURES, encoding="utf-8") as f:
        for line in f:
            row = re.match(r'\s*\[(\d+)\] = \{ name = "((?:[^"\\]|\\.)*)"', line)
            if row:
                creatures[int(row.group(1))] = row.group(2)
    return creatures


def read_toc(path, wanted):
    """The spawn list of each wanted npc as QuestieDB stores it, and what the toc says of itself."""
    stored, about = {}, {}
    field = re.compile(rf"## X-Npc-(\d+)-{SPAWNS_FIELD}(?:-(\d+))?: (\S*)")
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            if line.startswith("## X-Npc-"):
                found = field.match(line)
                if found and int(found.group(1)) in wanted:
                    # A long value is "~<parts>~", then its parts under <key>-1, <key>-2...
                    stored.setdefault(int(found.group(1)), {})[int(found.group(2) or 0)] = found.group(3)
            elif line.startswith("## Version:") or line.startswith("## X-BUILD-COMMIT:") or line.startswith("## X-Flavor:"):
                key, _, value = line[3:].partition(":")
                about[key.strip()] = value.strip()
    values = {}
    for npc, parts in stored.items():
        whole = parts.get(0, "")
        chunks = re.match(r"^~(\d+)~$", whole)
        if chunks:
            count = int(chunks.group(1))
            if any(index not in parts for index in range(1, count + 1)):
                raise SystemExit(f"npc {npc}: a part of its spawn list is missing from the toc")
            whole = "".join(parts[index] for index in range(1, count + 1))
        values[npc] = whole
    return values, about


def read_area_maps(path):
    """Area id → uiMapID of the map it's shown on, from QuestieDB's reviewed table.

    Its overrides are left out: they're aliases of that addon's own, and dungeon areas given
    maps that aren't the game's.
    """
    with open(path, encoding="utf-8") as f:
        text = f.read()
    table = re.search(r"ZoneDB\.private\.areaIdToUiMapId = \[\[return \{(.*?)\}\]\]", text, re.S)
    if not table:
        raise SystemExit(f"{path} isn't laid out as expected: no areaIdToUiMapId table")
    maps, names = {}, {}
    for area, ui_map, name in re.findall(r"\[(\d+)\] = (\d+),(?: -- ([^\n]*))?", table.group(1)):
        if int(ui_map) > 0:
            maps[int(area)] = int(ui_map)
            names[int(ui_map)] = (name or "").split(" -> ")[-1].strip()
    return maps, names


def spread(points, limit):
    """At most `limit` of the points, the ones farthest from each other, on every map there is."""
    points = sorted(points)
    if len(points) <= limit:
        return points

    def distance(a, b):
        return OTHER_MAP if a[0] != b[0] else (a[1] - b[1]) ** 2 + (a[2] - b[2]) ** 2

    # From the middle of the map with most of them, then always the one farthest from those kept
    busiest = max(sorted({p[0] for p in points}), key=lambda ui_map: sum(1 for p in points if p[0] == ui_map))
    on_it = [p for p in points if p[0] == busiest]
    middle = (busiest, sum(p[1] for p in on_it) / len(on_it), sum(p[2] for p in on_it) / len(on_it))
    kept = [min(on_it, key=lambda p: distance(p, middle))]
    nearest = [distance(p, kept[0]) for p in points]
    while len(kept) < limit:
        index = max(range(len(points)), key=lambda i: nearest[i])
        kept.append(points[index])
        nearest = [min(near, distance(p, points[index])) for near, p in zip(nearest, points)]
    return sorted(kept)


def pack(points):
    """Points of one map, in tenths, as four characters each."""
    return "".join(DIGITS[x // 64] + DIGITS[x % 64] + DIGITS[y // 64] + DIGITS[y % 64] for x, y in points)


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--questiedb", required=True, help="The installed QuestieDB addon folder (Interface/AddOns/QuestieDB)")
    args = parser.parse_args()
    for needed in (TOC, AREA_MAPS):
        if not os.path.isfile(os.path.join(args.questiedb, needed)):
            sys.exit(f"No {needed} in {args.questiedb}: is it QuestieDB for Forever?")
    if not os.path.isfile(CREATURES):
        sys.exit("No Data/Creatures.lua: run Tools/build_data.py first")

    creatures = read_creatures()
    values, about = read_toc(os.path.join(args.questiedb, TOC), set(creatures))
    area_maps, map_names = read_area_maps(os.path.join(args.questiedb, AREA_MAPS))

    lines, unread, unmapped, nowhere = [], [], {}, []
    total = found = thinned = 0
    for npc in sorted(creatures):
        if npc not in values:
            nowhere.append(npc)
            continue
        try:
            by_area = Cbor(base64.b64decode(values[npc], validate=True)).value()
            if isinstance(by_area, list):
                # A Lua table with only the keys 1..n is stored as a list: area 1 is Dun Morogh
                by_area = dict(enumerate(by_area, 1))
            if not isinstance(by_area, dict):
                raise ValueError("not a table of areas")
            points = set()
            for area, spawns in by_area.items():
                for spawn in spawns:
                    x, y = float(spawn[0]), float(spawn[1])
                    # Questie's -1, -1 is "inside an instance, nowhere on a map"
                    if not (0 <= x <= 100 and 0 <= y <= 100):
                        continue
                    if area not in area_maps:
                        unmapped[area] = unmapped.get(area, 0) + 1
                        continue
                    points.add((area_maps[area], round(x * 10), round(y * 10)))
        except (ValueError, TypeError, IndexError, KeyError, struct.error) as problem:
            unread.append(f"{npc} {creatures[npc]}: {problem}")
            continue
        if not points:
            nowhere.append(npc)
            continue
        kept = spread(points, MAX_POINTS)
        found += len(points)
        total += len(kept)
        thinned += len(kept) < len(points)
        by_map = {}
        for ui_map, x, y in kept:
            by_map.setdefault(ui_map, []).append((x, y))
        packed = ", ".join(f'[{ui_map}] = "{pack(by_map[ui_map])}"' for ui_map in sorted(by_map))
        lines.append(f"    [{npc}] = {{ {packed} }}, -- {creatures[npc]}")

    source = f"QuestieDB {about.get('Version', '?')}"
    if about.get("X-BUILD-COMMIT"):
        source += f" ({about['X-BUILD-COMMIT'][:10]})"
    header = [
        "-- GENERATED by Tools/build_spawns.py of PetAtlas. Don't edit: build it again.",
        "--",
        f"-- Creature spawn points copied from {source}, the database of the Questie addon:",
        "-- https://github.com/Questie/QuestieDB and https://github.com/Questie/Questie",
        "-- Copyright of the Questie contributors. The points were selected (those of hunter pets),",
        f"-- rounded to a tenth, thinned to the {MAX_POINTS} most spread out for a creature, and packed.",
        "--",
        "-- This file is free software: you can redistribute it and/or modify it under the terms of",
        "-- the GNU General Public License as published by the Free Software Foundation, version 3.",
        "-- It is distributed WITHOUT ANY WARRANTY. See LICENSE.md and gpl-3.0.md beside it.",
        "",
        "-- points[<npc id>][<uiMapID>]: four characters a point, two for x and two for y, each a",
        '-- number of tenths (0 to 1000) in base 64 with the digits 0-9 A-Z a-z - _',
        "PetAtlasSpawns = {",
        "  format = 1,",
        f'  source = "{source}",',
        "  points = {",
    ]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(header + lines + ["  },", "}"]) + "\n")

    print(f"{len(lines)} of {len(creatures)} creatures placed from {source}: {total} points kept of {found}")
    print(f"  {thinned} creatures had more than {MAX_POINTS} points, {os.path.getsize(OUT) // 1024} KB written")
    print(f"  {len(nowhere)} with no place on a world map:")
    for npc in nowhere:
        print(f"    {npc} {creatures[npc]}")
    if unmapped:
        print("  points left out, in areas with no map:", ", ".join(f"area {area} ({count})" for area, count in sorted(unmapped.items())))
    if unread:
        print(f"  {len(unread)} unread:")
        for problem in unread:
            print("   ", problem)
    used = sorted(name for ui_map, name in map_names.items() if any(f"[{ui_map}] = " in line for line in lines))
    print(f"  on {len(used)} maps: {', '.join(used)}")


if __name__ == "__main__":
    main()
