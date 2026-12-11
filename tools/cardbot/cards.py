"""K-POPPED! card tools: the parts of the card bot that don't need Discord.

  crop_card(image_bytes, shift)      -> PNG bytes, 720x900 (4:5), ready to upload
  find_group(repo, name)             -> the group's Songs file (src/server/Songs/**/<group>.luau)
  find_album(text, album)            -> (album id, name, members) or None
  add_album(text, group, name, ...)  -> the Songs file text with a new album added
  match_member(members, name)        -> the album's member name for a filename / typed name
  set_art(text, album_id, member, id)-> the Songs file text with Art[member] set
  assign_photos(album, names, block) -> each photo's card for a soloist's era (Versions)
  assign_bands(members, names, block) -> each photo's rarity band in a group's album (3 photos a member)
  square_art(image_bytes) / set_pack_art(text, id) / pack_art_path(repo, group)   group cover art
  set_album_cover(text, album_id, id) / cover_path(repo, group, album)            an album's own cover
  find_album_art(group, album, year, ...) -> the album's cover from Spotify / iTunes / Deezer, or None
  pinterest_search(member, group, album) -> Pinterest pins that name the member / album (gallery-dl)
  art_id(block, key) / asset_thumb(asset_id)   a card's current art id, and its picture from Roblox
  upload_image(api_key, group_id, png) / poll_operation(api_key, op_id)   (Open Cloud; poll with the
                                     key that uploaded: an operation belongs to its key's account)
  card_path(repo, group, album, member) -> where the crop is kept (assets/Photocards/…)

Card ids are album:member:rarity, and the member part comes from the album's Members names
(Modules/Library/Albums.MemberKey), so this never renames a member or an album that's already
there: it only fills in Art and adds new albums.

A soloist's album has `Versions = 5` (Songs/init.luau): its cards are "IU", "IU 2" … "IU 5",
each its own Art entry. Photos just named after the soloist fill the empty versions in order;
"IU 3.jpg" (or "IU 1") picks one, and replaces its art if it has some.

A group member can have three photos in an album (4 Dec 2026, AlbumConstants.ART_BANDS in the
game): Art["HAEWON"] the decent one, for Standard / Selca / Store Benefit; Art["HAEWON|High"] for
Lucky Draw / Fansign / Signed Polaroid; Art["HAEWON|One"] for her One of One. Same card ids:
the game just shows the band's photo. Photos named "Haewon.jpg" fill her empty bands in that
order; "Haewon high", "Haewon one" (or "Haewon 2", "Haewon 3", "Haewon low", "Haewon 1") pick one.

Run it on its own to check a group and album without Discord:
    python tools/cardbot/cards.py "TREASURE" "REBOOT"
    python tools/cardbot/cards.py --art "TWS" "Sparkling Blue"     (the cover it would find)
"""

from __future__ import annotations

import io
import json
import re
import subprocess
import sys
import time
from pathlib import Path

import requests
from PIL import Image, ImageFilter, ImageOps

CARD_W, CARD_H = 720, 900
INSET = 0.025  # trims the rounded corners / edge of a scanned photocard
TOP = 0.02  # how far down the crop starts (cards keep the head and crown in frame)
OPEN_CLOUD = "https://apis.roblox.com/assets/v1"
DISPLAY_NAME = "K-POPPED card art"  # never put numbers in asset names (moderation)
DESCRIPTION = "K-POPPED! photocard art"


# [[ Images ]]

def crop_card(data: bytes, shift: float = 0.0) -> bytes:
    """A photo (or a photocard scan) -> a 720x900 PNG.

    Trims INSET off every edge, takes the biggest 4:5 box (centred across, starting TOP down;
    `shift` moves it down by that fraction of the photo's height, negative moves it up), scales
    it with Lanczos and sharpens gently when the source was small. No AI upscaling: that got
    cards rejected."""
    im = ImageOps.exif_transpose(Image.open(io.BytesIO(data))).convert("RGB")
    w, h = im.size
    ix, iy = int(w * INSET), int(h * INSET)
    left, top, right, bottom = ix, iy, w - ix, h - iy
    aw, ah = right - left, bottom - top
    if aw * 5 / 4 <= ah:  # tall: full width, pick the height
        cw, ch = aw, int(aw * 5 / 4)
    else:  # wide: full height, pick the width (centred)
        ch, cw = ah, int(ah * 4 / 5)
    x = left + (aw - cw) // 2
    y = top + int(h * (TOP + shift))
    y = max(top, min(y, bottom - ch))
    card = im.crop((x, y, x + cw, y + ch)).resize((CARD_W, CARD_H), Image.LANCZOS)
    if cw < CARD_W:
        card = card.filter(ImageFilter.UnsharpMask(radius=2, percent=60, threshold=2))
    out = io.BytesIO()
    card.save(out, "PNG", optimize=True)
    return out.getvalue()


TAG_COLOURS = {"new": (167, 233, 184), "current": (158, 216, 245), "moved": (255, 224, 122), "empty": (140, 134, 160)}


def preview_sheet(cards: list[tuple[str, bytes | None]], tags: list[str] | None = None, numbered: bool = False) -> bytes:
    """Small previews side by side (5 a row), for the Discord check. `numbered` puts #1, #2 …
    before each label (the swap picker's numbers); `tags` adds a coloured line under it: "new"
    (uploads), "current" (its art now), "moved" (art it already has, from another card) or "empty"
    (no photo: shown as a grey card). A png that isn't 4:5 (a Roblox thumbnail) is fitted, not stretched."""
    from PIL import ImageDraw

    tw, th = 180, 225
    label = 40 if tags else 26
    cols = min(5, len(cards)) or 1
    rows = (len(cards) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * (th + label)), (30, 27, 46))
    draw = ImageDraw.Draw(sheet)
    for i, (name, png) in enumerate(cards):
        x, y = (i % cols) * tw, (i // cols) * (th + label)
        if png:
            im = Image.open(io.BytesIO(png)).convert("RGB")
            if abs(im.width * 5 - im.height * 4) > im.width // 10:
                im.thumbnail((tw, th))
                sheet.paste(im, (x + (tw - im.width) // 2, y + (th - im.height) // 2))
            else:
                sheet.paste(im.resize((tw, th)), (x, y))
        else:
            draw.rectangle((x + 4, y + 4, x + tw - 5, y + th - 5), fill=(52, 48, 70), outline=(90, 86, 110), width=2)
            draw.text((x + tw // 2 - 18, y + th // 2 - 6), "empty", fill=(140, 134, 160))
        text = (f"#{i + 1} " if numbered else "") + band_label(name)
        draw.text((x + 6, y + th + 6), text[:26], fill=(251, 247, 240))
        if tags:
            tag = tags[i]
            draw.text((x + 6, y + th + 21), tag, fill=TAG_COLOURS.get(tag, (251, 247, 240)))
    out = io.BytesIO()
    sheet.save(out, "PNG")
    return out.getvalue()


# [[ Names ]]

ACCENTS = str.maketrans({"É": "e", "é": "e", "È": "e", "è": "e", "Á": "a", "á": "a", "Í": "i", "í": "i", "Ó": "o", "ó": "o", "Ú": "u", "ú": "u", "Ü": "u", "ü": "u", "Ö": "o", "ö": "o", "Ä": "a", "ä": "a"})


def member_key(name: str) -> str:
    """Albums.MemberKey: "Jung Kook" -> "jungkook", "ROSÉ" -> "rose", "I.N" -> "in"."""
    return re.sub(r"[^0-9a-z]", "", name.translate(ACCENTS).lower())


def match_member(members: list[str], name: str) -> str | None:
    """The album's member name for a typed or file name ("Haruto", "haruto_2.jpg" -> "HARUTO")."""
    stem = re.sub(r"\.(png|jpe?g|webp|gif|bmp)$", "", name, flags=re.I)
    key = member_key(stem)
    for m in members:
        if member_key(m) == key:
            return m
    # "haruto2", "haruto_hq": a member key at the start of the name (longest wins)
    hits = [m for m in members if member_key(m) and key.startswith(member_key(m))]
    return max(hits, key=lambda m: len(member_key(m))) if hits else None


def slug(s: str) -> str:
    return re.sub(r"-+", "-", re.sub(r"[^0-9a-z]+", "-", s.translate(ACCENTS).lower())).strip("-")


# [[ Rarity bands (a group member's 3 photos) ]]

BANDS = ["", "High", "One"]  # Art["HAEWON"], Art["HAEWON|High"], Art["HAEWON|One"]
BAND_NAMES = {"": "low rarities", "High": "Lucky Draw · Fansign · Polaroid", "One": "One of One"}
_BAND_WORDS = {"low": "", "1": "", "high": "High", "2": "High", "rare": "High", "one": "One", "3": "One",
               "oneofone": "One", "1of1": "One"}


def band_key(member: str, band: str) -> str:
    return member if band == "" else f"{member}|{band}"


def split_band(key: str) -> tuple[str, str]:
    """ "HAEWON|High" -> ("HAEWON", "High"); "HAEWON" -> ("HAEWON", "")."""
    member, _, band = key.partition("|")
    return member, band


def band_label(key: str) -> str:
    member, band = split_band(key)
    return member if not band else f"{member} · {'1 of 1' if band == 'One' else 'high'}"


def assign_bands(members: list[str] | None, names: list[str], block: str) -> tuple[list[str | None], str | None]:
    """Each photo's Art key in a group's album: "Haewon high.jpg" / "Haewon 2" -> "HAEWON|High",
    "Haewon one" / "Haewon 3" -> "HAEWON|One", "Haewon low" / "Haewon 1" -> "HAEWON"; plain
    "Haewon.jpg" takes her first band with no art (low, high, One of One) that no other photo
    took. `members` None = a new album (the names make the members). A None key = not a member."""
    picked: list[str | None] = [None] * len(names)
    taken: set[str] = set()
    later = []
    for i, name in enumerate(names):
        stem = re.sub(r"\.(png|jpe?g|webp|gif|bmp)$", "", name, flags=re.I).replace("_", " ").strip()
        words = stem.rsplit(" ", 1)
        band = None
        if len(words) == 2 and words[1].lower() in _BAND_WORDS:
            stem, band = words[0], _BAND_WORDS[words[1].lower()]
        person = match_member(members, stem) if members is not None else stem.upper()
        if not person:
            continue
        if band is not None:
            key = band_key(person, band)
            if key in taken:
                return picked, f"Two photos are for {band_label(key)}."
            picked[i] = key
            taken.add(key)
        else:
            later.append((i, person))
    for i, person in later:
        free = [band_key(person, b) for b in BANDS if band_key(person, b) not in taken and not has_art(block, band_key(person, b))]
        if not free:
            return picked, (f"{person} already has all 3 photos (or other photos took them). Name one "
                            f"\"{person.title()} high\" (or low / one) to replace it.")
        picked[i] = free[0]
        taken.add(free[0])
    return picked, None


def missing_bands(block: str, member: str) -> int:
    return sum(1 for b in BANDS if not has_art(block, band_key(member, b)))


# [[ Soloist versions ]]

SOLO_VERSIONS = 5  # photocards a new soloist era gets


def version_slots(members: list[str], versions: int) -> list[str]:
    """An album's cards by Art name: the members, or for a soloist's era "IU", "IU 2" … "IU 5"
    (Modules/Library/Albums: version 1 keeps the plain name, so its card id never changes)."""
    out = []
    for m in members:
        out.append(m)
        out += [f"{m} {v}" for v in range(2, versions + 1)]
    return out


def is_solo(text: str) -> bool:
    return re.search(r'^\s*GroupType\s*=\s*"Solo"', text, re.M) is not None


def assign_photos(album: dict, names: list[str], block: str) -> tuple[list[str | None], str | None]:
    """Each photo's card in a versioned album: a name like "IU 3" (or "IU 1", or just "3.jpg")
    is that version; any other name ("IU.jpg", "IMG_123.jpg", "1.png" past the last version)
    takes the next version with no art that no other photo took. A soloist's album has one
    person, so photos never need their name. Returns (cards, error); a None card = not this album."""
    slots = album["slots"]
    by_key = {member_key(s): s for s in slots}
    for m in album["members"]:
        by_key.setdefault(member_key(m) + "1", m)  # "IU 1" = the first card
    picked: list[str | None] = [None] * len(names)
    taken = set()
    later = []
    for i, name in enumerate(names):
        stem = re.sub(r"\.(png|jpe?g|webp|gif|bmp)$", "", name, flags=re.I)
        key = member_key(stem)
        person = match_member(album["members"], name)
        solo = len(album["members"]) == 1
        if solo and key.isdigit() and 1 <= int(key) <= album["versions"]:
            key = member_key(album["members"][0]) + ("" if key == "1" else key)  # "3.jpg" = version 3
            person = album["members"][0]
        elif solo and not person:
            person = album["members"][0]  # (one person: any photo is them)
        exact = by_key.get(key)
        if exact and (exact not in album["members"] or key.endswith("1") and key != member_key(exact)):
            if exact in taken:
                return picked, f"Two photos are for {exact}."
            picked[i] = exact
            taken.add(exact)
        elif person:
            later.append((i, person))
    for i, person in later:
        free = [s for s in slots if (s == person or s.startswith(person + " ")) and s not in taken and not has_art(block, s)]
        if not free:
            n = sum(1 for s in slots if s == person or s.startswith(person + " "))
            return picked, (f"All {n} of {person}'s cards in {album['name']} have art (or are taken by other photos). "
                            f"Name a photo \"{person} 2\" … to replace one.")
        picked[i] = free[0]
        taken.add(free[0])
    return picked, None


# [[ Songs files ]]

def find_group(repo: Path, name: str) -> Path | None:
    """The Songs file whose Group = "<name>" (case-insensitive)."""
    want = name.strip().lower()
    for path in sorted((repo / "src/server/Songs").rglob("*.luau")):
        text = path.read_text(encoding="utf-8")
        m = re.search(r'^\s*Group\s*=\s*"([^"]+)"', text, re.M)
        if m and m.group(1).lower() == want:
            return path
    return None


def group_name(text: str) -> str:
    return re.search(r'^\s*Group\s*=\s*"([^"]+)"', text, re.M).group(1)


def _block_end(text: str, start: int) -> int:
    """Index just past the } that closes the { at `start` (strings skipped)."""
    depth, i, n = 0, start, len(text)
    while i < n:
        c = text[i]
        if c == '"':
            i = text.index('"', i + 1)
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    raise ValueError("unbalanced braces")


def _albums(text: str) -> list[dict]:
    """Every album in a Songs file: { id, name, members, start, end, indent }."""
    m = re.search(r"^(\s*)Albums\s*=\s*\{", text, re.M)
    if not m:
        return []
    outer_end = _block_end(text, m.end() - 1)
    out = []
    for idm in re.finditer(r'^(\s*)Id\s*=\s*"([^"]+)"', text[m.end():outer_end], re.M):
        pos = m.end() + idm.start()
        start = text.rindex("{", 0, pos)
        end = _block_end(text, start)
        block = text[start:end]
        name = re.search(r'^\s*Name\s*=\s*"([^"]*)"', block, re.M)
        members = re.search(r"^\s*Members\s*=\s*\{([^}]*)\}", block, re.M)
        versions = re.search(r"^\s*Versions\s*=\s*(\d+)", block, re.M)
        member_list = re.findall(r'"([^"]+)"', members.group(1)) if members else []
        n = max(1, int(versions.group(1))) if versions else 1
        out.append({
            "id": idm.group(2),
            "name": name.group(1) if name else idm.group(2),
            "members": member_list,
            "versions": n,
            "slots": version_slots(member_list, n),
            "start": start,
            "end": end,
            "indent": idm.group(1),
        })
    return out


def find_album(text: str, album: str) -> dict | None:
    """An album by its Name or Id (case-insensitive)."""
    want = album.strip().lower()
    for a in _albums(text):
        if a["name"].lower() == want or a["id"].lower() == want:
            return a
    want = slug(album)
    for a in _albums(text):
        if slug(a["name"]) == want:
            return a
    return None


def latest_members(text: str) -> list[str]:
    """The group's current lineup: the Members of its newest album (by Year; a tie goes to the one
    further down the file). Members are only kept per album, so this is the best guess for a new one."""
    best, best_key = [], None
    for n, a in enumerate(_albums(text)):
        if not a["members"]:
            continue
        y = re.search(r"^\s*Year\s*=\s*(\d{4})", text[a["start"]:a["end"]], re.M)
        key = (int(y.group(1)) if y else 0, n)
        if best_key is None or key > best_key:
            best, best_key = a["members"], key
    return best


def add_album(text: str, name: str, year: int, members: list[str], versions: int = 1) -> tuple[str, str]:
    """Adds a new album (empty Songs, Art to come) at the end of Albums. Returns (text, id).
    `versions` > 1: a soloist's era with that many photocards (Versions)."""
    group = group_name(text)
    album_id = f"{member_key(group)}-{slug(name)}"
    if any(a["id"] == album_id for a in _albums(text)):
        raise ValueError(f"{album_id} already exists")
    colour = re.search(r'^\s*Colour\s*=\s*"([0-9A-Fa-f]{6})"', text, re.M)
    colour = colour.group(1) if colour else "B9A6FF"
    m = re.search(r"^(\s*)Albums\s*=\s*\{", text, re.M)
    if m:
        unit = m.group(1)  # one indent step (the Albums key sits one level in)
        outer_end = _block_end(text, m.end() - 1)
        close = outer_end - 1  # the } that closes Albums
        line_start = text.rindex("\n", 0, close) + 1
        i1, i2 = unit * 2, unit * 3
    else:
        # no Albums yet: add the table before the file's final }
        unit = re.search(r"^(\s+)Group\s*=", text, re.M).group(1)
        close = text.rindex("}")
        line_start = text.rindex("\n", 0, close) + 1
        i1, i2 = unit * 2, unit * 3
    member_list = ", ".join(f'"{m}"' for m in members)
    entry = (
        f"{i1}{{\n"
        f'{i2}Id = "{album_id}",\n'
        f'{i2}Name = "{name}",\n'
        f"{i2}Year = {year},\n"
        f'{i2}Colour = "{colour}",\n'
        f"{i2}Songs = {{}},\n"
        f"{i2}Members = {{ {member_list} }},\n"
        + (f"{i2}Versions = {versions},\n" if versions > 1 else "")
        + f"{i1}}},\n"
    )
    if m:
        text = text[:line_start] + entry + text[line_start:]
    else:
        text = text[:line_start] + f"{unit}Albums = {{\n{entry}{unit}}},\n" + text[line_start:]
    return text, album_id


def add_members(text: str, album_id: str, names: list[str]) -> str:
    """Adds members to an album's Members list (new ones only)."""
    a = next(a for a in _albums(text) if a["id"] == album_id)
    new = [n for n in names if not match_member(a["members"], n)]
    if not new:
        return text
    block = text[a["start"]:a["end"]]
    members = a["members"] + new
    block = re.sub(r"^(\s*Members\s*=\s*)\{[^}]*\}", lambda m: m.group(1) + "{ " + ", ".join(f'"{x}"' for x in members) + " }", block, count=1, flags=re.M)
    return text[:a["start"]] + block + text[a["end"]:]


def _art_key(member: str) -> str:
    """A regex for an Art entry's key: ["HARUTO"] or, for a plain name, the bare HARUTO form
    some files use (YUNAH = "...")."""
    alts = [r'\["' + re.escape(member) + r'"\]']
    if re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", member):
        alts.append(re.escape(member) + r"(?![A-Za-z0-9_])")
    return "(?:" + "|".join(alts) + ")"


def has_art(block: str, member: str) -> bool:
    """Whether an album block's Art has an rbxassetid for this member."""
    return art_id(block, member) is not None


def art_id(block: str, member: str) -> str | None:
    """The asset id in an album block's Art for this member (or band / version key), or None."""
    m = re.search(r"^[ \t]*" + _art_key(member) + r'[ \t]*=[ \t]*"rbxassetid://(\d+)"', block, re.M)
    return m.group(1) if m else None


def set_art(text: str, album_id: str, member: str, asset_id: str) -> str:
    """Sets Art[member] = "rbxassetid://<asset_id>" in one album, adding Art if it's missing."""
    a = next(a for a in _albums(text) if a["id"] == album_id)
    block = text[a["start"]:a["end"]]
    i2 = a["indent"]
    unit = i2[: len(i2) // 3] if len(i2) >= 3 else "\t"
    i3 = i2 + unit
    line = f'{i3}["{member}"] = "rbxassetid://{asset_id}",'
    art = re.search(r"^\s*Art\s*=\s*\{", block, re.M)
    if art:
        art_end = _block_end(block, art.end() - 1)
        body = block[art.end():art_end - 1]
        key = re.compile(r"^[ \t]*" + _art_key(member) + r'[ \t]*=[ \t]*"[^"]*",?[^\n]*$', re.M)
        if key.search(body):
            body = key.sub(line, body, count=1)
        else:
            body = body.rstrip(" \t")
            if not body.endswith("\n"):
                body += "\n"
            body += line + "\n" + i2
        block = block[:art.end()] + body + block[art_end - 1:]
    else:
        members = re.search(r"^\s*Members\s*=\s*\{[^}]*\},?[^\n]*\n", block, re.M)
        insert = members.end() if members else block.rindex("\n", 0, len(block) - 1) + 1
        block = block[:insert] + f"{i2}Art = {{\n{line}\n{i2}}},\n" + block[insert:]
    return text[:a["start"]] + block + text[a["end"]:]


def card_path(repo: Path, group: str, album: str, member: str) -> Path:
    """assets/Photocards/<Group>/<Album>/<MEMBER>/<MEMBER>.png, reusing a folder that's already
    there under another capitalisation ("STRAY KIDS" -> "Stray Kids")."""
    root = repo / "assets/Photocards"

    def pick(parent: Path, want: str) -> Path:
        if parent.exists():
            for p in parent.iterdir():
                if p.is_dir() and p.name.lower() == want.lower():
                    return p
        return parent / want

    safe = lambda s: re.sub(r'[<>:"/\\|?*]', "", s).strip() or "_"
    person, band = split_band(member)  # (a band photo sits beside the plain one: HAEWON_high.png)
    g = pick(root, safe(group))
    a = pick(g, safe(album))
    m = pick(a, safe(person))
    return m / (f"{safe(person).upper()}.png" if not band else f"{safe(person).upper()}_{band.lower()}.png")


# [[ Group cover art (PackArt: the group pack's sleeve and the binder) ]]

ART_SIZE = 512


def square_art(data: bytes) -> bytes:
    """A cover or group photo -> a 512x512 JPEG: the biggest centred square, kept to the top of a
    tall photo (faces sit in the top two thirds, Songs/init.luau)."""
    im = ImageOps.exif_transpose(Image.open(io.BytesIO(data))).convert("RGB")
    w, h = im.size
    s = min(w, h)
    x, y = (w - s) // 2, 0 if h > w else (h - s) // 2
    out = io.BytesIO()
    im.crop((x, y, x + s, y + s)).resize((ART_SIZE, ART_SIZE), Image.LANCZOS).save(out, "JPEG", quality=92)
    return out.getvalue()


def pack_art_path(repo: Path, group: str) -> Path:
    """assets/Photocards/Groups/<Group>/Art/Group.jpg (an existing folder's capitalisation kept)."""
    root = repo / "assets/Photocards/Groups"
    for p in (root.iterdir() if root.exists() else []):
        if p.is_dir() and p.name.lower() == group.lower():
            return p / "Art" / "Group.jpg"
    return root / re.sub(r'[<>:"/\\|?*]', "", group) / "Art" / "Group.jpg"


def set_pack_art(text: str, asset_id: str) -> str:
    """Sets the group's PackArt (adds the line after Status, or Colour, when it's missing)."""
    line = f'PackArt = "rbxassetid://{asset_id}", -- group art: pack sleeve + binder (assets/Photocards/Groups)'
    m = re.search(r'^([ \t]*)PackArt\s*=\s*"[^"]*",?[^\n]*$', text, re.M)
    if m:
        return text[:m.start()] + m.group(1) + line + text[m.end():]
    m = re.search(r'^([ \t]*)(Status|Colour)\s*=[^\n]*\n', text, re.M)
    if not m:
        raise ValueError("no Status or Colour line to put PackArt after")
    return text[:m.end()] + m.group(1) + line + "\n" + text[m.end():]


def cover_path(repo: Path, group: str, album: str) -> Path:
    """assets/Photocards/<Group>/<Album>/Cover.jpg, next to the album's member folders."""
    return card_path(repo, group, album, "_").parent.parent / "Cover.jpg"


def set_album_cover(text: str, album_id: str, asset_id: str) -> str:
    """Sets one album's Cover (its binder page header), adding the line after Colour (or Year)."""
    a = next(a for a in _albums(text) if a["id"] == album_id)
    block = text[a["start"]:a["end"]]
    line = f'Cover = "rbxassetid://{asset_id}",'
    m = re.search(r'^([ \t]*)Cover\s*=\s*"[^"]*",?[^\n]*$', block, re.M)
    if m:
        block = block[:m.start()] + m.group(1) + line + block[m.end():]
    else:
        for key in ("Colour", "Year", "Name"):
            m = re.search(r'^([ \t]*)' + key + r'\s*=[^\n]*\n', block, re.M)
            if m:
                break
        block = block[:m.end()] + m.group(1) + line + "\n" + block[m.end():]
    return text[:a["start"]] + block + text[a["end"]:]


# [[ Album art lookup (Spotify → iTunes → Deezer) ]]

# Names the stores use for a group when they differ from the Songs file's Group
ARTIST_ALIASES = {
    "i-dle": ["(G)I-DLE"],
    "TXT": ["TOMORROW X TOGETHER"],
    "BEAST": ["HIGHLIGHT"],
    "LOONA": ["LOOΠΔ", "이달의 소녀"],
    "TVXQ": ["TVXQ!", "東方神起"],
    "Girls' Generation": ["SNSD"],
}
# Eras made for the game (no real album to find): never looked up
NOT_RELEASED = re.compile(r"^\s*(christmas\s*'?\d\d|n/?a)\s*$", re.I)
ART_HEADERS = {"User-Agent": "K-POPPED-cardbot/1.0"}
_spotify_token = {"value": None, "expires": 0.0}


def _norm(s: str) -> str:
    """Letters and digits only, any script ("THE WORLD EP.1 : MOVEMENT" -> "theworldep1movement")."""
    return re.sub(r"[\W_]+", "", s.translate(ACCENTS).casefold())


def _base(s: str) -> str:
    """A title without its (…) / […] parts or " - The 3rd Mini Album" tail."""
    s = re.sub(r"\s*[\(\[][^\)\]]*[\)\]]", "", s)
    return re.split(r"\s+[-–—]\s+", s)[0]


def _album_score(title: str, want: str) -> int:
    """3 exact, 2 same without (Deluxe) / - EP tails, 1 the store's title starts with ours, 0 no."""
    t, w = _norm(title), _norm(want)
    if not w or not t:
        return 0
    if t == w:
        return 3
    tb, wb = _norm(_base(title)) or t, _norm(_base(want)) or w
    if tb == wb:
        return 2
    if len(w) >= 4 and tb.startswith(w):
        return 1
    return 0


def _artist_ok(names: list[str], group: str) -> bool:
    wants = {_norm(group)} | {_norm(a) for a in ARTIST_ALIASES.get(group, [])}
    for n in names:
        k = _norm(n)
        if k in wants or any(len(w) >= 4 and w in k for w in wants):  # ("BLACKPINK & …"; never IU/V/CL)
            return True
    return False


def _year(date: str | None) -> int | None:
    m = re.match(r"(\d{4})", date or "")
    return int(m.group(1)) if m else None


def _spotify(artist: str, album: str, client_id: str | None, secret: str | None) -> list[dict]:
    if not (client_id and secret):
        return []
    if time.time() > _spotify_token["expires"] - 60:
        r = requests.post("https://accounts.spotify.com/api/token", data={"grant_type": "client_credentials"},
                          auth=(client_id, secret), timeout=20)
        r.raise_for_status()
        body = r.json()
        _spotify_token.update(value=body["access_token"], expires=time.time() + body.get("expires_in", 3600))
    out = []
    for q in (f"album:{album} artist:{artist}", f"{artist} {album}"):
        r = requests.get("https://api.spotify.com/v1/search", params={"q": q, "type": "album", "limit": 20},
                         headers={"Authorization": f"Bearer {_spotify_token['value']}"}, timeout=20)
        r.raise_for_status()
        for a in (r.json().get("albums") or {}).get("items") or []:
            if a and a.get("images"):
                out.append({"title": a["name"], "artists": [x["name"] for x in a.get("artists", [])],
                            "year": _year(a.get("release_date")), "url": a["images"][0]["url"]})
    return out


def _itunes(artist: str, album: str) -> list[dict]:
    out = []
    for country in ("US", "KR"):  # (some K-pop albums are only in the Korean store)
        r = requests.get("https://itunes.apple.com/search", headers=ART_HEADERS, timeout=20,
                         params={"term": f"{artist} {album}", "entity": "album", "limit": 50, "country": country})
        r.raise_for_status()
        for a in r.json().get("results", []):
            if a.get("artworkUrl100"):
                out.append({"title": a.get("collectionName", ""), "artists": [a.get("artistName", "")],
                            "year": _year(a.get("releaseDate")),
                            "url": a["artworkUrl100"].replace("100x100bb", "1000x1000bb")})
        if out:
            break
    return out


def _deezer(artist: str, album: str) -> list[dict]:
    out = []
    for q in (f'artist:"{artist}" album:"{album}"', f"{artist} {album}"):
        r = requests.get("https://api.deezer.com/search/album", params={"q": q, "limit": 25}, headers=ART_HEADERS, timeout=20)
        r.raise_for_status()
        for a in r.json().get("data", []):
            url = a.get("cover_xl") or a.get("cover_big")
            if url:
                out.append({"title": a.get("title", ""), "artists": [(a.get("artist") or {}).get("name", "")], "year": None, "url": url})
        if out:
            break
    return out


def _best(cands: list[dict], group: str, album: str, year: int | None) -> tuple[int, dict | None]:
    best, best_key = None, (0, 0)
    for c in cands:
        if not _artist_ok(c["artists"], group):
            continue
        score = _album_score(c["title"], album)
        off = abs(c["year"] - year) if (c["year"] and year) else 0
        if off > 1 and score < 3:  # (a same-named album from another year)
            continue
        key = (score, -off)
        if score and key > best_key:
            best, best_key = c, key
    return best_key[0], best


def find_album_art(group: str, album: str, year: int | None = None,
                   spotify_id: str | None = None, spotify_secret: str | None = None) -> dict | None:
    """An album's cover from Spotify (when there's a key), else iTunes, else Deezer.
    Returns { image (512x512 JPEG bytes), title, artist, source } or None (not found, or a game era
    like "Christmas '26"). The artist has to match the group (or ARTIST_ALIASES) and the title has
    to match the album, so a wrong cover is rare; the bot still shows it before uploading."""
    if NOT_RELEASED.match(album):
        return None
    sources = (("Spotify", lambda a: _spotify(a, album, spotify_id, spotify_secret)),
               ("iTunes", lambda a: _itunes(a, album)),
               ("Deezer", lambda a: _deezer(a, album)))
    weak = None  # (score, candidate, source): a title-starts-with match, kept if nothing better turns up
    for source, search in sources:
        cands = []
        for artist in [group] + ARTIST_ALIASES.get(group, []):
            try:
                cands += search(artist)
            except Exception as e:
                print(f"[cardbot] {source} lookup failed for {group} · {album}: {e}")
                break
        score, pick = _best(cands, group, album, year)
        if pick and score >= 2:
            weak = (score, pick, source)
            break
        if pick and (not weak or score > weak[0]):
            weak = (score, pick, source)
    if not weak:
        return None
    _, pick, source = weak
    r = requests.get(pick["url"], headers=ART_HEADERS, timeout=30)
    r.raise_for_status()
    return {"image": square_art(r.content), "title": pick["title"], "artist": ", ".join(pick["artists"]), "source": source}


def cover_sheet(items: list[tuple[str, bytes]]) -> bytes:
    """Square covers side by side (6 a row) with a label under each, for the Discord check."""
    from PIL import ImageDraw

    size, label = 160, 30
    cols = min(6, len(items)) or 1
    rows = (len(items) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * size, rows * (size + label)), (30, 27, 46))
    draw = ImageDraw.Draw(sheet)
    for i, (name, jpg) in enumerate(items):
        im = Image.open(io.BytesIO(jpg)).convert("RGB").resize((size, size))
        x, y = (i % cols) * size, (i // cols) * (size + label)
        sheet.paste(im, (x, y))
        draw.text((x + 4, y + size + 3), name[:26], fill=(251, 247, 240))
        draw.text((x + 4, y + size + 15), name[26:52], fill=(251, 247, 240))
    out = io.BytesIO()
    sheet.save(out, "PNG")
    return out.getvalue()


# [[ Pinterest search (gallery-dl) ]]

PIN_FIELDS = ("title", "grid_title", "description", "seo_alt_text", "auto_alt_text", "closeup_unified_description")


def _pin_text(meta: dict) -> str:
    """Everything a pin says about itself: its title, description, alt text and board name."""
    parts = [str(meta.get(k) or "") for k in PIN_FIELDS]
    board = meta.get("board")
    parts.append(str(board.get("name", "")) if isinstance(board, dict) else str(board or ""))
    return " ".join(parts)


def _mentions(text: str, name: str) -> bool:
    """Whether a pin's text names someone/something. Short names (IU, V, I.N) only as written and
    as a whole word, so "v" in "velvet" or the word "in" for I.N don't count."""
    key = _norm(name)
    if not key:
        return False
    if len(key) >= 4:
        return key in _norm(text)
    word = re.escape(name.strip().translate(ACCENTS).casefold())
    return re.search(r"(?<![0-9a-z])" + word + r"(?![0-9a-z])", text.translate(ACCENTS).casefold()) is not None


class EmptySearch(RuntimeError):
    """Pinterest gave back no pins at all: usually it's throttling quick repeat searches."""


def pinterest_search(member: str, group: str, album: str, limit: int = 150,
                     cookies: str | None = None, query: str | None = None) -> list[dict]:
    """Searches Pinterest (for `query`, or "<group> <member> <album> photocard") with gallery-dl:
    metadata only, nothing downloaded. Returns [{ url, title, link, score }], best first: pins
    naming the member and the album, then the member only, then the album only, then the rest.
    Raises EmptySearch when Pinterest returned nothing at all."""
    query = query or f"{group} {member} {album} photocard"
    cmd = [sys.executable, "-m", "gallery_dl", "-j", "--range", f"1-{limit}"]
    if cookies:
        cmd += ["--cookies", cookies]
    cmd.append("https://www.pinterest.com/search/pins/?q=" + requests.utils.quote(query))
    run = subprocess.run(cmd, capture_output=True, timeout=300)
    if run.returncode and not run.stdout.strip():
        raise RuntimeError("gallery-dl failed: " + run.stderr.decode("utf-8", "replace").strip()[-300:])
    try:
        messages = json.loads(run.stdout or b"[]")
    except json.JSONDecodeError:
        raise RuntimeError("gallery-dl gave output I can't read: " + run.stdout[:200].decode("utf-8", "replace"))
    pins, seen, files = [], set(), 0
    for msg in messages:
        if not (isinstance(msg, list) and len(msg) >= 3 and msg[0] == 3):  # [3, url, metadata] = a file
            continue
        url, meta = msg[1], msg[2] or {}
        if url in seen or not re.search(r"\.(jpe?g|png|webp)(\?|$)", url, re.I):  # (skip videos and gifs)
            continue
        seen.add(url)
        files += 1
        text = _pin_text(meta)
        score = 2 * _mentions(text, member) + _mentions(text, album)
        # (4 Dec 2026: pins naming neither stay too, last: in the grid you can see who it is, and a
        # member with plain-titled pins, like WINTER's, would otherwise come back empty)
        pin_id = meta.get("id")
        pins.append({"url": url, "title": (meta.get("title") or meta.get("grid_title") or "").strip(),
                     "link": f"https://www.pinterest.com/pin/{pin_id}/" if pin_id else None, "score": score})
    if not files:
        raise EmptySearch(run.stderr.decode("utf-8", "replace").strip()[-200:])
    pins.sort(key=lambda p: -p["score"])  # (stable: Pinterest's order within a score)
    return pins


def pin_thumb_url(url: str) -> str:
    """A Pinterest image's small copy (i.pinimg.com/originals/… -> /474x/…), for the grid."""
    return re.sub(r"/(originals|\d+x)/", "/474x/", url, count=1)


def pin_sheet(images: list[bytes | None], first: int = 1, cols: int = 4) -> bytes:
    """A numbered grid of pins (first, first + 1, …) for picking: 4 a row, each 4:5 like a card.
    A pin that wouldn't download shows as a grey box with its number."""
    from PIL import ImageDraw, ImageFont

    tw, th, gap = 240, 300, 8
    rows = (len(images) + cols - 1) // cols or 1
    sheet = Image.new("RGB", (cols * (tw + gap) + gap, rows * (th + gap) + gap), (30, 27, 46))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arialbd.ttf", 30)
    except OSError:
        try:
            font = ImageFont.load_default(30)
        except TypeError:
            font = ImageFont.load_default()
    for i, data in enumerate(images):
        x, y = gap + (i % cols) * (tw + gap), gap + (i // cols) * (th + gap)
        if data:
            try:
                im = Image.open(io.BytesIO(data)).convert("RGB")
                # fill the 4:5 box from the top (like the card crop), no stretching
                scale = max(tw / im.width, th / im.height)
                im = im.resize((max(tw, round(im.width * scale)), max(th, round(im.height * scale))))
                left = (im.width - tw) // 2
                sheet.paste(im.crop((left, 0, left + tw, th)), (x, y))
            except Exception:
                draw.rectangle((x, y, x + tw, y + th), fill=(70, 66, 88))
        else:
            draw.rectangle((x, y, x + tw, y + th), fill=(70, 66, 88))
        n = str(first + i)
        draw.rounded_rectangle((x + 6, y + 6, x + 22 + 20 * len(n), y + 48), 10, fill=(255, 230, 0), outline=(30, 27, 46), width=3)
        draw.text((x + 14, y + 10), n, fill=(30, 27, 46), font=font)
    out = io.BytesIO()
    sheet.save(out, "PNG")
    return out.getvalue()


def download(url: str) -> bytes:
    r = requests.get(url, headers=ART_HEADERS, timeout=60)
    r.raise_for_status()
    return r.content


def asset_thumb(asset_id: str) -> bytes | None:
    """A card's art from Roblox (its 420x420 thumbnail), for a card with no crop kept in
    assets/Photocards. None when Roblox has no thumbnail for it (yet)."""
    try:
        r = requests.get("https://thumbnails.roblox.com/v1/assets", headers=ART_HEADERS, timeout=20,
                         params={"assetIds": asset_id, "size": "420x420", "format": "Png", "isCircular": "false"})
        r.raise_for_status()
        data = (r.json().get("data") or [{}])[0]
        if data.get("state") != "Completed" or not data.get("imageUrl"):
            return None
        return download(data["imageUrl"])
    except Exception:
        return None


# [[ Open Cloud ]]

def upload_image(api_key: str, group_id: str, png: bytes) -> str:
    """Starts an image upload for the group. Returns the operation id."""
    request = {
        "assetType": "Image",
        "displayName": DISPLAY_NAME,
        "description": DESCRIPTION,
        "creationContext": {"creator": {"groupId": str(group_id)}},
    }
    r = requests.post(
        f"{OPEN_CLOUD}/assets",
        headers={"x-api-key": api_key},
        files={"request": (None, json.dumps(request), "application/json"), "fileContent": ("card.png", png, "image/png")},
        timeout=60,
    )
    if r.status_code >= 300:
        raise RuntimeError(f"upload failed: HTTP {r.status_code} {r.text[:200]}")
    body = r.json()
    return body.get("operationId") or body["path"].split("/")[-1]


def poll_operation(api_key: str, op_id: str) -> tuple[str, str | None]:
    """("Approved" | "Rejected" | "Reviewing" | "Pending", asset id or None)."""
    r = requests.get(f"{OPEN_CLOUD}/operations/{op_id}", headers={"x-api-key": api_key}, timeout=30)
    if r.status_code >= 300:
        raise RuntimeError(f"poll failed: HTTP {r.status_code} {r.text[:200]}")
    body = r.json()
    if not body.get("done"):
        return "Pending", None
    resp = body.get("response") or {}
    state = (resp.get("moderationResult") or {}).get("moderationState", "Reviewing")
    return state, resp.get("assetId")


# [[ Check from the command line ]]

if __name__ == "__main__":
    repo = Path(__file__).resolve().parents[2]
    if len(sys.argv) >= 4 and sys.argv[1] == "--art":
        import os
        try:
            from dotenv import load_dotenv
            load_dotenv(Path(__file__).resolve().parent / ".env")
        except ImportError:
            pass
        art = find_album_art(sys.argv[2], sys.argv[3], None, os.environ.get("SPOTIFY_CLIENT_ID"), os.environ.get("SPOTIFY_CLIENT_SECRET"))
        if art:
            out = Path.cwd() / "cover_check.jpg"
            out.write_bytes(art["image"])
            print(f"{art['source']}: {art['title']} by {art['artist']} -> {out}")
        else:
            print("no cover found")
        sys.exit(0)
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    path = find_group(repo, sys.argv[1])
    if not path:
        print(f"no Songs file with Group = {sys.argv[1]!r}")
        sys.exit(1)
    text = path.read_text(encoding="utf-8")
    album = find_album(text, sys.argv[2])
    print(path.relative_to(repo))
    if album:
        print(f"album {album['id']} ({album['name']}): members {album['members']}")
        for name in sys.argv[3:]:
            print(f"  {name} -> {match_member(album['members'], name)}")
    else:
        print(f"no album {sys.argv[2]!r} yet: the bot would add it")
