"""Audit: does any cut land inside a word?

Every boundary must sit between two words, never inside one. A cut inside a word
splits it across two files, and the listener hears half a word at the end of one
ayah and half at the start of the next.

The word spans come from <build>/NNN/words.json (the aligned ASR words the surah was
built from); the cut times come from report.csv, which is the record the files were
cut from. A boundary whose time is strictly inside a span - further than --margin
past the span's start and before its end - is reported.

usage: boundary_audit.py --build build [--surahs 019,026] [--margin 0.03]
"""
import argparse
import csv
import json
import os
import sys


def load(build, surah):
    rep = os.path.join(build, surah, "report.csv")
    wj = os.path.join(build, surah, "words.json")
    if not (os.path.exists(rep) and os.path.exists(wj)):
        return None
    rows = []
    for r in csv.DictReader(open(rep, newline="", encoding="utf-8")):
        try:
            rows.append((int(r["boundary"]), float(r["time"])))
        except (KeyError, TypeError, ValueError):
            continue
    rows.sort()
    data = json.load(open(wj, encoding="utf-8"))
    spans = data.get("spans") or data.get("words") or []
    spans = [(float(s), float(e), str(tk)) for s, e, tk in spans]
    return rows, spans


def audit(build, surah, margin):
    got = load(build, surah)
    if got is None:
        return None
    rows, spans = got
    if not rows:
        return []
    last = rows[-1][0]
    hits = []
    for k, t in rows:
        if k == 0 or k == last:
            continue
        for s, e, tk in spans:
            if s + margin <= t < e:
                hits.append((surah, k, round(t, 3), tk, round(s, 3), round(e, 3)))
                break
    return hits


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--build", required=True)
    ap.add_argument("--surahs", default="")
    ap.add_argument("--margin", type=float, default=0.03)
    args = ap.parse_args()
    wanted = [x.strip().zfill(3) for x in args.surahs.split(",") if x.strip()]
    dirs = []
    for name in sorted(os.listdir(args.build)):
        d = os.path.join(args.build, name)
        if not os.path.isdir(d) or not (len(name) == 3 and name.isdigit()):
            continue
        if wanted and name not in wanted:
            continue
        dirs.append(name)
    total = 0
    checked = 0
    for s in dirs:
        hits = audit(args.build, s, args.margin)
        if hits is None:
            continue
        checked += 1
        for h in hits:
            print("INSIDE_WORD surah %s boundary %d at %.3fs word %r span %.3f-%.3f" % h)
            total += 1
    print("\ncuts inside a word: %d across %d surahs" % (total, checked))
    return 0 if total == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
