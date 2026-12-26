# ChromaGlass downloads

The files the ChromaGlass apps and [chromaglass.art](https://chromaglass.art) fetch: the Mac
installers, the feeds installed copies read to find a new version, the TV apps' loops and
the sample films. They are on the [Releases](https://github.com/jstevoh/chromaglass-releases/releases)
page. There is no source code here.

**Get the Mac app** (Apple silicon, macOS 26 or newer):
[ChromaGlass-Native-mac-arm64.dmg](https://github.com/jstevoh/chromaglass-releases/releases/download/native-feed/ChromaGlass-Native-mac-arm64.dmg).
Open it and drag ChromaGlass Native into Applications. It finds its own new versions.

## Copyright and terms

The downloads are © 2026 Plum Tree Art LLC. Using ChromaGlass is covered by its
[Terms of Service](https://chromaglass.art/terms.html) and
[Privacy Policy](https://chromaglass.art/privacy.html).

The apps contain open source software and NDI® software that belong to others and keep
their own licences: see `THIRD-PARTY-NOTICES.txt` beside each app's release.

Questions: support@chromaglass.art

## For maintainers

`.github/workflows/copy.yml` copies the downloads here from where they are built, and checks each
file against its SHA-256. It runs every hour for the live Mac version, and by
hand from the Actions tab for anything else.
