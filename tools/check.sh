#!/bin/bash
# Simulates robot and pets: every form and trick, hours of roaming, fights, notifications. Opens no window.
set -euo pipefail
cd "$(dirname "$0")/.."
BIN=$(mktemp -d); trap 'rm -rf "$BIN"' EXIT
LOGIC=(SetNhi/{Clearing,Comedy,Wits,Performer,Rogue,Battle,Party,Presence,Director,RobotBrain,RobotForm,PetBrain,PetMind,PetSprites,Duo,Encounters,Ball,Lines,BadgeWatcher,DeleteWatcher,Happening,FX,Foe,Reminders,ServerWatcher,FileHelper,SystemWatcher,WindowLedges}.swift)
STATUS=0
for part in robot_check pets_check meet_check battle_check show_check clear_check fun_check; do
  (xcrun --sdk macosx swiftc -parse-as-library -swift-version 5 -O "${LOGIC[@]}" "tools/$part.swift" -o "$BIN/$part" && "$BIN/$part") > "$BIN/$part.log" 2>&1 &
done
for job in $(jobs -p); do wait "$job" || STATUS=1; done
for part in robot_check pets_check meet_check battle_check show_check clear_check fun_check; do echo "== $part"; cat "$BIN/$part.log"; done
exit $STATUS
