#!/bin/bash
# Copies the addon into the game's Interface/AddOns for testing: into WoW Forever's (_forever_),
# the only client it's for. Run from the repository root. Set WOW_ADDONS to install into another
# AddOns folder.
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
