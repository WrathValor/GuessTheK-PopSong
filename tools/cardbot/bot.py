"""K-POPPED! card bot: post photocards in Discord, get them on Roblox and in the game.

Slash commands (only the user ids in ALLOWED_USERS can use them):

  /cards group album photo1 [photo2 … photo10] [names] [year] [shift]
      group, album   autocomplete from the Songs files (type a new album name to add one)
      photoN         the photos, each named by member (Haruto.jpg, Jihoon.png, ...), or a .zip of
                     a folder of them (any number; a photo in a member-named subfolder,
                     Haruto/IMG_123.jpg, takes the folder's name)
      names          member names in photo order instead of file names: "Haruto, Jihoon"
      year           the year, when the album is new
      shift          move crops down (or up, negative) by that % of the photo: "Haruto 8, Yoshi -5"
  /pinterest group album [member] [search] [year] [shift]
                                   searches Pinterest (gallery-dl) for one member, several
                                   ("Haewon, Lily") or everyone in the album with no art, and opens
                                   picker.html in the browser on this PC (every pin at once; click a
                                   card, then a pin); Send to Discord crops and previews the picks
                                   here, exactly like /cards
  /albums group                    the group's albums and who's missing art
  /addmember group album name      add a member to an album that already exists
  /packart group photo [album]     a group's cover art (square): its pack sleeve and binder header;
                                   with album, that album's own cover (its binder page) instead
  /checkalbumart [group] [skip]    finds the covers of every album with no Cover (Spotify, iTunes,
                                   Deezer), shows them, and uploads them on Upload

  /keys                            the Roblox API keys and which are moderated

/cards also looks up the album's cover when it has none (a new album always), shows it in the
preview and uploads it with the cards ("Upload without art" leaves it out).

The preview (5 Dec 2026) shows every card of the people in the photos, numbered: the new photos,
the art they have now ("current") and their empty cards. **Swap two cards** swaps two photos: a
good old photo can go up to One of One (no upload: its id is just written there), a new one down to
low, or two members' photos swapped back. A card left with nothing keeps the art it has now.

Several Open Cloud keys (ROBLOX_API_KEY, ROBLOX_API_KEY_2 …): every preview has an **Upload with**
picker. A key whose account Roblox says is moderated stops its batch and is marked for the bot's
run; the report then splits what happened: approved (written), rejected (**New photos** asks for
just those cards), still in review (**Check again** asks Roblox, never re-uploads) and not sent
(**Retry**, with another key if you pick one).

/cards crops each photo to 720x900 and posts a preview with Upload / Cancel. Upload sends them
to Roblox (group GROUP_ID) three at a time, waits for moderation, keeps the crops in
assets/Photocards/<Group>/<Album>/<MEMBER>/ and writes the approved ids into the album's Art in
the group's Songs file (src/server/Songs/...). Rojo syncs that straight into Studio.

A new album is added to the Songs file with the members you uploaded and no songs. A name that
isn't in an album that already exists is refused (it would make a new card id): rename the
file, use names, or /addmember first.

A group member gets 3 photos per album, one per rarity band (cards.BANDS / the game's
AlbumConstants.ART_BANDS): the decent one for Standard–Store Benefit, a better one for Lucky Draw,
Fansign and Polaroid, the best for her One of One. "Haewon.jpg" ×3 fills them in that order;
"Haewon high" / "Haewon one" pick. /pinterest asks for the ones each member is missing.
A soloist (GroupType = "Solo") gets several cards per era (Versions, cards.SOLO_VERSIONS for a
new album): photos named after them fill the versions with no art yet, in order; "IU 3.jpg"
picks (or replaces) one.

Set up: see README.md next to this file.
"""

from __future__ import annotations

import asyncio
import datetime as dt
import functools
import io
import os
import re
import secrets
import time
import webbrowser
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path, PurePosixPath
from urllib.parse import quote

import discord
from aiohttp import web  # (comes with discord.py: serves the /pinterest picker page)
from discord import app_commands
from dotenv import load_dotenv

import cards

HERE = Path(__file__).resolve().parent
load_dotenv(HERE / ".env")

TOKEN = os.environ["DISCORD_TOKEN"]
GROUP_ID = os.environ.get("ROBLOX_GROUP_ID", "430052409")
ALLOWED = {int(x) for x in re.split(r"[,\s]+", os.environ.get("ALLOWED_USERS", "")) if x}
GUILD_ID = int(os.environ["GUILD_ID"]) if os.environ.get("GUILD_ID", "").strip() else None
REPO = Path(os.environ.get("REPO_ROOT") or HERE.parents[1]).resolve()
SPOTIFY_ID = os.environ.get("SPOTIFY_CLIENT_ID", "").strip() or None  # optional: iTunes and Deezer need no key
SPOTIFY_SECRET = os.environ.get("SPOTIFY_CLIENT_SECRET", "").strip() or None

BATCH = 3  # uploads at a time
BATCH_WAIT = 45  # seconds before checking a batch (and between batches)
POLL_EVERY = 10
POLL_LIMIT = 300  # give up waiting on a batch after this many seconds
IMAGE_TYPES = (".png", ".jpg", ".jpeg", ".webp", ".bmp")
ZIP_LIMIT = 60  # photos read from one zip
LOOKUP_WAIT = 1.5  # seconds between album art lookups (iTunes allows ~20 a minute)
PIN_LIMIT = 150  # pins read from one Pinterest search
PICKER_PORT = int(os.environ.get("PICKER_PORT", "").strip() or 8787)  # the /pinterest picker page (this PC only)
# Pinterest often shows little to a search that isn't signed in: a cookies.txt exported from your
# browser (signed in) fixes that. Optional; never commit it.
_cookies = os.environ.get("PINTEREST_COOKIES", "").strip() or str(HERE / "pinterest_cookies.txt")
PIN_COOKIES = _cookies if Path(_cookies).is_file() else None

client = discord.Client(intents=discord.Intents.default())  # (slash commands need no privileged intents)
tree = app_commands.CommandTree(client)
busy = asyncio.Lock()  # one batch at a time, so two never edit a Songs file together
searching = asyncio.Lock()  # one Pinterest search at a time


# [[ Answering clicks ]]

async def ack(interaction: discord.Interaction, **edit):
    """Answers a button / dropdown click by editing its message. Discord only takes an answer in
    the first 3 seconds ("Unknown interaction" after that, when the bot was busy): then the message
    is edited directly instead, so a late click still counts (5 Dec 2026: an Upload click was lost)."""
    try:
        await interaction.response.edit_message(**edit)
    except (discord.NotFound, discord.InteractionResponded):
        try:
            await interaction.message.edit(**edit)
        except discord.HTTPException as e:
            print(f"[cardbot] couldn't update a message after a late click: {e}")


async def loop_watch():
    """Prints when the bot was stuck for a while (nothing answers clicks while it is), to find what's slow."""
    while True:
        before = time.perf_counter()
        await asyncio.sleep(1)
        late = time.perf_counter() - before - 1
        if late > 2:
            print(f"[cardbot] the bot was busy for {late:.1f}s (clicks in that time may show \"Unknown interaction\")")
        before = time.perf_counter()  # (and Python's shared threads, which discord.py needs to answer)
        await asyncio.get_running_loop().run_in_executor(None, lambda: None)
        queued = time.perf_counter() - before
        if queued > 1:
            print(f"[cardbot] Python's shared threads were busy for {queued:.1f}s (Discord answers wait on them)")


# [[ Open Cloud keys ]]

class ApiKey:
    """One Open Cloud key (ROBLOX_API_KEY, ROBLOX_API_KEY_2 … in .env, each made on an account that
    can upload to the group). `moderated` is set when Roblox answers "User is moderated": that
    account can't upload until the warning is accepted or the ban ends, so the pickers default to
    another key (a successful upload with it clears the flag)."""

    def __init__(self, name: str, value: str):
        self.name, self.value, self.moderated = name, value, False

    def label(self) -> str:
        return self.name + (" ⛔ moderated" if self.moderated else "")


def load_keys() -> list[ApiKey]:
    keys = []
    for n in range(1, 10):
        suffix = "" if n == 1 else f"_{n}"
        value = os.environ.get(f"ROBLOX_API_KEY{suffix}", "").strip()
        if value:
            keys.append(ApiKey(os.environ.get(f"ROBLOX_API_KEY{suffix}_NAME", "").strip() or f"Key {n}", value))
    if not keys:
        raise SystemExit("[cardbot] No ROBLOX_API_KEY in .env (see .env.example).")
    return keys


KEYS = load_keys()


def default_key() -> ApiKey:
    """The first key that isn't moderated (or the first, when they all are)."""
    return next((k for k in KEYS if not k.moderated), KEYS[0])


def is_moderated(error: Exception | str) -> bool:
    return "User is moderated" in str(error)


def add_key_picker(view: discord.ui.View, row: int):
    """Adds "Upload with …" to a view when there's more than one key: `view.key` is the pick
    (default_key() to start)."""
    view.key = default_key()
    if len(KEYS) < 2:
        return

    def options():
        return [discord.SelectOption(label=f"Upload with {k.label()}", value=str(i), default=k is view.key,
                                     description="Roblox said this account is moderated" if k.moderated else None)
                for i, k in enumerate(KEYS)]

    select = discord.ui.Select(placeholder="Upload with…", options=options(), row=row)

    async def pick(interaction: discord.Interaction):
        view.key = KEYS[int(interaction.data["values"][0])]
        select.options = options()
        await ack(interaction, view=view)

    select.callback = pick
    view.add_item(select)


# [[ Slow work ]]
# Downloads, Pinterest searches, Roblox checks and image work run on the bot's own threads, not
# Python's shared ones: discord.py looks up Discord's address on the shared ones before answering a
# click, and when slow downloads filled them its answers missed Discord's 3 seconds ("Unknown
# interaction" on buttons and autocomplete, 5 Dec 2026).
WORK = ThreadPoolExecutor(max_workers=12, thread_name_prefix="cardbot")


def blocking(fn, *args):
    """Runs fn(*args) on the bot's own threads (like asyncio.to_thread)."""
    return asyncio.get_running_loop().run_in_executor(WORK, functools.partial(fn, *args))


# [[ Helpers ]]

def parse_shift(value: str | None) -> dict[str, float]:
    """"Haruto 8, I.N -5%" -> { "haruto": 0.08, "in": -0.05 }"""
    out = {}
    for part in (value or "").split(","):
        m = re.match(r"\s*(.+?)\s+(-?\d+(?:\.\d+)?)\s*%?\s*$", part)
        if m:
            out[cards.member_key(m.group(1))] = float(m.group(2)) / 100
    return out


def songs_file(group: str) -> Path:
    path = next((p for g, p in songs_index().items() if g.lower() == group.strip().lower()), None) or cards.find_group(REPO, group)
    if not path:
        raise ValueError(f"There's no Songs file with `Group = \"{group}\"`. Pick one from the list.")
    return path


def write(path: Path, text: str):
    path.write_text(text, encoding="utf-8", newline="")


_songs = {"at": 0.0, "index": {}}


def songs_index() -> dict[str, Path]:
    """{ group name: its Songs file }, read again at most every 30 seconds (autocomplete asks on
    every key you type)."""
    if time.time() - _songs["at"] > 30:
        index = {}
        for path in (REPO / "src/server/Songs").rglob("*.luau"):
            m = re.search(r'^\s*Group\s*=\s*"([^"]+)"', path.read_text(encoding="utf-8"), re.M)
            if m:
                index[m.group(1)] = path
        _songs.update(at=time.time(), index=index)
    return _songs["index"]


def group_names() -> list[str]:
    return sorted(songs_index(), key=str.lower)


async def allowed(interaction: discord.Interaction) -> bool:
    if interaction.user.id in ALLOWED:
        return True
    await interaction.response.send_message("You can't use this bot.", ephemeral=True)
    return False


async def group_autocomplete(_: discord.Interaction, current: str) -> list[app_commands.Choice[str]]:
    cur = current.lower()
    names = [n for n in await blocking(group_names) if cur in n.lower()]
    return [app_commands.Choice(name=n, value=n) for n in names[:25]]


async def album_autocomplete(interaction: discord.Interaction, current: str) -> list[app_commands.Choice[str]]:
    group = (getattr(interaction.namespace, "group", None) or "").lower()
    path = next((p for g, p in (await blocking(songs_index)).items() if g.lower() == group), None)
    if not path:
        return []
    cur = current.lower()
    text = await blocking(path.read_text, "utf-8")
    albums = [a["name"] for a in cards._albums(text) if cur in a["name"].lower()]
    choices = [app_commands.Choice(name=a, value=a) for a in albums[:24]]
    if current and not any(a.lower() == cur for a in albums):
        choices.append(app_commands.Choice(name=f"{current} (new album)", value=current))
    return choices


class Confirm(discord.ui.View):
    """Upload / Cancel. With `extra`, a third button between them: choice is then "extra".
    With several keys, an "Upload with …" picker under them (`self.key`)."""

    def __init__(self, author: int, extra: str | None = None):
        super().__init__(timeout=900)
        self.author = author
        self.choice: bool | str | None = None
        self.done = asyncio.Event()
        self.key: ApiKey = default_key()
        if extra:
            button = discord.ui.Button(label=extra, style=discord.ButtonStyle.primary, row=0)

            async def pick_extra(interaction: discord.Interaction):
                await self._pick(interaction, "extra")

            button.callback = pick_extra
            self.add_item(button)
        add_key_picker(self, row=1)

    async def interaction_check(self, interaction: discord.Interaction) -> bool:
        return interaction.user.id == self.author

    async def _pick(self, interaction: discord.Interaction, ok: bool | str):
        if self.done.is_set():
            return
        self.choice = ok
        for child in self.children:
            child.disabled = True
        self.done.set()  # (first: the upload starts even if answering the click fails)
        self.stop()
        await ack(interaction, view=self)

    @discord.ui.button(label="Upload", style=discord.ButtonStyle.success)
    async def upload(self, interaction: discord.Interaction, _):
        await self._pick(interaction, True)

    @discord.ui.button(label="Cancel", style=discord.ButtonStyle.secondary)
    async def cancel(self, interaction: discord.Interaction, _):
        await self._pick(interaction, False)

    async def on_timeout(self):
        self.done.set()


# [[ Album art ]]

async def lookup_cover(group: str, album: str, year: int | None) -> dict | None:
    """The album's cover from Spotify / iTunes / Deezer (cards.find_album_art), or None."""
    try:
        return await blocking(cards.find_album_art, group, album, year, SPOTIFY_ID, SPOTIFY_SECRET)
    except Exception as e:
        print(f"[cardbot] album art lookup failed for {group} · {album}: {e}")
        return None


def cover_line(art: dict) -> str:
    return f"*{art['title']}* by {art['artist']} ({art['source']})"


async def send_image(key: ApiKey, png: bytes) -> str:
    """Starts an upload with this key (cards.upload_image), keeping track of whether Roblox says
    its account is moderated. Returns the operation id."""
    try:
        op = await blocking(cards.upload_image, key.value, GROUP_ID, png)
    except Exception as e:
        if is_moderated(e):
            key.moderated = True
        raise
    key.moderated = False
    return op


async def wait_for(op: str, key: ApiKey) -> tuple[str, str | None]:
    """Polls an upload (with the key that sent it) until moderation decides (or POLL_LIMIT runs
    out: "Pending")."""
    waited, state, asset = 0, "Pending", None
    while waited <= POLL_LIMIT:
        await asyncio.sleep(POLL_EVERY)
        waited += POLL_EVERY
        state, asset = await blocking(cards.poll_operation, key.value, op)
        if state in ("Approved", "Rejected"):
            break
    return state, asset


async def upload_cover(path: Path, group: str, album_id: str, album_title: str, art: bytes, key: ApiKey) -> tuple[str, str | None]:
    """Keeps the cover in assets/Photocards/<Group>/<Album>/Cover.jpg, uploads it and, when it's
    approved, writes the album's Cover. Returns (state, asset id)."""
    out = cards.cover_path(REPO, group, album_title)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_bytes(art)
    op = await send_image(key, art)
    state, asset = await wait_for(op, key)
    if state == "Approved" and asset:
        write(path, cards.set_album_cover(path.read_text(encoding="utf-8"), album_id, asset))
    return state, asset


def has_cover(block: str) -> bool:
    return re.search(r'^\s*Cover\s*=\s*"rbxassetid://\d+"', block, re.M) is not None


# [[ /cards ]]

@tree.command(name="cards", description="Crop photocards, upload them to Roblox and add them to an album")
@app_commands.describe(
    group="The group (from the Songs files)",
    album="The album (or type a new one)",
    photo1="A photo named by member (Haruto.jpg), or a .zip of a folder of them",
    names="Member names in photo order, instead of file names: Haruto, Jihoon",
    year="The album's year (new albums)",
    shift="Move crops down by % (negative = up): Haruto 8, Yoshi -5",
)
@app_commands.autocomplete(group=group_autocomplete, album=album_autocomplete)
async def cards_command(
    interaction: discord.Interaction,
    group: str,
    album: str,
    photo1: discord.Attachment,
    photo2: discord.Attachment | None = None,
    photo3: discord.Attachment | None = None,
    photo4: discord.Attachment | None = None,
    photo5: discord.Attachment | None = None,
    photo6: discord.Attachment | None = None,
    photo7: discord.Attachment | None = None,
    photo8: discord.Attachment | None = None,
    photo9: discord.Attachment | None = None,
    photo10: discord.Attachment | None = None,
    names: str | None = None,
    year: app_commands.Range[int, 2000, 2100] | None = None,
    shift: str | None = None,
):
    if not await allowed(interaction):
        return
    await interaction.response.defer(thinking=True)
    attachments = [p for p in (photo1, photo2, photo3, photo4, photo5, photo6, photo7, photo8, photo9, photo10) if p]

    async def go():
        await run_cards(interaction, group, album, await read_photos(attachments), names, year, shift)

    await guarded(interaction, go())


async def guarded(interaction: discord.Interaction, work):
    """Runs a command's work, telling the user a ValueError's message, or what broke."""
    try:
        await work
    except ValueError as e:
        await interaction.followup.send(str(e))
    except Exception as e:
        await interaction.followup.send(f"Something broke: `{type(e).__name__}: {e}`")
        raise


def unzip(data: bytes) -> list[tuple[str, bytes]]:
    """The photos in a zip, in name order, each named "<folder>/<file>" (or just "<file>"):
    photo_name picks the folder when it's a member (Haruto/IMG_123.jpg), else the file name
    (an album folder like Ubermansch/G-Dragon 2.jpg). The zip's own top folder is ignored."""
    out = []
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        files = [i for i in z.infolist() if not i.is_dir() and i.filename.lower().endswith(IMAGE_TYPES)]
        files = [i for i in files if not any(p.startswith(("__MACOSX", ".")) for p in PurePosixPath(i.filename).parts)]
        tops = {PurePosixPath(i.filename).parts[0] for i in files if len(PurePosixPath(i.filename).parts) > 1}
        single_top = len(tops) == 1 and all(len(PurePosixPath(i.filename).parts) > 1 for i in files)
        for info in sorted(files, key=lambda i: i.filename.lower())[:ZIP_LIMIT]:
            parts = list(PurePosixPath(info.filename).parts)
            if single_top:
                parts = parts[1:]  # "TREASURE REBOOT/Haruto.jpg" -> "Haruto.jpg"
            name = "/".join(parts[-2:])  # "Haruto/IMG_1.jpg" (photo_name decides which part counts)
            out.append((name, z.read(info)))
    return out


def photo_name(name: str, members: list[str]) -> str:
    """A zipped photo's member name: its folder when the folder is a member (or the album is
    new and has no members yet), otherwise its file name."""
    if "/" not in name:
        return name
    folder, file = name.rsplit("/", 1)
    if not members or cards.match_member(members, folder):
        return folder
    return file


async def read_photos(attachments: list[discord.Attachment]) -> list[tuple[str, bytes]]:
    photos = []
    for a in attachments:
        lower = a.filename.lower()
        if lower.endswith(".zip"):
            try:
                photos += await blocking(unzip, await a.read())
            except zipfile.BadZipFile:
                raise ValueError(f"{a.filename} isn't a zip I can open.")
        elif lower.endswith(IMAGE_TYPES):
            photos.append((a.filename, await a.read()))
    return photos


async def run_cards(interaction: discord.Interaction, group: str, album_name: str, photos: list[tuple[str, bytes]], names: str | None, year: int | None, shift: str | None):
    """Photos [(name, bytes)] -> who's who, crops, a preview with Upload / Cancel, then the upload.
    `interaction` must already be responded to (its follow-ups carry the preview)."""
    if not photos:
        raise ValueError("No photos in that (png, jpg, webp, or a .zip of them).")
    name_list = [n.strip() for n in (names or "").split(",") if n.strip()]
    if name_list and len(name_list) != len(photos):
        raise ValueError(f"`names` has {len(name_list)} names for {len(photos)} photos.")
    shifts = parse_shift(shift)
    path = songs_file(group)
    text = path.read_text(encoding="utf-8")
    group = cards.group_name(text)
    album = cards.find_album(text, album_name)

    # who's who
    picks: list[tuple[str, bytes]] = []
    unknown = []
    solo_new = album is None and cards.is_solo(text)
    known = album["members"] if album else ([group] if solo_new else [])
    photo_names = name_list or [photo_name(n, known) for n, _ in photos]
    versioned = album if album and album.get("versions", 1) > 1 else None
    if solo_new:
        # a soloist's new era: their versions, all empty yet
        versioned = {"name": album_name, "members": [group], "versions": cards.SOLO_VERSIONS, "slots": cards.version_slots([group], cards.SOLO_VERSIONS)}

    if versioned:
        block = text[album["start"]:album["end"]] if album else ""
        slots, err = cards.assign_photos(versioned, photo_names, block)
        if err:
            raise ValueError(err)
        for name, slot, (_, photo) in zip(photo_names, slots, photos):
            if slot:
                picks.append((slot, photo))
            else:
                unknown.append(name)
        if unknown:
            raise ValueError(f"Not {', '.join(versioned['members'])}: {', '.join(unknown)}. Name the photos after them (or \"{versioned['members'][0]} 2\" …).")
    vdict = versioned  # (a soloist's versions; the bands branch below reuses `versioned`)
    # a group's album: up to 3 photos per member, one per rarity band (cards.assign_bands)
    specials = album is not None and re.search(r"^\s*Specials\s*=\s*true", text[album["start"]:album["end"]], re.M)
    if not versioned and not specials:
        block = text[album["start"]:album["end"]] if album else ""
        keys, err = cards.assign_bands(album["members"] if album else None, photo_names, block)
        if err:
            raise ValueError(err)
        for name, key, (_, photo) in zip(photo_names, keys, photos):
            if key:
                picks.append((key, photo))
            else:
                unknown.append(name)
        versioned = True  # (handled: the per-name loop below is for Specials)
    for name, (_, photo) in zip([] if versioned else photo_names, photos):
        if album:
            member = cards.match_member(album["members"], name)
            if not member:
                unknown.append(name)
                continue
        else:
            member = re.sub(r"\.(png|jpe?g|webp|bmp)$", "", name, flags=re.I).replace("_", " ").strip().upper()
        if any(m == member for m, _ in picks):
            raise ValueError(f"Two photos are for {member}. Keep one (the zip or the folder may have a spare).")
        picks.append((member, photo))
    if unknown:
        raise ValueError(
            f"Not in {album['name']}: {', '.join(unknown)}.\nIts members: {', '.join(album['members'])}.\n"
            f"Rename the files, use `names`, or `/addmember` first."
        )

    # every card of the people in these photos: the new photos, the art they have now and their
    # empty cards, so a photo (new or already in) can be swapped onto another card in the preview
    block = text[album["start"]:album["end"]] if album else ""
    if vdict:
        def slots_of(key: str) -> list[str]:
            person = next((m for m in vdict["members"] if key == m or key.startswith(m + " ")), key)
            return [s for s in vdict["slots"] if s == person or s.startswith(person + " ")]
    elif specials:
        def slots_of(key: str) -> list[str]:
            return [key]
    else:
        def slots_of(key: str) -> list[str]:
            person = cards.split_band(key)[0]
            return [cards.band_key(person, b) for b in cards.BANDS]
    bands = not vdict and not specials
    crops = []
    for member, photo in picks:
        crops.append((member, await blocking(cards.crop_card, photo, shifts.get(cards.member_key(cards.split_band(member)[0]), 0.0))))
    album_title = album["name"] if album else album_name
    tiles = await build_tiles(group, album_title, block, crops, slots_of, bands)
    where = f"**{group} · {album_title}**" + ("" if album else " (new album)")

    # the album's cover, when it has none yet (a new album always)
    cover = None
    note = ""
    if not album or not has_cover(block):
        album_year = year or (int(m.group(1)) if album and (m := re.search(r"Year\s*=\s*(\d{4})", block)) else None)
        art = await lookup_cover(group, album_title, album_year)
        if art:
            cover = art["image"]
            note += f"\nAlbum art: {cover_line(art)}. It uploads with the cards; check it's the right one."
        else:
            note += "\nNo album art found on Spotify, iTunes or Deezer. Add it later with `/packart` (album:)."

    async def refresh() -> tuple[str, list[discord.File]]:
        sheet = await blocking(cards.preview_sheet, [(t["label"], t["png"]) for t in tiles],
                                        [tile_kind(t) for t in tiles], True)
        files = [discord.File(io.BytesIO(sheet), "preview.png")]
        if cover:
            files.append(discord.File(io.BytesIO(cover), "album_art.jpg"))
        return preview_text(where, tiles) + note, files

    view = CardPreview(interaction.user.id, "Upload without art" if cover else None, tiles, refresh)
    content, files = await refresh()
    preview = await interaction.followup.send(content, files=files, view=view, wait=True)
    view.message = preview
    await view.done.wait()
    channel = interaction.channel
    if not view.choice:
        await channel.send("Cancelled. Nothing was uploaded.", reference=preview)
        return
    if view.choice == "extra":
        cover = None
    crops = [(t["key"], t["png"]) for t in tiles if tile_kind(t) == "new"]
    moves = [(t["key"], t["asset"], t["png"]) for t in tiles if tile_kind(t) == "moved"]
    if not crops and not moves and not cover:
        await channel.send("Nothing changed, so nothing to upload.", reference=preview)
        return
    if busy.locked():
        await channel.send("Another batch is uploading. This one starts when it's done.", reference=preview)
    async with busy:
        await upload_batch(channel, preview, path, group, album_name, album, crops, year, cover, view.key, moves)


# [[ The preview's cards (/cards, /pinterest) ]]

def existing_png(group: str, album_title: str, key: str, asset: str) -> bytes | None:
    """A card's current art: the crop kept in assets/Photocards, else Roblox's thumbnail of it."""
    out = cards.card_path(REPO, group, album_title, key)
    if out.is_file():
        return out.read_bytes()
    return cards.asset_thumb(asset)


def tile_label(key: str, bands: bool) -> str:
    """ "HAEWON|High" -> "HAEWON · high"; in an album with rarity bands "HAEWON" -> "HAEWON · low"."""
    return f"{key} · low" if bands and "|" not in key else cards.band_label(key)


async def build_tiles(group: str, album_title: str, block: str, crops: list[tuple[str, bytes]], slots_of, bands: bool) -> list[dict]:
    """The preview's cards: for each person with a new photo, every card of theirs (slots_of), in
    order. A tile is { key, label, png, asset, orig, orig_png }: `asset` None + `png` = a new
    photo to upload; `asset` = art that's already on Roblox (its own, or moved from another card);
    `orig` = the art the card has now (put back if a swap leaves the card empty)."""
    new = dict(crops)
    tiles, seen = [], set()
    for key, _ in crops:
        for slot in slots_of(key):
            if slot in seen:
                continue
            seen.add(slot)
            orig = cards.art_id(block, slot) if block else None
            orig_png = await blocking(existing_png, group, album_title, slot, orig) if orig else None
            tile = {"key": slot, "label": tile_label(slot, bands), "orig": orig, "orig_png": orig_png}
            if slot in new:
                tile.update(png=new[slot], asset=None)
            else:
                tile.update(png=orig_png, asset=orig)
            tiles.append(tile)
    return tiles


def tile_kind(t: dict) -> str:
    """ "new" (uploads), "current" (the art it has now), "moved" (art from another card, no
    upload) or "empty"."""
    if t["asset"] is None:
        return "new" if t["png"] else "empty"
    return "current" if t["asset"] == t["orig"] else "moved"


def swap_tiles(tiles: list[dict], a: int, b: int):
    """Swaps two cards' photos. A card that had art and is left with nothing keeps its art (so
    moving a good old photo up to One of One copies it rather than emptying its old card)."""
    ta, tb = tiles[a], tiles[b]
    ta["png"], tb["png"] = tb["png"], ta["png"]
    ta["asset"], tb["asset"] = tb["asset"], ta["asset"]
    for t in (ta, tb):
        if t["asset"] is None and t["png"] is None and t["orig"]:
            t["asset"], t["png"] = t["orig"], t["orig_png"]


def preview_text(where: str, tiles: list[dict]) -> str:
    kinds = [tile_kind(t) for t in tiles]
    new, moved = kinds.count("new"), kinds.count("moved")
    lines = [f"{where}: {new} new card{'s' if new != 1 else ''} to upload" + (f", {moved} moved (no upload)" if moved else "")
             + ". Check the crops (run it again with `shift` to move one)."]
    replacing = [t["label"] for t, k in zip(tiles, kinds) if k in ("new", "moved") and t["orig"]]
    if replacing:
        lines.append(f"Replaces the art for: {', '.join(replacing)}")
    if len(tiles) >= 2:
        lines.append("-# **Swap two cards** swaps their photos: a current one moves without uploading again, "
                     "and a card left with nothing keeps the photo it has now.")
    return "\n".join(lines)


class SwapModal(discord.ui.Modal, title="Swap two cards"):
    numbers = discord.ui.TextInput(label="The two card numbers (from the preview)", placeholder="3 7", max_length=12)

    def __init__(self, preview: "CardPreview"):
        super().__init__()
        self.preview = preview

    async def on_submit(self, interaction: discord.Interaction):
        nums = [int(n) for n in re.findall(r"\d+", self.numbers.value)]
        count = len(self.preview.tiles)
        if len(nums) != 2 or nums[0] == nums[1] or not all(1 <= n <= count for n in nums):
            await interaction.response.send_message(f"Give two different numbers from 1 to {count}.", ephemeral=True)
            return
        await self.preview.swap(interaction, nums[0] - 1, nums[1] - 1)


class CardPreview(Confirm):
    """The /cards preview: Upload / Cancel (and the key picker), plus **Swap two cards**: a dropdown
    (pick two) for up to 25 cards, or a button that asks for two numbers past that."""

    def __init__(self, author: int, extra: str | None, tiles: list[dict], refresh):
        super().__init__(author, extra)
        self.tiles, self.refresh = tiles, refresh
        self.swapper: discord.ui.Item | None = None
        self.message: discord.Message | None = None
        if len(tiles) >= 2:
            self._build_swapper()

    def _build_swapper(self):
        if self.swapper:
            self.remove_item(self.swapper)
        if len(self.tiles) <= 25:
            options = [discord.SelectOption(label=f"#{i + 1} {t['label']}"[:100], description=tile_kind(t), value=str(i))
                       for i, t in enumerate(self.tiles)]
            self.swapper = discord.ui.Select(placeholder="Swap two cards (pick two)", min_values=2, max_values=2, options=options, row=2)

            async def pick(interaction: discord.Interaction):
                a, b = (int(v) for v in interaction.data["values"])
                await self.swap(interaction, a, b)
        else:
            self.swapper = discord.ui.Button(label="Swap two cards", style=discord.ButtonStyle.secondary, row=2)

            async def pick(interaction: discord.Interaction):
                await interaction.response.send_modal(SwapModal(self))
        self.swapper.callback = pick
        self.add_item(self.swapper)

    async def swap(self, interaction: discord.Interaction, a: int, b: int):
        if self.done.is_set():
            await interaction.response.send_message("That preview is finished.", ephemeral=True)
            return
        swap_tiles(self.tiles, a, b)
        self._build_swapper()
        try:
            await interaction.response.defer()
        except discord.NotFound:  # (answered too late: edit the message itself below)
            pass
        content, files = await self.refresh()
        try:
            await interaction.edit_original_response(content=content, attachments=files, view=self)
        except discord.NotFound:
            content, files = await self.refresh()
            await (interaction.message or self.message).edit(content=content, attachments=files, view=self)


async def upload_batch(channel, ref, path: Path, group: str, album_name: str, album: dict | None, crops, year: int | None,
                       cover: bytes | None = None, key: ApiKey | None = None, moves=()):
    """Uploads `crops` [(card, png)] BATCH at a time with `key`, writing each approved id into the
    album's Art. `moves` [(card, asset id, png)] are photos already on Roblox put on another card in
    the preview: written straight away, no upload. Ends with report()."""
    # (plain channel messages, not interaction follow-ups: those stop working after 15 minutes)
    key = key or default_key()
    text = path.read_text(encoding="utf-8")
    if not album:
        if cards.is_solo(text):  # a soloist's era: one person, several versions
            text, album_id = cards.add_album(text, album_name, year or dt.date.today().year, [group], cards.SOLO_VERSIONS)
        else:  # its members from the photos' names (a band photo is its member's)
            members = list(dict.fromkeys(cards.split_band(m)[0] for m, _ in crops))
            text, album_id = cards.add_album(text, album_name, year or dt.date.today().year, members)
        write(path, text)
        album = cards.find_album(text, album_id)
    album_id, album_title = album["id"], album["name"]

    # photos already on Roblox, put on another card in the preview
    for member, asset, png in moves:
        write(path, cards.set_art(path.read_text(encoding="utf-8"), album_id, member, asset))
        if png:
            out = cards.card_path(REPO, group, album_title, member)
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(png)

    # (the crops are kept in assets/Photocards once approved, Run.settle: a rejected one there would
    # show as the card's art in the next preview)
    run = Run(path, group, album_id, album_title, crops)
    run.moved = [m for m, _, _ in moves]
    control = UploadControl(run)
    status = await channel.send((f"Uploading {len(crops)} to Roblox with {key.name}, {BATCH} at a time…" if crops else "Moving the art…"),
                                reference=ref, view=control if crops else None)
    run.key = key

    async def show(what: str):
        """The progress line (with **Stop & switch key** under it while the upload runs)."""
        line = (f"Uploading with {key.name}… {len(run.approved) + len(run.rejected)}/{len(crops)} decided · ✅ {len(run.approved)} · ❌ {len(run.rejected)}"
                + (f" · ⚠️ {len(run.failed)}" if run.failed else "") + f"\n-# {what}")
        try:
            await status.edit(content=line)
        except discord.HTTPException:
            pass

    for start in range(0, len(crops), BATCH):
        if run.stopped.is_set() or run.blocked:
            run.unsent += [m for m, _ in crops[start:]]
            break
        batch = crops[start:start + BATCH]
        ops = []
        for member, png in batch:
            if run.blocked or run.stopped.is_set():
                run.unsent.append(member)
                continue
            try:
                ops.append((member, await send_image(key, png), key))
            except Exception as e:
                if is_moderated(e):
                    run.blocked = True  # (every upload with this key will fail the same way: stop sending)
                    run.unsent.append(member)
                else:
                    run.failed.append((member, str(e)))
        done = start + len(batch)
        if ops:
            # Roblox needs a while to moderate an image: wait, then poll. Once the key is refused or
            # you press Stop, poll just once (what's undecided goes under Check again)
            await show(f"Sent {done}/{len(crops)}. Waiting for Roblox's moderation on {len(ops)} (up to {POLL_LIMIT // 60} min)…")
            if not run.blocked:
                await run.pause(BATCH_WAIT)
            await run.settle(ops, 0 if run.blocked else POLL_LIMIT - BATCH_WAIT, show)
        if run.blocked:
            run.unsent += [m for m, _ in crops[done:]]
            break
        if done < len(crops):
            await show(f"Sent {done}/{len(crops)}. Next {BATCH} in 10s…")
            await run.pause(10)
    control.stop()
    try:
        await status.edit(view=None)
    except discord.HTTPException:
        pass
    blocked = run.blocked

    cover_note = None
    if cover and not blocked:
        try:
            state, cover_asset = await upload_cover(path, group, album_id, album_title, cover, key)
            cover_note = {"Approved": f"🖼️ Album art is in (`rbxassetid://{cover_asset}`).",
                          "Rejected": "🖼️ ❌ Moderation rejected the album art. Add another with `/packart` (album:)."}.get(
                state, f"🖼️ ⚠️ Album art didn't finish ({state}). Try `/checkalbumart` later.")
        except Exception as e:
            cover_note = f"🖼️ ⚠️ Album art didn't upload ({e}). Try `/checkalbumart` later."
    elif cover:
        cover_note = "🖼️ Album art wasn't sent (the key is moderated). `/checkalbumart` picks it up later."
    await run.report(channel, status, key if blocked else None, cover_note)


class Run:
    """One upload's results, kept so the buttons under its report can carry on from them:
    approved [(card, id)], rejected [card] (moderation said no to the photo: needs a new one),
    pending [(card, op, key)] (sent, no decision yet: Check again asks Roblox again; never
    re-uploaded, so nothing goes up twice), unsent [card] (not sent: the key's account is
    moderated; Retry sends these crops, with another key if you pick one) and failed
    [(card, error)] (the upload itself broke: Retry sends these too)."""

    def __init__(self, path: Path, group: str, album_id: str, album_title: str, crops):
        self.path, self.group, self.album_id, self.album_title = path, group, album_id, album_title
        self.crops = dict(crops)
        self.approved: list[tuple[str, str]] = []
        self.rejected: list[str] = []
        self.pending: list[tuple[str, str, ApiKey]] = []
        self.unsent: list[str] = []
        self.failed: list[tuple[str, str]] = []
        self.moved: list[str] = []
        self.blocked = False  # the key's account is moderated
        self.stopped = asyncio.Event()  # **Stop & switch key** was pressed
        self.key: ApiKey | None = None
        text = path.read_text(encoding="utf-8")
        album = cards.find_album(text, album_id)
        block = text[album["start"]:album["end"]] if album else ""
        # (an album with rarity bands: "HAEWON" reads "HAEWON · low" in the report)
        self.bands = bool(album) and album["versions"] == 1 and not cards.is_solo(text) and not re.search(r"^\s*Specials\s*=\s*true", block, re.M)

    def label(self, card: str) -> str:
        return tile_label(card, self.bands)

    async def pause(self, seconds: float):
        """Waits, unless **Stop & switch key** is pressed first."""
        try:
            await asyncio.wait_for(self.stopped.wait(), seconds)
        except asyncio.TimeoutError:
            pass

    async def settle(self, ops: list[tuple[str, str, ApiKey]], limit: int, show=None):
        """Polls `ops` (each with the key that sent it) until they're decided, `limit` seconds pass
        or Stop is pressed; what's still undecided goes to `pending`. A poll that errors is asked
        again later; one that says the account is moderated stops the run (`blocked`)."""
        waited, pending = 0, list(ops)
        while True:
            still = []
            for member, op, key in pending:
                try:
                    state, asset = await blocking(cards.poll_operation, key.value, op)
                except Exception as e:
                    if is_moderated(e):
                        key.moderated = True
                        self.blocked = True
                    still.append((member, op, key))
                    continue
                if state == "Approved" and asset:
                    self.approved.append((member, asset))
                    write(self.path, cards.set_art(self.path.read_text(encoding="utf-8"), self.album_id, member, asset))
                    if self.crops.get(member):  # keep the crop in the repo
                        out = cards.card_path(REPO, self.group, self.album_title, member)
                        out.parent.mkdir(parents=True, exist_ok=True)
                        out.write_bytes(self.crops[member])
                elif state == "Rejected":
                    self.rejected.append(member)
                else:
                    still.append((member, op, key))
            pending = still
            if not pending or waited >= limit or self.blocked or self.stopped.is_set():
                break
            if show:
                await show(f"Waiting for Roblox's moderation on {len(pending)} · {waited + BATCH_WAIT}s so far (gives up at {POLL_LIMIT}s)…")
            await self.pause(POLL_EVERY)
            waited += POLL_EVERY
        self.pending += pending

    def retry_crops(self) -> list[tuple[str, bytes]]:
        cards_ = list(dict.fromkeys(self.unsent + [m for m, _ in self.failed]))
        return [(m, self.crops[m]) for m in cards_ if m in self.crops]

    def redo(self) -> dict[str, list[str]]:
        """The rejected cards by person: { "HAEWON": ["HAEWON|High"] }, for **New photos** (only these
        are asked for: the approved, unsent and still-in-review ones keep their photos)."""
        text = self.path.read_text(encoding="utf-8")
        album = cards.find_album(text, self.album_id)
        members = album["members"] if album else []
        out: dict[str, list[str]] = {}
        for card in self.rejected:
            person = cards.split_band(card)[0]
            person = next((m for m in members if person == m or person.startswith(m + " ")), person)
            out.setdefault(person, []).append(card)
        return out

    async def report(self, channel, ref, blocked: ApiKey | None = None, cover_note: str | None = None):
        label = lambda ms: ", ".join(self.label(m) for m in ms)
        lines = [f"**{self.group} · {self.album_title}** (`{self.album_id}`)"]
        if blocked:
            lines[0] += (f": ⛔ Roblox says **{blocked.name}**'s account is **moderated** (HTTP 403 \"User is moderated\"), so "
                         "nothing more can upload with it until that's cleared (sign in to it on roblox.com: a warning just "
                         "needs accepting; a ban has an end time). That's the account, not these photos.")
            others = [k for k in KEYS if k is not blocked and not k.moderated]
            if others:
                lines.append(f"Pick another key below ({', '.join(k.name for k in others)}) and press **Retry** to send the rest.")
        elif self.stopped.is_set():
            lines[0] += (f": ⏹️ stopped. Pick a key below and press **Retry** to send the rest"
                         + (", or **Check again** for the ones Roblox hadn't decided." if self.pending else "."))
        else:
            lines[0] += " done."
        if cover_note:
            lines.append(cover_note)
        if self.moved:
            lines.append("↔️ Moved (no upload): " + label(self.moved))
        if self.approved:
            lines.append("✅ " + ", ".join(f"{self.label(m)} `{a}`" for m, a in self.approved)
                         + f"\nArt written to `{self.path.relative_to(REPO).as_posix()}`.")
        if self.rejected:
            lines.append("❌ Rejected by moderation: " + label(self.rejected) + ". **New photos** picks others for just these.")
        if self.pending:
            lines.append("⏳ Still in review: " + label(m for m, _, _ in self.pending) + ". **Check again** asks Roblox "
                         "(they're not uploaded again).")
        if self.unsent:
            lines.append("📦 Not sent: " + label(self.unsent) + ". **Retry** sends these crops.")
        if self.failed:
            lines.append("⚠️ Didn't upload: " + "; ".join(f"{self.label(m)}: {e}" for m, e in self.failed))
            if any("HTTP 500" in e for _, e in self.failed):
                lines.append("(HTTP 500 is Roblox's side: try again later.)")
        if len(self.rejected) >= 2:
            lines.append("Several rejections in one go: give it a while before the next batch.")
        view = AfterUpload(channel, ref, self) if (self.retry_crops() or self.rejected or self.pending) else None
        msg = await send_long(channel, "\n".join(lines), reference=ref, view=view)
        if view:
            view.message = msg


class UploadControl(discord.ui.View):
    """Under the progress line while an upload runs: **Stop & switch key** ends it now (when you
    can see the account's been moderated but Roblox is still deciding). What was sent and not yet
    decided goes under **Check again**; what wasn't sent goes under **Retry**, with a key picker."""

    def __init__(self, run: "Run"):
        super().__init__(timeout=None)
        self.run = run

    async def interaction_check(self, interaction: discord.Interaction) -> bool:
        return await allowed(interaction)

    @discord.ui.button(label="Stop & switch key", style=discord.ButtonStyle.danger)
    async def stop_now(self, interaction: discord.Interaction, button: discord.ui.Button):
        self.run.stopped.set()
        if self.run.key and len(KEYS) > 1:
            self.run.key.moderated = True  # (the pickers then start on another key; an upload that works clears it)
        button.disabled = True
        button.label = "Stopping…"
        await ack(interaction, view=self)


class AfterUpload(discord.ui.View):
    """Under an upload's report: the key picker (several keys), **Retry** (the crops that weren't
    sent or broke, not the rejected ones: moderation would just reject them again), **Check again**
    (the ones still in review: asks Roblox, never re-uploads) and **New photos** (/pinterest for
    just the rejected cards)."""

    def __init__(self, channel, ref, run: Run):
        super().__init__(timeout=3600)
        self.channel, self.ref, self.run = channel, ref, run
        self.message: discord.Message | None = None
        retry, redo = run.retry_crops(), run.redo()
        if not retry:
            self.remove_item(self.retry)
        else:
            self.retry.label = f"Retry {len(retry)}"
        if not run.pending:
            self.remove_item(self.check)
        if not redo:
            self.remove_item(self.new_photos)
        if retry:  # (only Retry uploads from here; New photos has its own picker in its preview)
            add_key_picker(self, row=1)

    async def interaction_check(self, interaction: discord.Interaction) -> bool:
        return await allowed(interaction)

    async def _close(self, interaction: discord.Interaction):
        self.stop()
        await ack(interaction, view=None)

    @discord.ui.button(label="Retry", style=discord.ButtonStyle.primary)
    async def retry(self, interaction: discord.Interaction, _):
        await self._close(interaction)
        run = self.run
        album = cards.find_album(run.path.read_text(encoding="utf-8"), run.album_id)
        if busy.locked():
            await self.channel.send("Another batch is uploading. This one starts when it's done.", reference=self.ref)
        async with busy:
            await upload_batch(self.channel, self.ref, run.path, run.group, run.album_title, album, run.retry_crops(), None, None, self.key)

    @discord.ui.button(label="Check again", style=discord.ButtonStyle.secondary)
    async def check(self, interaction: discord.Interaction, _):
        await self._close(interaction)
        old = self.run
        run = Run(old.path, old.group, old.album_id, old.album_title, [])
        run.crops = {m: png for m, png in old.crops.items() if m in {p for p, _, _ in old.pending}}
        await run.settle(old.pending, 0)
        await run.report(self.channel, self.ref)

    @discord.ui.button(label="New photos", style=discord.ButtonStyle.secondary)
    async def new_photos(self, interaction: discord.Interaction, _):
        self.stop()
        await ack(interaction, view=None)
        redo = self.run.redo()
        await guarded(interaction, run_pinterest(interaction, self.run.group, self.run.album_title, ", ".join(redo), None, None, None, only=redo))

    async def on_timeout(self):
        if self.message:
            try:
                await self.message.edit(view=None)
            except discord.HTTPException:
                pass


# [[ /pinterest ]]

_thumbs: dict[str, bytes | None] = {}  # pin url -> its small copy (kept for the bot's run)


def _thumb(url: str) -> bytes | None:
    if url not in _thumbs:
        try:
            _thumbs[url] = cards.download(cards.pin_thumb_url(url))
        except Exception:
            try:
                _thumbs[url] = cards.download(url)
            except Exception:
                _thumbs[url] = None
    return _thumbs[url]


class ChannelTarget:
    """Stands in for an interaction once the picking is done in the browser (an interaction's
    follow-ups stop working after 15 minutes): followup.send posts in the channel instead."""

    def __init__(self, channel, user):
        self.channel, self.user, self.followup = channel, user, self

    async def send(self, content=None, *, ephemeral=False, wait=False, **kwargs):
        return await self.channel.send(content, **kwargs)


class PinRun:
    """A /pinterest run over one or more members, picked in the browser (picker.html, served by
    the bot on this PC: PICKER_PORT). Searches each member in turn in the background (the page
    shows each one as it comes in), keeps the picks as you make them (a refresh keeps them), and
    on **Send to Discord** sends every picked pin through run_cards together: one preview and one
    Upload for the lot, in the channel /pinterest was run in."""

    def __init__(self, author: int, group: str, album_name: str, label: str, members: list[str], most: int,
                 search: str | None, year: int | None, shift: str | None, only: dict[str, list[str]] | None = None):
        self.author, self.group, self.album_name, self.label = author, group, album_name, label
        self.members, self.most, self.search, self.year, self.shift = members, most, search, year, shift
        self.only = only or {}  # person -> the exact cards to find (after a rejection: just those)
        self.kept: list[tuple[str, str, dict]] = []
        self.token = secrets.token_urlsafe(16)
        self.state = {m: {"status": "waiting", "note": "", "query": "", "pins": [], "picks": {}, "slots": self._slots(m)}
                      for m in members}
        self.tasks: list[asyncio.Task] = []
        self.target: ChannelTarget | None = None
        self.message: discord.Message | None = None
        self.closed = False
        self.started = time.time()
        self.art_cache: dict[str, bytes] = {}  # Art key -> its current picture, for the page

    def _slots(self, member: str) -> list[dict]:
        """The member's cards to pick for: [{ key, label, art (its Art key), asset (the art it has
        now, or None) }]. A group member's three (low, high, One of One), a soloist's versions
        ("IU", "IU 2" …). Cards with art are there too, showing it: picking one replaces it. After
        a rejection (`only`), just the rejected cards."""
        text = songs_file(self.group).read_text(encoding="utf-8")
        album = cards.find_album(text, self.album_name)
        block = text[album["start"]:album["end"]] if album else ""
        names = {"": "Low rarities", "High": "Lucky Draw–Polaroid", "One": "One of One"}
        if cards.is_solo(text):
            if album:
                keys = [c for c in album["slots"] if c == member or c.startswith(member + " ")]
            else:
                keys = cards.version_slots([member], cards.SOLO_VERSIONS)
            keys = [k for k in keys if k in self.only[member]] if member in self.only else keys
            out = [{"key": k, "label": f"Version {k[len(member) + 1:] if k != member else 1}", "art": k} for k in keys]
        else:
            bands = [cards.split_band(c)[1] for c in self.only[member]] if member in self.only else cards.BANDS
            out = [{"key": b or "low", "label": names[b], "art": cards.band_key(member, b)} for b in cards.BANDS if b in bands]
        for slot in out:
            slot["asset"] = cards.art_id(block, slot["art"]) if block else None
        return out

    async def _search(self, member: str, query: str | None = None) -> list[dict]:
        """The member's pins. Pinterest sometimes gives a search nothing at all (WINTER's LEMONADE
        search did, every time, while her bandmates' worked), so an empty answer steps down to
        broader searches: without "photocard", without the album, then just group + name.
        `query` (typed in the page): just that search."""
        name = member.title() if member.isupper() else member  # ("WINTER" -> "Winter": how people tag her)
        if query:
            queries = [query]
        else:
            queries = [f"{self.group} {name} {self.search or self.label + ' photocard'}"]
            if not self.search:
                queries += [f"{self.group} {name} {self.label}", f"{self.group} {name} photocard", f"{self.group} {name}"]
        st = self.state[member]
        last = ""
        async with searching:  # (one at a time: Pinterest blocks quick repeat searches)
            st["status"] = "searching"
            for n, q in enumerate(dict.fromkeys(queries)):
                if n:
                    await asyncio.sleep(8)
                st["query"] = q
                try:
                    pins = await blocking(cards.pinterest_search, member, self.group, self.label, PIN_LIMIT, PIN_COOKIES, q)
                except cards.EmptySearch as e:
                    last = str(e)
                    continue
                st["note"] = f"From the wider search \"{q}\"." if n else ""
                return pins
        st["note"] = (f"Pinterest sent nothing back for \"{queries[-1]}\". Try other words below (her Korean name, the "
                      "album's other title), or add her photos with /cards." + (f" gallery-dl: {last[-160:]}" if last else ""))
        return []

    async def _run_search(self, member: str, query: str | None = None):
        st = self.state[member]
        try:
            pins = await self._search(member, query)
        except asyncio.CancelledError:
            raise
        except Exception as e:
            st.update(status="failed", note=f"The search failed: {e}")
            return
        st["pins"], st["picks"] = pins, {}
        st["status"] = "ready" if pins else "empty"

    async def _search_all(self):
        for member in self.members:
            if self.state[member]["status"] == "waiting":
                await self._run_search(member)

    def research(self, member: str, query: str):
        self.state[member].update(status="waiting", pins=[], picks={}, note="")
        self.tasks.append(asyncio.create_task(self._run_search(member, query.strip() or None)))

    def url(self) -> str:
        return f"http://127.0.0.1:{PICKER_PORT}/pick/{self.token}"

    def as_json(self) -> dict:
        return {
            "group": self.group, "album": self.label, "closed": self.closed,
            "members": [{"name": m, "status": st["status"], "note": st["note"], "query": st["query"],
                         "slots": [{"key": sl["key"], "label": sl["label"],
                                    "current": f"/api/{self.token}/art?k={quote(sl['art'])}" if sl["asset"] else None}
                                   for sl in st["slots"]], "picks": st["picks"],
                         "pins": [{"url": p["url"], "thumb": cards.pin_thumb_url(p["url"]), "title": p["title"],
                                   "link": p["link"], "score": p["score"]} for p in st["pins"]]}
                        for m, st in self.state.items()],
        }

    async def start(self, interaction: discord.Interaction):
        """Opens the picker: searches start, the page opens in the browser on this PC, and the
        channel gets its link."""
        if not picker_server["running"]:
            raise ValueError(f"The picker page isn't running (port {PICKER_PORT} may be in use: set PICKER_PORT in .env and restart the bot).")
        pickers[self.token] = self
        self.target = ChannelTarget(interaction.channel, interaction.user)
        self.tasks.append(asyncio.create_task(self._search_all()))
        who = ", ".join(self.members)
        self.message = await interaction.followup.send(
            f"**{self.group} · {self.label}**: pick the pins in your browser ({who}).\n{self.url()}\n"
            "-# It opened on this PC. **Send to Discord** there brings the preview back here.", wait=True)
        try:
            webbrowser.open(self.url())
        except Exception:
            pass

    async def finish(self, picks: dict[str, dict[str, int]]):
        """The page's **Send to Discord**: picks = { member: { slot: pin index } }."""
        if self.closed:
            return
        self.closed = True
        for task in self.tasks:
            task.cancel()  # (searches nobody needs; the gallery-dl already running finishes on its own)
        for member in self.members:
            st = self.state[member]
            got = picks.get(member) or {}
            for key in (sl["key"] for sl in st["slots"]):
                i = got.get(key)
                if isinstance(i, int) and 0 <= i < len(st["pins"]):
                    self.kept.append((member, key, st["pins"][i]))
        if self.message:
            try:
                await self.message.edit(content=self.message.content.split("\n")[0].replace("pick the pins in your browser", "picked in the browser")
                                        + f" {len(self.kept)} pin{'s' if len(self.kept) != 1 else ''}.")
            except discord.HTTPException:
                pass
        await guarded(self.target, self.upload(self.target))
        pickers.pop(self.token, None)

    async def cancel(self):
        self.closed = True
        for task in self.tasks:
            task.cancel()
        pickers.pop(self.token, None)
        if self.message:
            try:
                await self.message.edit(content=self.message.content.split("\n")[0] + " Cancelled in the browser: nothing uploaded.")
            except discord.HTTPException:
                pass

    async def upload(self, interaction):
        if not self.kept:
            await interaction.followup.send("Nothing picked, so nothing to upload.")
            return
        await interaction.followup.send(f"Downloading {len(self.kept)} pin{'s' if len(self.kept) != 1 else ''} and cropping…")
        photos = []  # (a group member's: "<member> low / high / one.jpg"; a soloist's fill their versions in order)
        solo = cards.is_solo(songs_file(self.group).read_text(encoding="utf-8"))
        for member, slot, pin in self.kept:
            try:
                if solo:  # (a rejected version is named exactly, "IU 3" / "IU 1"; else the next empty one)
                    name = f"{member}.jpg" if slot.isdigit() else f"{member} 1.jpg" if slot == member else f"{slot}.jpg"
                else:
                    name = f"{member} {slot}.jpg"
                photos.append((name, await blocking(cards.download, pin["url"])))
            except Exception as e:
                raise ValueError(f"Couldn't download {member}'s pin ({pin['url']}): {e}")
        shift = self.shift
        if shift and re.fullmatch(r"\s*-?\d+(?:\.\d+)?\s*%?\s*", shift):  # a bare "8": every member
            shift = ", ".join(f"{m} {shift.strip()}" for m in dict.fromkeys(m for m, _, _ in self.kept))
        await run_cards(interaction, self.group, self.album_name, photos, None, self.year, shift)


# [[ The picker page (http://127.0.0.1:PICKER_PORT/pick/<token>) ]]
# Only this PC can open it (bound to 127.0.0.1, Host checked), and only with a run's secret token.

pickers: dict[str, PinRun] = {}
picker_server = {"running": False}
PICKER_HTML = HERE / "picker.html"
PICKER_MAX_AGE = 6 * 3600  # a run's page stops working after this long


def _run_for(request: web.Request) -> PinRun:
    run = pickers.get(request.match_info["token"])
    if not run or time.time() - run.started > PICKER_MAX_AGE:
        raise web.HTTPNotFound(text="This picker has finished or expired. Run /pinterest again.")
    return run


@web.middleware
async def _local_only(request: web.Request, handler):
    if request.host not in (f"127.0.0.1:{PICKER_PORT}", f"localhost:{PICKER_PORT}"):
        raise web.HTTPForbidden(text="Open the picker from this PC.")
    if request.method == "POST" and request.headers.get("Origin") not in (None, f"http://127.0.0.1:{PICKER_PORT}", f"http://localhost:{PICKER_PORT}"):
        raise web.HTTPForbidden(text="Wrong origin.")
    return await handler(request)


async def _page(request: web.Request):
    _run_for(request)
    return web.FileResponse(PICKER_HTML, headers={"Cache-Control": "no-store"})


async def _state(request: web.Request):
    return web.json_response(_run_for(request).as_json())


async def _save(request: web.Request):
    """Keeps the page's picks as they're made (so a refresh keeps them): { member, picks }."""
    run = _run_for(request)
    body = await request.json()
    st = run.state.get(body.get("member"))
    if st is not None:
        st["picks"] = {k: int(v) for k, v in (body.get("picks") or {}).items() if str(v).lstrip("-").isdigit()}
    return web.json_response({"ok": True})


async def _research(request: web.Request):
    run = _run_for(request)
    body = await request.json()
    if body.get("member") not in run.state:
        raise web.HTTPBadRequest(text="No such member in this run.")
    run.research(body["member"], str(body.get("query") or "")[:200])
    return web.json_response({"ok": True})


async def _finish(request: web.Request):
    run = _run_for(request)
    body = await request.json()
    asyncio.create_task(run.finish(body.get("picks") or {}))
    return web.json_response({"ok": True})


async def _cancel(request: web.Request):
    await _run_for(request).cancel()
    return web.json_response({"ok": True})


async def _art(request: web.Request):
    """A card's current art (the crop kept in assets/Photocards, else Roblox's thumbnail of it)."""
    run = _run_for(request)
    key = request.query.get("k", "")
    slot = next((sl for st in run.state.values() for sl in st["slots"] if sl["art"] == key and sl["asset"]), None)
    if not slot:
        raise web.HTTPNotFound()
    data = run.art_cache.get(key)
    if data is None:
        data = run.art_cache[key] = await blocking(existing_png, run.group, run.label, key, slot["asset"]) or b""
    if not data:
        raise web.HTTPNotFound()
    return web.Response(body=data, content_type="image/png", headers={"Cache-Control": "max-age=600"})


async def _img(request: web.Request):
    """A pin's image through the bot, for when the browser can't load it from Pinterest directly."""
    _run_for(request)
    url = request.query.get("u", "")
    if not re.match(r"^https://i\.pinimg\.com/", url):
        raise web.HTTPBadRequest()
    data = await blocking(_thumb, url)
    if not data:
        raise web.HTTPNotFound()
    return web.Response(body=data, content_type="image/jpeg", headers={"Cache-Control": "max-age=3600"})


async def start_picker_server():
    app = web.Application(middlewares=[_local_only])
    app.add_routes([
        web.get("/pick/{token}", _page),
        web.get("/api/{token}", _state),
        web.get("/api/{token}/img", _img),
        web.get("/api/{token}/art", _art),
        web.post("/api/{token}/picks", _save),
        web.post("/api/{token}/search", _research),
        web.post("/api/{token}/finish", _finish),
        web.post("/api/{token}/cancel", _cancel),
    ])
    runner = web.AppRunner(app, access_log=None)
    await runner.setup()
    try:
        await web.TCPSite(runner, "127.0.0.1", PICKER_PORT).start()
        picker_server["running"] = True
        print(f"[cardbot] picker page on http://127.0.0.1:{PICKER_PORT}")
    except OSError as e:
        print(f"[cardbot] couldn't start the picker page on port {PICKER_PORT} ({e}). Set PICKER_PORT in .env.")


@tree.command(name="pinterest", description="Find photocards on Pinterest (a member, several, or all missing art) and upload like /cards")
@app_commands.describe(
    group="The group (from the Songs files)",
    album="The album (or type a new one)",
    member="Optional: one member, or several (Haewon, Lily). Leave it out for everyone in the album with no art",
    search="Optional: words instead of \"<album> photocard\" (the group and member are always searched)",
    year="The album's year (new albums)",
    shift="Move crops down by % (negative = up): 8 for everyone, or Haewon 8, Lily -5",
)
@app_commands.autocomplete(group=group_autocomplete, album=album_autocomplete)
async def pinterest_command(interaction: discord.Interaction, group: str, album: str, member: str | None = None,
                            search: str | None = None, year: app_commands.Range[int, 2000, 2100] | None = None,
                            shift: str | None = None):
    if not await allowed(interaction):
        return
    await interaction.response.defer(thinking=True)
    await guarded(interaction, run_pinterest(interaction, group, album, member, search, year, shift))


async def run_pinterest(interaction: discord.Interaction, group: str, album_name: str, member: str | None,
                        search: str | None, year: int | None, shift: str | None, only: dict[str, list[str]] | None = None):
    """`only` (from **New photos** after an upload): person -> the cards to find, so only the
    rejected ones are asked for, not every card they're missing."""
    text = songs_file(group).read_text(encoding="utf-8")
    group = cards.group_name(text)
    album = cards.find_album(text, album_name)
    solo = cards.is_solo(text)
    asked = [n.strip() for n in (member or "").split(",") if n.strip()]
    if album:
        block = text[album["start"]:album["end"]]
        unknown = [n for n in asked if not cards.match_member(album["members"], n)]
        if unknown:  # (checked before searching, so a typo doesn't cost a search)
            raise ValueError(f"Not in {album['name']}: {', '.join(unknown)}. Its members: {', '.join(album['members'])}. Or `/addmember` first.")
        members = [cards.match_member(album["members"], n) for n in asked]
        if not members:  # everyone with a card that has no art yet (a group member: any of her 3 photos)
            members = [m for m in album["members"]
                       if any(not cards.has_art(block, s) for s in album["slots"] if s == m or s.startswith(m + " "))
                       or (not solo and cards.missing_bands(block, m) > 0)]
            if not members:
                raise ValueError(f"Everyone in {album['name']} has art. Name members in `member` to replace theirs.")
    else:
        latest = cards.latest_members(text)
        # a name from the group's lineup keeps its spelling there (so the card ids match), else upper case
        members = [group] if solo else [cards.match_member(latest, n) or n.upper() for n in asked]
        if not members:  # the group's lineup = its newest album's members
            members = latest
            if not members:
                raise ValueError(f"{group} has no albums with members yet, so list them in `member` (Haewon, Lily, …).")
            await interaction.followup.send(f"**{album_name}** is a new album: searching for {group}'s members from their newest "
                                            f"album ({', '.join(members)}). If the lineup changed, list them in `member`.")
    members = list(dict.fromkeys(members))
    # how many to keep per member: a soloist's versions, or a group member's photos still missing
    # (up to 3: low rarities, high, One of One, kept in that order)
    if solo:
        most = album["versions"] if album else cards.SOLO_VERSIONS
    elif album:
        most = max(1, max(cards.missing_bands(text[album["start"]:album["end"]], m) for m in members))
    else:
        most = len(cards.BANDS)
    label = album["name"] if album else album_name
    await PinRun(interaction.user.id, group, album_name, label, members, most, search, year, shift, only).start(interaction)


# [[ /packart ]]

@tree.command(name="packart", description="Set a group's cover art (its pack sleeve and binder header)")
@app_commands.describe(group="The group (from the Songs files)", photo="An album cover or group photo (cropped to a square)",
                       album="Optional: this album's own cover (its binder page). Leave it out for the group's art")
@app_commands.autocomplete(group=group_autocomplete, album=album_autocomplete)
async def packart_command(interaction: discord.Interaction, group: str, photo: discord.Attachment, album: str | None = None):
    if not await allowed(interaction):
        return
    await interaction.response.defer(thinking=True)
    try:
        path = songs_file(group)
        group = cards.group_name(path.read_text(encoding="utf-8"))
        art = await blocking(cards.square_art, await photo.read())
        text = path.read_text(encoding="utf-8")
        target = cards.find_album(text, album) if album else None
        if album and not target:
            raise ValueError(f"{group} has no album called {album}. Pick one from the list.")
        if target:
            had = re.search(r'Cover\s*=\s*"rbxassetid', text[target["start"]:target["end"]]) is not None
        else:
            had = re.search(r'PackArt\s*=\s*"rbxassetid', text) is not None
        what = f"**{group} · {target['name']}** album cover" if target else f"**{group}** cover art"
        view = Confirm(interaction.user.id)
        preview = await interaction.followup.send(
            what + (" (replaces the current one)" if had else "") + ". Upload?",
            file=discord.File(io.BytesIO(art), "cover.jpg"), view=view, wait=True)
        await view.done.wait()
        if not view.choice:
            await interaction.channel.send("Cancelled. Nothing was uploaded.", reference=preview)
            return
        async with busy:
            out = cards.cover_path(REPO, group, target["name"]) if target else cards.pack_art_path(REPO, group)
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(art)
            try:
                op = await send_image(view.key, art)
            except Exception as e:
                if not is_moderated(e):
                    raise
                others = [k.name for k in KEYS if not k.moderated]
                await interaction.channel.send(f"⛔ Roblox says **{view.key.name}**'s account is moderated, so nothing uploaded. "
                                               + (f"Run it again and pick {' or '.join(others)}." if others else
                                                  "Sign in to it on roblox.com to clear it, then run it again."), reference=preview)
                return
            state, asset = await wait_for(op, view.key)
            if state == "Approved" and asset and target:
                write(path, cards.set_album_cover(path.read_text(encoding="utf-8"), target["id"], asset))
                await interaction.channel.send(f"✅ {what} is in (`rbxassetid://{asset}`).", reference=preview)
            elif state == "Approved" and asset:
                write(path, cards.set_pack_art(path.read_text(encoding="utf-8"), asset))
                ids = REPO / "assets/Photocards/Groups/packart_ids.json"
                try:
                    import json
                    table = json.loads(ids.read_text(encoding="utf-8")) if ids.exists() else {}
                    table[group] = str(asset)
                    ids.write_text(json.dumps(table, ensure_ascii=False), encoding="utf-8")
                except Exception:
                    pass
                await interaction.channel.send(f"✅ **{group}** cover art is in (`rbxassetid://{asset}`).", reference=preview)
            elif state == "Rejected":
                await interaction.channel.send(f"❌ Moderation rejected **{group}**'s cover. Try another image.", reference=preview)
            else:
                await interaction.channel.send(f"⚠️ Still in review after {POLL_LIMIT}s (operation {op}). Run it again later.", reference=preview)
    except ValueError as e:
        await interaction.followup.send(str(e))
    except Exception as e:
        await interaction.followup.send(f"Something broke: `{type(e).__name__}: {e}`")
        raise


# [[ /checkalbumart ]]

def albums_without_cover(only_group: str | None) -> tuple[list[dict], int]:
    """Every album with no Cover: [{ path, group, id, name, year }], plus how many game eras
    ("Christmas '26") were left out."""
    paths = [songs_file(only_group)] if only_group else sorted((REPO / "src/server/Songs").rglob("*.luau"))
    out, eras = [], 0
    for path in paths:
        text = path.read_text(encoding="utf-8")
        if not re.search(r'^\s*Group\s*=\s*"', text, re.M):
            continue
        group = cards.group_name(text)
        for a in cards._albums(text):
            block = text[a["start"]:a["end"]]
            if has_cover(block):
                continue
            if cards.NOT_RELEASED.match(a["name"]):
                eras += 1
                continue
            y = re.search(r"Year\s*=\s*(\d{4})", block)
            out.append({"path": path, "group": group, "id": a["id"], "name": a["name"], "year": int(y.group(1)) if y else None})
    return out, eras


async def send_long(channel, text: str, **kwargs):
    """Sends text in pieces under Discord's 2000-character limit (kwargs go with the first; a
    `view` goes with the last, so its buttons sit under the whole message). Returns the last piece."""
    view = kwargs.pop("view", None)
    chunk = ""
    for line in text.split("\n"):
        if len(chunk) + len(line) + 1 > 1900:
            await channel.send(chunk, **kwargs)
            kwargs = {}
            chunk = ""
        chunk += line + "\n"
    if chunk.strip():
        return await channel.send(chunk, **kwargs, **({"view": view} if view else {}))


@tree.command(name="checkalbumart", description="Find and upload the covers of albums that have none (Spotify, iTunes, Deezer)")
@app_commands.describe(group="Only this group (leave it out for every album in the game)",
                       skip="Album names to leave out, when a cover it found is wrong: Palette, DRIP")
@app_commands.autocomplete(group=group_autocomplete)
async def checkalbumart_command(interaction: discord.Interaction, group: str | None = None, skip: str | None = None):
    if not await allowed(interaction):
        return
    await interaction.response.defer(thinking=True)
    try:
        todo, eras = albums_without_cover(group)
        skipped = {cards.slug(s) for s in (skip or "").split(",") if s.strip()}
        todo = [a for a in todo if cards.slug(a["name"]) not in skipped and cards.slug(f"{a['group']} {a['name']}") not in skipped]
        if not todo:
            await interaction.followup.send("Every album has its art." + (f" ({eras} game eras like Christmas '26 have none to find.)" if eras else ""))
            return
        status = await interaction.followup.send(f"Looking up {len(todo)} album{'s' if len(todo) != 1 else ''} with no art…", wait=True)
        found, missing = [], []
        for i, a in enumerate(todo, 1):
            art = await lookup_cover(a["group"], a["name"], a["year"])
            (found if art else missing).append((a, art))
            if i % 5 == 0 or i == len(todo):
                await status.edit(content=f"Looking up album art… {i}/{len(todo)} · found {len(found)}")
            if i < len(todo):
                await asyncio.sleep(LOOKUP_WAIT)

        channel = interaction.channel
        lines = []
        if found:
            lines.append(f"**Found {len(found)}:**")
            lines += [f"{n}. {a['group']} · {a['name']}: {cover_line(art)}" for n, (a, art) in enumerate(found, 1)]
        if missing:
            lines.append(f"**Not found ({len(missing)}):** " + ", ".join(f"{a['group']} · {a['name']}" for a, _ in missing)
                         + "\nAdd these by hand with `/packart` (album:).")
        if eras:
            lines.append(f"({eras} game eras like Christmas '26 left out: there's no real album to find.)")
        if not found:
            await send_long(channel, "\n".join(lines), reference=status)
            return
        await send_long(channel, "\n".join(lines), reference=status)
        sheet = await blocking(cards.cover_sheet, [(f"{n}. {a['group']} · {a['name']}", art["image"]) for n, (a, art) in enumerate(found, 1)])
        view = Confirm(interaction.user.id)
        preview = await channel.send(
            f"Upload these {len(found)} covers? If one is wrong, Cancel and run it again with `skip:` (its album name).",
            file=discord.File(io.BytesIO(sheet), "album_art.png"), view=view)
        await view.done.wait()
        if not view.choice:
            await channel.send("Cancelled. Nothing was uploaded.", reference=preview)
            return
        if busy.locked():
            await channel.send("Another batch is uploading. This one starts when it's done.", reference=preview)
        async with busy:
            await upload_covers(channel, preview, found, view.key)
    except ValueError as e:
        await interaction.followup.send(str(e))
    except Exception as e:
        await interaction.followup.send(f"Something broke: `{type(e).__name__}: {e}`")
        raise


async def upload_covers(channel, ref, found: list[tuple[dict, dict]], key: ApiKey):
    """Uploads covers BATCH at a time (like /cards) with `key`, writing each album's Cover once
    approved. Stops when the key's account is moderated (the rest are left for next time)."""
    status = await channel.send(f"Uploading {len(found)} covers to Roblox with {key.name}, {BATCH} at a time…", reference=ref)
    approved, rejected, failed = [], [], []
    for start in range(0, len(found), BATCH):
        if key.moderated:
            failed += [(f"{a['group']} · {a['name']}", "not sent (the key is moderated)") for a, _ in found[start:]]
            break
        batch = found[start:start + BATCH]
        results = await asyncio.gather(*(upload_cover(a["path"], a["group"], a["id"], a["name"], art["image"], key) for a, art in batch),
                                       return_exceptions=True)
        for (a, _), result in zip(batch, results):
            label = f"{a['group']} · {a['name']}"
            if isinstance(result, Exception):
                failed.append((label, str(result)))
            elif result[0] == "Approved":
                approved.append(label)
            elif result[0] == "Rejected":
                rejected.append(label)
            else:
                failed.append((label, "still in review"))
        done = start + len(batch)
        await status.edit(content=f"Uploading covers… {done}/{len(found)} · ✅ {len(approved)} · ❌ {len(rejected)}" + (f" · ⚠️ {len(failed)}" if failed else ""))
        if done < len(found):
            await asyncio.sleep(BATCH_WAIT)
    lines = [f"Album art done: ✅ {len(approved)}" + (f" · ❌ {len(rejected)}" if rejected else "") + (f" · ⚠️ {len(failed)}" if failed else "")]
    if rejected:
        lines.append("❌ Rejected by moderation: " + ", ".join(rejected) + ". Add another image with `/packart` (album:).")
    if failed:
        lines.append("⚠️ Didn't finish: " + "; ".join(f"{m}: {e}" for m, e in failed) + ". `/checkalbumart` again picks them up.")
    if len(rejected) >= 2:
        lines.append("Several rejections in one go: give it a while before the next batch.")
    await send_long(channel, "\n".join(lines), reference=status)


# [[ /keys ]]

@tree.command(name="keys", description="The Roblox API keys the bot can upload with, and which are moderated")
async def keys_command(interaction: discord.Interaction):
    if not await allowed(interaction):
        return
    lines = [f"{'⛔' if k.moderated else '✅'} **{k.name}**" + (" (moderated: Roblox refused it this run)" if k.moderated else "")
             + (" · default" if k is default_key() else "") for k in KEYS]
    lines.append("-# Add more in `.env` as `ROBLOX_API_KEY_2`, `ROBLOX_API_KEY_3` … (and `ROBLOX_API_KEY_2_NAME` to name one), "
                 "then restart the bot. Each preview has an **Upload with** picker.")
    await interaction.response.send_message("\n".join(lines), ephemeral=True)


# [[ /albums, /addmember ]]

@tree.command(name="albums", description="A group's albums and which members are missing art")
@app_commands.autocomplete(group=group_autocomplete)
async def albums_command(interaction: discord.Interaction, group: str):
    if not await allowed(interaction):
        return
    try:
        path = songs_file(group)
    except ValueError as e:
        await interaction.response.send_message(str(e), ephemeral=True)
        return
    text = path.read_text(encoding="utf-8")
    out = [f"**{cards.group_name(text)}** (`{path.relative_to(REPO).as_posix()}`)"]
    albums = cards._albums(text)
    if not albums:
        out.append("No albums yet.")
    for a in albums:
        block = text[a["start"]:a["end"]]
        have = [m for m in a["slots"] if cards.has_art(block, m)]  # (a soloist's versions count one by one)
        missing = [m for m in a["slots"] if m not in have]
        out.append(f"• **{a['name']}** `{a['id']}`: {len(have)}/{len(a['slots'])} with art" + (f" (missing: {', '.join(missing)})" if missing else ""))
    await interaction.response.send_message("\n".join(out))


@tree.command(name="addmember", description="Add a member to an album that already exists")
@app_commands.autocomplete(group=group_autocomplete, album=album_autocomplete)
async def addmember_command(interaction: discord.Interaction, group: str, album: str, name: str):
    if not await allowed(interaction):
        return
    try:
        path = songs_file(group)
        text = path.read_text(encoding="utf-8")
        a = cards.find_album(text, album)
        if not a:
            raise ValueError(f"No album {album!r} in {cards.group_name(text)}.")
        name = name.strip().upper()
        if cards.match_member(a["members"], name):
            raise ValueError(f"{name} is already in {a['name']}.")
        write(path, cards.add_members(text, a["id"], [name]))
    except ValueError as e:
        await interaction.response.send_message(str(e), ephemeral=True)
        return
    await interaction.response.send_message(f"Added **{name}** to {a['name']}.")


# [[ Discord ]]

@client.event
async def on_ready():
    if not picker_server.get("started"):  # (on_ready runs again after a reconnect)
        picker_server["started"] = True
        await start_picker_server()
        asyncio.create_task(loop_watch())
    # GUILD_ID: the commands show up in that server straight away; without it they're global
    # and can take up to an hour to appear the first time
    if GUILD_ID:
        guild = discord.Object(id=GUILD_ID)
        tree.copy_global_to(guild=guild)
        synced = await tree.sync(guild=guild)
    else:
        synced = await tree.sync()
    print(f"[cardbot] logged in as {client.user} · {len(synced)} slash commands · repo {REPO} · group {GROUP_ID}"
          f" · keys: {', '.join(k.name for k in KEYS)}")
    if not ALLOWED:
        print("[cardbot] ALLOWED_USERS is empty: nobody can use the bot. Put your Discord user id in .env")


if __name__ == "__main__":
    client.run(TOKEN)
