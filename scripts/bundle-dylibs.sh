#!/bin/bash
#
# Copy the Homebrew libraries used by the app (MPFR, GMP) into the app bundle
# and change the references to @rpath, so that the app runs without Homebrew.
#
# Usage: scripts/bundle-dylibs.sh path/to/SwiFractal.app
#
set -euo pipefail

APP="$1"
EXE="$APP/Contents/MacOS/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Contents/Info.plist")"
FRAMEWORKS="$APP/Contents/Frameworks"
mkdir -p "$FRAMEWORKS"

# Libraries outside of the system, i.e. from Homebrew
external_deps() {
    otool -L "$1" | tail -n +2 | awk '{print $1}' | grep -E '^(/opt/homebrew|/usr/local)/' || true
}

# Mach-O files to process. Copied libraries are appended
queue=("$EXE")
i=0
while [ $i -lt ${#queue[@]} ]; do
    file="${queue[$i]}"
    i=$((i + 1))
    for dep in $(external_deps "$file"); do
        name=$(basename "$dep")
        target="$FRAMEWORKS/$name"
        if [ ! -f "$target" ]; then
            echo "Bundling $dep"
            cp -L "$dep" "$target"
            chmod u+w "$target"
            install_name_tool -id "@rpath/$name" "$target"
            queue+=("$target")
        fi
        install_name_tool -change "$dep" "@rpath/$name" "$file"
    done
done

# The app must find the libraries in Contents/Frameworks
if ! otool -l "$EXE" | grep -A2 LC_RPATH | grep -q "@executable_path/../Frameworks"; then
    install_name_tool -add_rpath "@executable_path/../Frameworks" "$EXE"
fi

# Libraries reference each other via @rpath (e.g. libmpfr -> libgmp)
for lib in "$FRAMEWORKS"/*.dylib; do
    [ -e "$lib" ] || continue
    if ! otool -l "$lib" | grep -A2 LC_RPATH | grep -q "@loader_path"; then
        install_name_tool -add_rpath "@loader_path" "$lib"
    fi
done

# Check: no references to Homebrew must remain
for file in "$EXE" "$FRAMEWORKS"/*.dylib; do
    [ -e "$file" ] || continue
    if [ -n "$(external_deps "$file")" ]; then
        echo "Error: $file still references Homebrew libraries:"
        external_deps "$file"
        exit 1
    fi
done

echo "Bundled libraries:"
ls -l "$FRAMEWORKS"
