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
swift_sources=()
while IFS= read -r -d '' file; do
    swift_sources+=("$file")
done < <(find "$project/app/Sources" -name '*.swift' -print0 | sort -z)

/usr/bin/swiftc -parse-as-library -O -target "$architecture-apple-macosx14.0" \
    -module-cache-path "$project/build/module-cache" "${swift_sources[@]}" -o "$contents/MacOS/SBUHotspot"
/usr/bin/codesign --force --sign - "$output"
/usr/bin/codesign --verify --strict "$output"
printf '%s\n' "$output"

if [[ ${1:-} == --install ]]; then
    destination="$HOME/Applications/SBU Hotspot.app"
    if [[ -e $destination || -L $destination ]]; then
        printf 'An application already exists at destination: %s\n' "$destination" >&2
        exit 1
    fi
    mkdir -p "$HOME/Applications"
    /usr/bin/ditto "$output" "$destination"
    /usr/bin/codesign --verify --strict "$destination"
    "$destination/Contents/MacOS/SBUHotspot" --register-login
fi
