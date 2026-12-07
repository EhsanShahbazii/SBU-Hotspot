#!/usr/bin/env bash
set -euo pipefail

script_dir=$(cd "$(dirname "$0")" && pwd)
project=$(cd "$script_dir/.." && pwd)
output="$project/build/SBU Hotspot.app"
contents="$output/Contents"

mkdir -p "$contents/MacOS" "$contents/Resources/lib" "$project/build/module-cache"
cp "$project/app/Resources/Hotspot-Info.plist" "$contents/Info.plist"
cp "$project/scripts/sbu-hotspot.sh" "$contents/Resources/sbu-hotspot.sh"
cp "$project/scripts/lib/"*.sh "$contents/Resources/lib/"
chmod +x "$contents/Resources/sbu-hotspot.sh"

cd "$project"
npm run build
cp "$project/panel/panel.html" "$contents/Resources/panel.html"
cp "$project/build/panel.css" "$contents/Resources/panel.css"
cp "$project/build/panel.js" "$contents/Resources/panel.js"

architecture=$(uname -m)
