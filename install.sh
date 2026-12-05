#!/bin/bash
# Copies the addon, and the addon of its spawn points, into the game's Interface/AddOns for
# testing: into WoW Forever's (_forever_), the only client it's for. Run from the repository
# root. Set WOW_ADDONS to install into another AddOns folder.
set -e

GAME="/mnt/c/Program Files (x86)/World of Warcraft"
ADDONS="${WOW_ADDONS:-$GAME/_forever_/Interface/AddOns}"

if [ ! -d "$ADDONS" ]; then
  echo "No AddOns folder at $ADDONS" >&2
  exit 1
fi

mkdir -p "$ADDONS/PetAtlas"
rsync -rt --delete PetAtlas.toc embeds.xml ./*.lua API Constants Data GUI Libs Locales "$ADDONS/PetAtlas/"
echo "$ADDONS/PetAtlas"

# The spawn points are an addon of their own (Questie's data, under its licence). PETATLAS_SPAWNS=0
# leaves it out, and removes it, to see PetAtlas without it.
if [ "${PETATLAS_SPAWNS:-1}" = "0" ]; then
  rm -rf "$ADDONS/PetAtlas_Spawns"
else
  mkdir -p "$ADDONS/PetAtlas_Spawns"
  rsync -rt --delete PetAtlas_Spawns/ "$ADDONS/PetAtlas_Spawns/"
  echo "$ADDONS/PetAtlas_Spawns"
fi
