#!/bin/bash
# Builds libVLC 3.0.24 for Windows x64 with no GPL code (lot W7, docs/WINDOWS_LICENSES.md §3).
#
# Runs inside VideoLAN's own build image for the 3.0 branch (registry.videolan.org/vlc-debian-win64-3.0, the tag named
# in VLC 3.0.24's extras/ci/gitlab-ci.yml), so the compiler is the one VideoLAN's win64 builds use. Follows
# extras/package/win32/build.sh of the 3.0.24 tag, with three differences:
#   - contrib in LGPL mode (`contrib/bootstrap --disable-gpl`): no aribb24, faad2, x264, postproc, ...;
#   - only the contribs that the 68 plugins DIPTV ships need are built (the list below), not the whole set;
#   - no GUI, no Lua, release mode.
#
# Usage: build-libvlc.sh <work dir holding vlc-3.0.24/> <output dir>
# Output: vlc-3.0.24/ (libvlc.dll, libvlccore.dll, AUTHORS.txt, COPYING.txt, plugins/...), licenses/<contrib>/...,
# contrib-sources/ (the exact source tarballs used), build-info.txt.
set -euxo pipefail

WORK=$(realpath "$1")
OUT=$(realpath -m "$2")
SRC=$WORK/vlc-3.0.24
TRIPLET=x86_64-w64-mingw32
JOBS=$(nproc)
mkdir -p "$OUT"
INFO=$OUT/build-info.txt
: > "$INFO"

# Contribs and their bootstrap flags: contribs.txt (also the CI cache key).
CONTRIBS=$(grep -v '^#' "$(dirname "$0")/contribs.txt" | grep '^packages:' | cut -d: -f2)
CONTRIB_FLAGS=$(grep -v '^#' "$(dirname "$0")/contribs.txt" | grep '^bootstrap:' | cut -d: -f2)

echo "image: ${VLC_IMAGE:-unknown}" >> "$INFO"
$TRIPLET-gcc --version | head -1 >> "$INFO"

# 1. Build tools VideoLAN's image may lack (autotools versions, meson, ...). Only the contribs need them.
if [ ! -f "$SRC/contrib/$TRIPLET/.w7-done" ]; then
  cd "$SRC/extras/tools"
  ./bootstrap
  make -j"$JOBS"
  export PATH="$PWD/build/bin:$PATH"
fi

# 2. Contribs, LGPL only. Same flags as build.sh for an msvcrt x64 build of VLC 3.0.
export USE_FFMPEG=1
CPPFLAGS_WIN="-D__MSVCRT_VERSION__=0x700 -D_WIN32_WINNT=0x0502 -DWINVER=0x0502"
mkdir -p "$SRC/contrib/contrib-win64"
cd "$SRC/contrib/contrib-win64"
if [ ! -f "$SRC/contrib/$TRIPLET/.w7-done" ]; then
  {
    printf '# Written by build-libvlc.sh\n'
    printf 'CPPFLAGS := %s\n' "$CPPFLAGS_WIN"
    printf 'CFLAGS := %s\n' "$CPPFLAGS_WIN"
    printf 'CXXFLAGS := %s\n' "$CPPFLAGS_WIN"
  } > config.mak
  # shellcheck disable=SC2086
  ../bootstrap --host=$TRIPLET --prefix=../$TRIPLET $CONTRIB_FLAGS 2>&1 | tee bootstrap.log
  grep -q 'Lesser GPL version 3' bootstrap.log
  make list
  make -j"$JOBS" $(for p in $CONTRIBS; do printf '.%s ' "$p"; done)
  touch "$SRC/contrib/$TRIPLET/.w7-done"
fi
# Licences, source tarballs and the proof that aribb24 is absent are kept inside the contrib prefix, so that a cached
# prefix (CI) brings them back without the contrib build trees.
META="$SRC/contrib/$TRIPLET/w7"
if [ ! -f "$META/contrib-info.txt" ]; then
  mkdir -p "$META/licenses" "$META/contrib-sources"
  {
    cat bootstrap.log
    echo "contrib packages built:"
    ls -a | grep -E '^\.[a-z0-9_-]+$' | grep -vE '^\.(sum|dep)-' | sed 's/^\./  /' | sort
  } > "$META/contrib-info.txt"
  # Proof 1: aribb24 was never fetched, built nor installed.
  # (find, not "ls | grep -q": with pipefail, grep leaving early makes ls fail and the test lie.)
  arib=$(find . "$SRC/contrib/$TRIPLET" "$SRC/contrib/tarballs" -maxdepth 2 -iname '*arib*' -print)
  if [ -n "$arib" ]; then
    echo "aribb24 present in the contribs: $arib" >&2
    exit 1
  fi
  echo "aribb24 in contribs: none (no .aribb24 stamp, no tarball, no source tree, nothing installed)" >> "$META/contrib-info.txt"
  # Licence files of each contrib, from its own source tree.
  for d in */; do
    d=${d%/}
    files=$(find "$d" -maxdepth 1 -type f \( -iname 'COPYING*' -o -iname 'LICENSE*' -o -iname 'LICENCE*' -o -iname 'COPYRIGHT*' -o -iname 'NOTICE*' -o -iname 'AUTHORS*' \) || true)
    if [ -n "$files" ]; then
      mkdir -p "$META/licenses/$d"
      cp $files "$META/licenses/$d/"
    fi
  done
  cp "$SRC"/contrib/tarballs/* "$META/contrib-sources/"
  ( cd "$META/contrib-sources" && sha256sum * ) >> "$META/contrib-info.txt"
fi
# The contrib build trees take gigabytes the VLC build needs: the first runs of W7 ended in a silent ld failure.
if [ -f "$SRC/contrib/$TRIPLET/.w7-done" ]; then
  find "$SRC/contrib/contrib-win64" -mindepth 1 -maxdepth 1 -type d -exec rm -rf {} +
fi
df -h "$WORK" | tail -1
cat "$META/contrib-info.txt" >> "$INFO"
rm -rf "$OUT/licenses" "$OUT/contrib-sources"
cp -r "$META/licenses" "$META/contrib-sources" "$OUT/"
# The compiler's runtime pieces linked into the DLLs: mingw-w64 (CRT, winpthreads) and libgcc (GCC Runtime Library
# Exception). Their terms, as the image's Debian packages state them.
mkdir -p "$OUT/licenses/toolchain"
for d in /usr/share/doc/mingw-w64-common /usr/share/doc/mingw-w64-x86-64-dev /usr/share/doc/gcc-mingw-w64-base \
         /usr/share/doc/gcc-mingw-w64-x86-64 /usr/share/doc/libwinpthread-dev; do
  if [ -f "$d/copyright" ]; then cp "$d/copyright" "$OUT/licenses/toolchain/$(basename "$d").copyright"; fi
done
ls /usr/share/doc | grep -i mingw >> "$INFO" || true

# 3. VLC itself: libvlc only, release. The release archive ships its generated configure: no autoreconf.
cd "$SRC"
mkdir -p win64 && cd win64
export PKG_CONFIG_LIBDIR="$SRC/contrib/$TRIPLET/lib/pkgconfig"
export CPPFLAGS="$CPPFLAGS_WIN" CFLAGS="$CPPFLAGS_WIN" CXXFLAGS="$CPPFLAGS_WIN"
../configure --host=$TRIPLET --with-contrib="../contrib/$TRIPLET" --prefix=/vlc \
  --disable-vlc --disable-qt --disable-skins2 --disable-lua --disable-nls --disable-update-check \
  --disable-a52 --disable-mad --disable-faad --disable-aribb24 --disable-aribb25 --disable-libmpeg2 \
  --disable-chromecast --disable-live555 --disable-vpx --disable-crystalhd \
  --enable-avcodec --enable-merge-ffmpeg --enable-flac --enable-dxva2 --enable-d3d11va \
  2>&1 | tee configure.out
grep -E '^(#define|/\* #undef) HAVE_ARIBB24' config.h >> "$INFO" || echo "HAVE_ARIBB24 not in config.h" >> "$INFO"
if grep -q '^#define HAVE_ARIBB24' config.h; then echo "aribb24 enabled" >&2; exit 1; fi
grep -E '^ARIBB24_(LIBS|CFLAGS) =' Makefile >> "$INFO" || true
# On failure, once more on one job and verbose: the first error then shows with its full command line.
if ! make -j"$JOBS"; then
  if ! make -j1 V=1; then
    # ld has failed with no message on some plugins (W7): show what the driver and the linker do.
    cd modules
    $TRIPLET-ld --version | head -1
    $TRIPLET-gcc -v 2>&1 | tail -3
    $TRIPLET-nm -A .libs/libchroma_copy.a 2>&1 | head -40 || true
    $TRIPLET-objdump -h .libs/libchroma_copy.a 2>&1 | head -40 || true
    rm -f libi420_nv12_plugin.la .libs/libi420_nv12_plugin*
    make V=1 libi420_nv12_plugin.la LDFLAGS="-v -Wl,--verbose -Wl,-t" 2>&1 | grep -v '^  \|^==\|^ *[A-Z_.]* *=\|^ *\*(\|^ *\.\|^ *}' | tail -80 || true
    exit 1
  fi
fi
rm -rf "$WORK/install"
make install DESTDIR="$WORK/install"
df -h "$WORK" | tail -1

# 4. Same layout as VideoLAN's win64 zip: everything under vlc-3.0.24/.
V="$OUT/vlc-3.0.24"
rm -rf "$V"
mkdir -p "$V/plugins"
cp "$WORK/install/vlc/bin/libvlc.dll" "$WORK/install/vlc/bin/libvlccore.dll" "$V/"
cp -r "$WORK/install/vlc/lib/vlc/plugins/." "$V/plugins/"
find "$V" -name '*.la' -delete
find "$V" -name '*.dll' -exec $TRIPLET-strip --strip-unneeded {} +
cp "$SRC/AUTHORS" "$V/AUTHORS.txt"
cp "$SRC/COPYING.LIB" "$V/COPYING.txt"
cp "$SRC/NEWS" "$V/NEWS.txt"
echo "plugins built: $(find "$V/plugins" -name '*.dll' | wc -l)" >> "$INFO"

# Proof 2: the TS demuxer imports nothing but VLC and Windows, and holds no aribb24 string.
$TRIPLET-objdump -p "$V/plugins/demux/libts_plugin.dll" | grep 'DLL Name' >> "$INFO"
# (VLC's own TS code knows ARIB descriptors without aribb24: a hit here is compared with VideoLAN's DLL by the job.)
hits=$(strings -a "$V/plugins/demux/libts_plugin.dll" | grep -i arib || true)
echo "libts_plugin.dll strings matching 'arib': ${hits:-none}" >> "$INFO"
