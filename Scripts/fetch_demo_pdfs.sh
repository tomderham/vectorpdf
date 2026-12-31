#!/bin/bash
# Downloads the public reference PDFs shown in the website's pictures into docs/demo/pdfs/
# (untracked), named the way they should appear as tab titles.
#
#   FIPS 197  Advanced Encryption Standard (NIST, 2023 update). US Government work: public domain.
#   RFC 9110  HTTP Semantics; RFC 9111  HTTP Caching (IETF, 2022). IETF Trust: RFCs may be
#             reproduced in full.
set -euo pipefail

mkdir -p "$(dirname "$0")/../docs/demo"
cd "$(dirname "$0")/../docs/demo"
mkdir -p pdfs

fetch() {
    local url="$1" name="$2" sha="$3"
    local out="pdfs/$name"
    if [ ! -f "$out" ]; then
        echo "Downloading $name"
        curl -fsSL --retry 2 -o "$out.part" "$url"
        mv "$out.part" "$out"
    fi
    local actual
    actual="$(shasum -a 256 "$out" | cut -d' ' -f1)"
    if [ "$actual" != "$sha" ]; then
        # Publishers occasionally regenerate PDFs; the places SitePictures.swift scrolls to may shift.
        echo "warning: $name checksum changed ($actual). Check the pictures." >&2
    fi
}

fetch "https://nvlpubs.nist.gov/nistpubs/FIPS/NIST.FIPS.197-upd1.pdf" \
      "FIPS 197 AES.pdf" 62c86eb567f13edb8f71826e985da870b04ef6381634f303cdb16e84d47becd1
fetch "https://www.rfc-editor.org/rfc/rfc9110.pdf" \
      "RFC 9110 HTTP Semantics.pdf" 60b30efa1048900833d1758440247fe8ac85a3134f2327388dcb24e07d814c89
fetch "https://www.rfc-editor.org/rfc/rfc9111.pdf" \
      "RFC 9111 HTTP Caching.pdf" 2663227a94ec8a81892a02f5697fc15c578571cdee96407adb5c60a60236c76f

echo "Demo PDFs are in $(pwd)/pdfs"
