"""K-POPPED! card tools: the parts of the card bot that don't need Discord.

  crop_card(image_bytes, shift)      -> PNG bytes, 720x900 (4:5), ready to upload
  find_group(repo, name)             -> the group's Songs file (src/server/Songs/**/<group>.luau)
  find_album(text, album)            -> (album id, name, members) or None
  add_album(text, group, name, ...)  -> the Songs file text with a new album added
  match_member(members, name)        -> the album's member name for a filename / typed name
  set_art(text, album_id, member, id)-> the Songs file text with Art[member] set
  assign_photos(album, names, block) -> each photo's card for a soloist's era (Versions)
  square_art(image_bytes) / set_pack_art(text, id) / pack_art_path(repo, group)   group cover art
  set_album_cover(text, album_id, id) / cover_path(repo, group, album)            an album's own cover
  find_album_art(group, album, year, ...) -> the album's cover from Spotify / iTunes / Deezer, or None
  upload_image(api_key, group_id, png) / poll_operation(api_key, op_id)   (Open Cloud)
  card_path(repo, group, album, member) -> where the crop is kept (assets/Photocards/…)

Card ids are album:member:rarity, and the member part comes from the album's Members names
(Modules/Library/Albums.MemberKey), so this never renames a member or an album that's already
there: it only fills in Art and adds new albums.

A soloist's album has `Versions = 5` (Songs/init.luau): its cards are "IU", "IU 2" … "IU 5",
each its own Art entry. Photos just named after the soloist fill the empty versions in order;
"IU 3.jpg" (or "IU 1") picks one, and replaces its art if it has some.

Run it on its own to check a group and album without Discord:
    python tools/cardbot/cards.py "TREASURE" "REBOOT"
    python tools/cardbot/cards.py --art "TWS" "Sparkling Blue"     (the cover it would find)
"""

from __future__ import annotations

import io
import json
import re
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


def preview_sheet(cards: list[tuple[str, bytes]]) -> bytes:
    """Small previews side by side (5 a row), for the Discord check."""
    from PIL import ImageDraw

    tw, th, label = 180, 225, 26
    cols = min(5, len(cards)) or 1
    rows = (len(cards) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * tw, rows * (th + label)), (30, 27, 46))
    draw = ImageDraw.Draw(sheet)
    for i, (name, png) in enumerate(cards):
        im = Image.open(io.BytesIO(png)).resize((tw, th))
        x, y = (i % cols) * tw, (i // cols) * (th + label)
        sheet.paste(im, (x, y))
        draw.text((x + 6, y + th + 6), name[:22], fill=(251, 247, 240))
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
    return re.search(r"^[ \t]*" + _art_key(member) + r'[ \t]*=[ \t]*"rbxassetid://\d+"', block, re.M) is not None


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
    g = pick(root, safe(group))
    a = pick(g, safe(album))
    m = pick(a, safe(member))
    return m / f"{safe(member).upper()}.png"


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
