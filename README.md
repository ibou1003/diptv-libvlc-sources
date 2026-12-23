# libVLC 3.0.24 for Windows x64, LGPL build: corresponding source

This repository holds the complete corresponding source of the libVLC build shipped with **DIPTV for Windows**
(DialloGeo), starting with version 0.1.40. DIPTV itself is not open source; libVLC is a separate library, used
under the GNU Lesser General Public License, and this repository is how we meet its source obligation.

## Downloads

Release [`libvlc-3.0.24-lgpl-36`](../../releases/tag/libvlc-3.0.24-lgpl-36):

| File | What it is | SHA-256 |
|---|---|---|
| `vlc-3.0.24.tar.xz` | VLC 3.0.24 source, unmodified, as published by VideoLAN | `e7cab503d1d7d5849b89d2cf0e1ee60d0ef6d012407791b644b9cfc0cc225fdf` |
| `vlc-3.0.24-contrib-sources.tar` | The 28 third-party source tarballs the build used, unmodified (each matches VLC's own `contrib/src/*/SHA512SUMS`) | `9e6346f895db6f5eb8666ea6d0014c9c4fa6fe4cb24c832d78081e8617752afb` |
| `libvlc-3.0.24-win64-lgpl.zip` | The resulting binaries, as shipped in DIPTV | `e6843cff119a081145e8f7504a7a6b16556105202ff9a602458bfb5030d39986` |
| `build-info.txt` | Log extract of the build: toolchain, contribs, configuration, checks | `b14b9c259497a69d83e768ff3153d4fbc90623322438e254550bf7588e88f8a8` |

The same hashes are in [`SHA256SUMS`](SHA256SUMS).

## How it was built

- No change to the VLC source: only configuration.
- Toolchain: VideoLAN's own image `registry.videolan.org/vlc-debian-win64-3.0:20260820114402` (mingw-w64, GCC 6.4.0).
- VLC's contribs in LGPL mode: `contrib/bootstrap --disable-gpl --enable-ad-clauses`, limited to the packages listed
  in [`recipe/contribs.txt`](recipe/contribs.txt). No GPL library is built: in particular **aribb24**, faad2,
  x264/x265 and postproc are left out.
- Script: [`recipe/build-libvlc.sh`](recipe/build-libvlc.sh). CI job that runs it: [`ci/libvlc-job.yml`](ci/libvlc-job.yml).
- DIPTV ships only the plugins listed in [`plugins-allowed.txt`](plugins-allowed.txt).

To rebuild, with Docker:

```bash
mkdir w && cd w
tar xJf vlc-3.0.24.tar.xz
mkdir -p vlc-3.0.24/contrib/tarballs && tar xf vlc-3.0.24-contrib-sources.tar --strip-components=1 -C vlc-3.0.24/contrib/tarballs
docker run --rm -v "$PWD:/w" -v "/path/to/this/repo/recipe:/s:ro" --user root \
  registry.videolan.org/vlc-debian-win64-3.0:20260820114402 bash /s/build-libvlc.sh /w /w/out
```

## Replacing libVLC in DIPTV

The LGPL lets you run DIPTV with a modified libVLC:

- **MSI install**: replace `libvlc.dll`, `libvlccore.dll` and the `plugins` folder in DIPTV's install folder.
- **Microsoft Store package** (read-only folder): Settings › About › libVLC › "Use my own libVLC…", then choose a
  folder holding `libvlc.dll`, `libvlccore.dll` and `plugins` (x64, libVLC 3.x). DIPTV uses it at the next start and
  falls back to its own libVLC if yours fails to load.

## Licences

libVLC and its contribs keep their own licences (LGPL 2.1 or later, LGPL 3, and the permissive licences listed in
DIPTV's Settings › About › Licences). The scripts and lists in this repository are provided under the GNU LGPL 2.1
or later, like libVLC.

Questions: open an issue in this repository.
