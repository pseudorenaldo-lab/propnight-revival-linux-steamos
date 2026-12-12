#!/usr/bin/env bash
# Builds the two release ZIPs into ./dist
set -eu
cd "$(dirname "$0")"
common=(install-propnight-revival.sh "Install Propnight Revival.desktop" "Uninstall Propnight Revival.desktop"
        AI-HELP.txt SAFETY-AND-PRIVACY.txt LICENSE)
rm -rf dist && mkdir -p dist
for kind in linux steamos; do
    dir="dist/build/propnight-revival-$kind"
    mkdir -p "$dir"
    cp "${common[@]}" "$dir/"
    # repo-only parts (download links, repo files, docs) don't belong in the package
    awk '/<!-- repo-only:start -->/{skip=1; next} /<!-- repo-only:end -->/{skip=0; next} !skip' README.md > "$dir/README.md"
    [ "$kind" = linux ] && cp STEP-BY-STEP-GUIDE-LINUX.txt "$dir/" || cp STEP-BY-STEP-GUIDE-STEAMOS.txt "$dir/"
    chmod 644 "$dir"/*
    chmod 755 "$dir"/*.sh "$dir"/*.desktop
    (cd dist/build && zip -qrX "../propnight-revival-$kind.zip" "propnight-revival-$kind")
done
rm -rf dist/build
ls -l dist
