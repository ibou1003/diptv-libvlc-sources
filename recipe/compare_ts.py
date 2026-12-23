"""Shows that a TS demuxer DLL holds no aribb24 code, by comparison with VideoLAN's own build.

Usage: compare_ts.py <VideoLAN's libts_plugin.dll> <our libts_plugin.dll>

The markers are string literals of aribb24 1.0.3's own sources (src/decoder.c, src/parser.c, src/aribb24.c,
src/drcs.c). VLC's TS code has its own "ARIB" words (standard names, CDT tables) that do not depend on aribb24, so
they are not markers. The test is only meaningful if VideoLAN's DLL, which links aribb24, contains the markers:
the script fails otherwise, and fails if ours contains any.
"""

import sys

MARKERS = [
    b"arib decoder was created",
    b"arib decoder destroyed",
    b"arib parser was created",
    b"arib parser was destroyed",
    b"Mapping for hash[%s] is not found.",
    b"Mapping [%s=U+%04x] will be used.",
    b"could not load drcs conversion table",
    b"drcs_conv.ini",
]


def found(path: str) -> list[bytes]:
    data = open(path, "rb").read()
    return [m for m in MARKERS if m in data]


def main() -> int:
    official, ours = sys.argv[1], sys.argv[2]
    in_official, in_ours = found(official), found(ours)
    print(f"aribb24 markers in VideoLAN's libts_plugin.dll: {len(in_official)} of {len(MARKERS)}")
    for m in in_official:
        print(f"  {m.decode()}")
    print(f"aribb24 markers in our libts_plugin.dll: {len(in_ours)} of {len(MARKERS)}")
    for m in in_ours:
        print(f"  {m.decode()}")
    if not in_official:
        print("VideoLAN's DLL has no marker: the comparison proves nothing", file=sys.stderr)
        return 1
    if in_ours:
        print("our DLL contains aribb24 code", file=sys.stderr)
        return 1
    print("result: aribb24 is in VideoLAN's TS demuxer and not in ours")
    return 0


if __name__ == "__main__":
    sys.exit(main())
