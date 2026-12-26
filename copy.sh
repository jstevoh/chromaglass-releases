#!/usr/bin/env bash
# The work of .github/workflows/copy.yml, which says what it does and why.
set -euo pipefail
: "${SOURCE:?}" "${GH_REPO:?}" "${TAGS:?}"
from="https://github.com/$SOURCE/releases/download"
here="https://github.com/$GH_REPO/releases/download"
# Left for the runner to throw away with itself: nothing here deletes a file.
work="$(mktemp -d)"
say() { echo "$*"; [ -z "${GITHUB_STEP_SUMMARY:-}" ] || echo "$*" >> "$GITHUB_STEP_SUMMARY"; }
die() { echo "::error::$*"; exit 1; }
sum() { echo "sha256:$(sha256sum "$1" | cut -d' ' -f1)"; }
# A release of this repository by its name, a draft included (GitHub's by-tag address
# does not answer for a draft).
find_here() { gh api "repos/$GH_REPO/releases?per_page=100" --jq "[.[] | select(.tag_name == \"$1\")][0] // empty"; }
digest_here() { find_here "$1" | jq -r --arg n "$2" '.assets[] | select(.name == $n) | .digest'; }

# put <tag> <file>: the file is on the release with these bytes, uploaded if it was not.
put() {
  local tag="$1" file="$2" name want got
  name="$(basename "$file")"; want="$(sum "$file")"
  got="$(digest_here "$tag" "$name")"
  if [ "$got" != "$want" ]; then
    gh release upload "$tag" "$file" --clobber
    # The digest can lag the upload by a moment.
    for _ in 1 2 3 4 5; do
      got="$(digest_here "$tag" "$name")"
      [ "$got" != "$want" ] || break
      sleep 3
    done
  fi
  [ "$got" = "$want" ] || die "$tag/$name arrived as '$got', not $want"
  say "- $tag/$name $want"
}
# The feed names this repository's copy of the .zip instead of the other one's.
retarget() {
  sed -i "s#$from/#$here/#g" "$1"
  grep -q "url=\"$here/" "$1" || die "$1 does not name this repository after the rewrite"
}

curl -fsSL "$from/native-feed/appcast.xml" -o "$work/feed.xml"
live="$(sed -n 's#.*<sparkle:version>\(.*\)</sparkle:version>.*#\1#p' "$work/feed.xml")"
[[ "$live" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "the feed names no version"

for tag in $TAGS; do
  [ "$tag" != live ] || tag="native-v$live"
  mkdir -p "$work/$tag"
  gh api "repos/$SOURCE/releases/tags/$tag" > "$work/$tag.json" || die "no published release $tag"
  title="$(jq -r .name "$work/$tag.json")"
  flags=(--latest=false)
  case "$tag" in
    native-v*)
      notes="$title for the Mac (Apple silicon, macOS 26 or newer). Download **ChromaGlass-Native-mac-arm64.dmg**, open it and drag ChromaGlass Native into Applications. It finds its own new versions." ;;
    desktop-v*)
      notes="$title (Apple silicon), the earlier app. Download **ChromaGlass-mac-arm64.dmg**, open it and drag ChromaGlass into Applications."
      flags=(--latest) ;;
    tv-loops-*)
      notes="The calm loops the TV apps play, served at https://chromaglass.art/loops/"
      flags=(--latest=false --prerelease) ;;
    tv-films-*)
      notes="The sample films the TV apps and the site play, served at https://chromaglass.art/films/"
      flags=(--latest=false --prerelease) ;;
    *) die "copy.sh does not know what $tag is" ;;
  esac
  [ -n "$(find_here "$tag")" ] || gh release create "$tag" --draft --target main --title "$title" --notes "$notes"
  while IFS=$'\t' read -r -u 3 name digest; do
    if [[ "$tag" == tv-* && ( "$name" == test-* || "$name" =~ -20[0-9][0-9]-[0-9][0-9]\. ) ]]; then continue; fi
    # Already here, byte for byte: nothing to fetch. (The feed is rewritten, so its bytes differ by design.)
    if [ "$(digest_here "$tag" "$name")" = "$digest" ]; then say "- $tag/$name already here"; continue; fi
    curl -fsSL --retry 4 "$from/$tag/$name" -o "$work/$tag/$name"
    [ "$(sum "$work/$tag/$name")" = "$digest" ] || die "$tag/$name did not download whole"
    [ "$name" != appcast.xml ] || retarget "$work/$tag/$name"
    put "$tag" "$work/$tag/$name"
  done 3< <(jq -r '.assets[] | [.name, .digest] | @tsv' "$work/$tag.json")
  case "$tag" in native-v*|desktop-v*) put "$tag" THIRD-PARTY-NOTICES.txt ;; esac
  if [[ "$tag" == desktop-v* ]]; then
    # Electron's own notices, which the packed app does not carry: from Electron's release of the version inside.
    electron="$(sed -n 's/^  - Electron \([0-9.]*\) and Chromium.*/\1/p' THIRD-PARTY-NOTICES.txt)"
    curl -fsSL --retry 4 "https://github.com/electron/electron/releases/download/v$electron/electron-v$electron-darwin-arm64.zip" -o "$work/electron.zip"
    unzip -p "$work/electron.zip" LICENSE > "$work/LICENSE.electron.txt"
    unzip -p "$work/electron.zip" LICENSES.chromium.html > "$work/LICENSES.chromium.html"
    put "$tag" "$work/LICENSE.electron.txt"
    put "$tag" "$work/LICENSES.chromium.html"
  fi
  gh release edit "$tag" --draft=false "${flags[@]}"
  say "**$tag** is published"
done

# The feed last, and only to a version whose files are here.
[ "$(find_here "native-v$live" | jq -r '.draft')" = false ] || die "native-v$live is not published here, so the feed stays where it is"
[ -n "$(find_here native-feed)" ] || gh release create native-feed --draft --target main --title "ChromaGlass Native: update feed" \
  --notes "The feed that installed copies of ChromaGlass Native read, and the newest download under a name that never changes."
mkdir "$work/feed"
cp "$work/feed.xml" "$work/feed/appcast.xml"
retarget "$work/feed/appcast.xml"
curl -fsSL --retry 4 "$from/native-feed/ChromaGlass-Native-mac-arm64.dmg" -o "$work/feed/ChromaGlass-Native-mac-arm64.dmg"
put native-feed "$work/feed/ChromaGlass-Native-mac-arm64.dmg"
put native-feed THIRD-PARTY-NOTICES.txt
put native-feed "$work/feed/appcast.xml"
gh release edit native-feed --draft=false --latest=false --prerelease
say "The feed here names $live"

# As anyone would fetch them, with no token.
zip="$(sed -n "s#.*url=\"\($here/[^\"]*\)\".*#\1#p" "$work/feed/appcast.xml")"
for url in "$here/native-feed/appcast.xml" "$here/native-feed/ChromaGlass-Native-mac-arm64.dmg" "$zip"; do
  code="$(curl -sL -r 0-99 -o /dev/null -w '%{http_code}' "$url")"
  [ "$code" = 206 ] || die "$url answered $code to a signed-out reader"
done
say "A signed-out reader can fetch the feed, the .dmg and the .zip it names"
