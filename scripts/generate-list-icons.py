#!/usr/bin/env python3
"""Regenerate the offline list picker from Unicode data. No Windows assets.

Provide a directory containing these four files. The app builds offline from
the checked-in result. Keep the Unicode license alongside the generated data.
"""
import argparse
from hashlib import sha256
import json
import subprocess
from pathlib import Path
import xml.etree.ElementTree as ET

UCD = "https://www.unicode.org/Public/emoji/"
CLDR = "https://raw.githubusercontent.com/unicode-org/cldr/release-35-1/common/"
INPUTS = {
    "emoji-test.txt": (UCD + "11.0/emoji-test.txt", "933b90ec6dad907c32beab9f7f1002d3c4f4a1918cdd24cf75835c62eb367cbd"),
    "emoji12.txt": (UCD + "12.0/emoji-test.txt", "93b5476b4d3b5381a57336c138bcabb1a53a4288d604249535b0a694a0030db7"),
    "annotations35-1.xml": (CLDR + "annotations/en.xml", "4b4e5b0ea62eda486d68ac3a2e7b1e6d225bafa6ed016ae7c37973459d17f291"),
    "annotationsDerived35-1.xml": (CLDR + "annotationsDerived/en.xml", "30b6c40da4f1db1ed520cafbd5ac128455a402a54b8e0e563e48ecf2b9f8fd40"),
}


def read(directory, name):
    url, digest = INPUTS[name]
    path = directory / name
    if not path.is_file() or sha256(path.read_bytes()).hexdigest() != digest:
        raise SystemExit(f"Expected {name} from {url} ({digest})")
    return path.read_text(encoding="utf-8")


def emoji(text):
    for line in text.splitlines():
        if line.startswith("# group: "):
            group = line[9:].replace(" & ", "And").replace(" ", "")
        elif not line.startswith("#") and "; fully-qualified" in line:
            yield "".join(chr(int(c, 16)) for c in line.split(";")[0].split()), group


def variants(icon, known):
    if icon in ("🛀", "🛌"):
        return []
    # Insert the modifier after the first person, before any joiner.
    rest = icon[1:].removeprefix("\ufe0f")
    values = [icon[0] + tone + rest for tone in "🏻🏼🏽🏾🏿"]
    extra = {"💪": ["🦾"], "🦵": ["🦿"]}
    return [v for v in values if v in known] + extra.get(icon, [])


def make_catalog(directory):
    # The pinned grouping uses the Emoji 11 repertoire in Emoji 12 order.
    old = dict(emoji(read(directory, "emoji-test.txt")))
    current = dict(emoji(read(directory, "emoji12.txt")))
    groups = {}
    for icon, group in current.items():
        if icon not in old or icon == "🗾" or any(c in icon for c in "🏻🏼🏽🏾🏿"):
            continue
        if group == "Flags" and icon not in ("🏁", "🚩", "🏴", "🏳️", "🏳️‍🌈", "🏴‍☠️"):
            continue
        if group == "SmileysAndEmotion":
            group = "PeopleAndBody"
        groups.setdefault(group, []).append(icon)
    people = groups["PeopleAndBody"]
    for icon in ("👱‍♀️", "👱‍♂️"):
        people.remove(icon)
        people.insert(people.index("🧓"), icon)
    names, words = {}, {}
    for name in ("annotations35-1.xml", "annotationsDerived35-1.xml"):
        for node in ET.fromstring(read(directory, name)).iter("annotation"):
            target = names if node.get("type") == "tts" else words
            target[node.get("cp")] = node.text.replace(" | ", ",")
    groups_order = ["PeopleAndBody", "AnimalsAndNature", "FoodAndDrink", "Activities",
                    "TravelAndPlaces", "Objects", "Symbols", "Flags"]
    by_icon = {icon: key for key in groups_order for icon in groups[key]}
    # Search includes sequences that do not appear in the category grid.
    for icon in list(by_icon) + [g for g in current if g not in by_icon]:
        key = icon.replace("\ufe0f", "")
        row = dict(glyph=icon, label=names[key], keywords=words[key])
        if icon in by_icon:
            row["group"] = by_icon[icon]
            tones = variants(icon, current)
            if tones:
                row["tones"] = tones
        yield row


def compare(net, path):
    pin = "b4c6ce0533d97a83ac60b3f542e4bbab5270cf59"
    catalog = f"{pin}:client/Windows/Resources/EmojiCatalog.json"
    reference = json.loads(subprocess.check_output(["git", "-C", net, "show", catalog]))
    expected = [(group["key"], item["key"], item.get("skin", []))
                for group in reference for item in group["items"]]
    local = json.loads(path.read_text(encoding="utf-8"))
    actual = [(row["group"], row["glyph"], row.get("tones", [])) for row in local if "group" in row]
    if [(g, i) for g, i, _ in actual] != [(g, i) for g, i, _ in expected]:
        raise SystemExit("List icon keys, order or groups differ from the pin.")
    print(f"{len(actual)} ordered keys in {len(reference)} categories agree.")
    differences = [(a[1], a[2], b[2]) for a, b in zip(expected, actual) if a[2] != b[2]]
    for icon, windows, mac in differences:
        print(f"Tone difference for {icon}  Windows {windows}  Mac {mac}")
    print(f"{len(differences)} of {sum(bool(v) for _, _, v in actual)} variant rows differ.")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    action = parser.add_mutually_exclusive_group(required=True)
    action.add_argument("--unicode", type=Path, help="directory with the four pinned Unicode files")
    action.add_argument("--compare", type=Path, help="compare category and variant rows with TaskovskyNet")
    parser.add_argument("--out", type=Path, default=Path("Sources/TaskovskySync/ListIcons/catalog.json"))
    args = parser.parse_args()
    if args.compare:
        compare(args.compare, args.out)
        return
    rows = [json.dumps(row, ensure_ascii=False) for row in make_catalog(args.unicode)]
    args.out.write_text("[\n" + ",\n".join(rows) + "\n]\n", encoding="utf-8")


if __name__ == "__main__":
    main()
