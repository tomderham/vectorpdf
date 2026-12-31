#!/bin/bash
# Draws the website's pictures from the app as it is now, into site/images.
#
#   Scripts/make_site_pictures.sh [scene...]
#
# Scenes are the tests in Tests/PDFEngineTests/SitePictures.swift: linkPeek, crossDocument, search,
# anchors, compare, overlay, review, measure and redact. With none given, it draws them all.
#
# It opens real windows for a minute or so, without taking the focus, and captures only
# those. It needs a Retina display, permission for your terminal to record the screen (System
# Settings > Privacy & Security), and cwebp (brew install webp).
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
command -v cwebp >/dev/null || { echo "cwebp is required: brew install webp" >&2; exit 1; }

scenes=("$@")
[ ${#scenes[@]} -gt 0 ] || scenes=(linkPeek crossDocument search anchors compare overlay review measure redact)

Scripts/fetch_demo_pdfs.sh
swift build --build-tests

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/pictures"

# AppKit draws windows to suit the SDK that the running program says it was built with. SwiftPM's
# test runner says a newer one than VectorPDF does, and would draw a different toolbar, sidebar
# and tabs, so the scenes run in a small program that says the same as the app.
versions="$(vtool -show-build .build/debug/VectorPDF | awk '$1 == "minos" || $1 == "sdk" { print $2 }' | head -2 | paste -sd, -)"
developer="$(xcode-select -p)/Platforms/MacOSX.platform/Developer"
cat > "$work/host.c" <<'EOF'
#include <dlfcn.h>
#include <stdio.h>
int main(int argc, char **argv) {
    void *bundle = argc > 1 ? dlopen(argv[1], RTLD_LAZY | RTLD_FIRST) : 0;
    int (*run)(int, char **) = bundle ? (int (*)(int, char **))dlsym(bundle, "main") : 0;
    if (!run) { fprintf(stderr, "%s\n", dlerror()); return 1; }
    return run(argc, argv);
}
EOF
clang -w -Wl,-w -Wl,-platform_version,macos,"$versions" -framework AppKit \
    -rpath "$developer/Library/Frameworks" -rpath "$developer/usr/lib" -o "$work/host" "$work/host.c"
tests=("$root"/.build/debug/*.xctest/Contents/MacOS/*)
export tests_binary="${tests[0]}"

# Up to four scenes at once, each in its own process: they don't share windows or the focus.
draw() {
    if ! VECTORPDF_SITE_PICTURES="$1/pictures" "$1/host" "$tests_binary" --testing-library swift-testing \
            --no-parallel --filter "SitePictures/$2\(" > "$1/$2.log" 2>&1; then
        echo "$2 failed:" >&2
        grep -vE "sandbox_extension" "$1/$2.log" | tail -20 >&2
        return 1
    fi
    echo "Drew $2"
}
export -f draw
failed=0
printf '%s\n' "${scenes[@]}" | xargs -P 4 -I {} bash -c 'draw "$0" "$1"' "$work" {} || failed=1

out="$root/site/images"
for png in "$work"/pictures/*.png; do
    [ -e "$png" ] || { echo "Nothing was drawn. Check the scenes' names." >&2; exit 1; }
    name="$(basename "$png" .png)"
    cwebp -quiet -preset text -q 82 -m 6 "$png" -o "$out/$name.webp"
    # Link previews on other sites need a JPEG.
    if [ "$name" = link-peek-light ]; then
        sips -s format jpeg -s formatOptions 82 -Z 1200 "$png" --out "$out/og.jpg" >/dev/null
    fi
done
for video in "$work"/pictures/*.mp4; do
    [ -e "$video" ] && cp "$video" "$out/"
done
[ "$failed" = 0 ] || { echo "Some scenes failed; the others were drawn." >&2; exit 1; }
echo "The pictures are in site/images. Look at them before committing."
