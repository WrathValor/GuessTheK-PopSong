# K-POPPED! card bot

Post photocards in Discord → they're cropped, uploaded to Roblox (group 430052409), checked by
moderation, saved in `assets/Photocards/…` and written into the album's `Art` in the group's
Songs file. Runs on your PC, in this repo, so Rojo syncs the new art into Studio straight away.

## Use it

```
/cards group:TREASURE album:REBOOT photo1:… photo2:… …
```
`group` and `album` autocomplete from the Songs files (type a new album name to add one). Attach
up to 10 photos (`photo1`…`photo10`), each named by member (`Haruto.jpg`, `Jihoon.png`; any
capitalisation, `I.N` = `in`). The bot replies with a preview: **Upload** or **Cancel**.

**A whole folder:** Discord can't send folders, so zip it (right-click → Send to → Compressed
folder) and attach the .zip as `photo1`. Any number of photos (up to 60). Name the photos by
member, or put each in a folder named after the member (`Haruto/IMG_123.jpg`). Discord's upload
limit is 10 MB without Nitro, so a big set may need two zips (`photo1`, `photo2`).

Optional fields:

| field | what it does |
|---|---|
| `names` | member names in photo order, instead of file names: `Haruto, Jihoon, Yoshi` |
| `year` | the year, when the album is new |
| `shift` | moves crops down (or up, negative) by that % of the photo: `Haruto 8, Yoshi -5` |

- An album that isn't in the Songs file yet is added (members = the photos, no songs).
- In an album that's already there, a name that isn't a member is refused, because it would
  create a new card id. Fix the name, or `/addmember` first.
- Uploading again for a member replaces their art (the preview says so).
- `/albums` lists a group's albums and who's missing art.
- **Soloists** (IU, YENA…) get 5 cards per era (`Versions = 5`). Name every photo after them
  (`IU.jpg`, or a zip of an `IU/` folder): they fill the versions with no art yet, in order.
  `IU 3.jpg` picks version 3 (replacing its art if it has some); `IU 1.jpg` is the first card.
  A new album for a soloist is added with `Versions = 5`.

### The preview: swapping cards

The preview shows **every card** of the people in your photos, numbered: the new photos (**new**),
the art they have now (**current**) and their empty cards (**empty**). Pick two in **Swap two
cards** (or, past 25 cards, press it and type two numbers) to swap their photos:

- An old photo that's better than the new ones (all art from before the rarity bands sits on the
  low card) can go up to One of One: swap it with the new One of One photo. It's **moved**, not
  uploaded again, and the new photo goes on the low card instead.
- A photo on the wrong card or the wrong member: swap it back.
- A card left with nothing keeps the art it has now, so moving an old photo copies it.

### Several API keys

Put more keys in `.env` (`ROBLOX_API_KEY_2`, `ROBLOX_API_KEY_3` …, optionally `ROBLOX_API_KEY_2_NAME`).
Every preview then has an **Upload with** picker; `/keys` lists them. When Roblox says a key's
account is **moderated**, the batch stops and the report splits it up:

- ✅ approved: written in, nothing to do
- ❌ rejected: **New photos** opens `/pinterest` for **just those cards** (not the approved or unsent ones)
- ⏳ still in review: **Check again** asks Roblox (never uploaded twice)
- 📦 not sent: pick another key and press **Retry**

That key shows as ⛔ for the rest of the bot's run (pickers start on another key); a successful
upload with it clears that. Crops are kept in `assets/Photocards` only once they're approved.

The crop is the same every time: it trims the card edge, then takes a 4:5 box, centred across and
starting near the top. Look at the preview before you upload, especially for low necklines, bare
shoulders, watermarks or cartoon characters (those get cards rejected), and use `shift:` or a
tighter photo. Uploads go 3 at a time with a pause between, named "K-POPPED card art" (never
numbers). Several rejections close together can earn the account a warning, so slow down if
that happens.

## From Pinterest

```
/pinterest group:NMIXX album:Fe3O4: BREAK member:Haewon       one member
/pinterest group:NMIXX album:Fe3O4: BREAK member:Haewon, Lily  several
/pinterest group:NMIXX album:Fe3O4: BREAK                      everyone in the album with no art yet
```
Each member gets a Pinterest search ("NMIXX Haewon Fe3O4: BREAK photocard"), and the **picker page
opens in your browser** (http://127.0.0.1:8787, on this PC only; the link is in Discord too). It
shows every member's pins at once, best matches first (pins naming the member and the album, then
the member, then the rest; filter to those at the top):

- Each member has a tab and her cards to fill: a group member's **Low rarities** (Standard to Store
  Benefit), **Lucky Draw–Polaroid** and **One of One**, only the ones she's missing (all three if
  she has them all, to replace them); a soloist's versions. After a rejection, just the rejected cards.
- **Click a card, then a pin.** The next empty card is picked for you; click a picked pin again to
  take it off. ⤢ on a pin looks closer (← → for the next, 1–3 to use it). The size slider and
  **Whole image** change the grid.
- The searches run one member at a time in the background; tabs fill in as they come.
  **Search** on a member tries other words (her Korean name, the album's other title).
- **Send to Discord** sends everything picked to one preview in Discord, the same as `/cards`:
  check the crops and swaps, then **Upload** once for all. Picks are kept if you refresh the page.

- `member` left out on a new album searches the group's lineup from its newest album (the
  Songs files keep members per album). If the lineup changed, list them in `member`.
- `search:` replaces "<album> photocard" (a Korean name, the album's other title); the group and
  member are always searched.
- `shift:8` moves every crop; `shift:Haewon 8, Lily -5` moves some. `year:` is for a new album.

It runs [gallery-dl](https://github.com/mikf/gallery-dl) (in requirements.txt) and reads only the
pins' details until you keep one. Pinterest shows far more to a signed-in search: export your
cookies while signed in (a "cookies.txt" browser extension) to `tools/cardbot/pinterest_cookies.txt`
(git-ignored; it signs in as you, so never share it). Searches go one at a time; lots of them close
together can get the cookies flagged.

Pinterest pins are mostly re-uploads of official photocards, so the same moderation advice
applies, and they're the labels' art: check before you upload.

## Set up (once)

1. **Python 3.10+** from python.org (tick "Add to PATH"). Then in this folder:
   ```
   py -m pip install -r requirements.txt
   ```
2. **Discord bot**: discord.com/developers/applications → New Application → **Bot**:
   - Reset Token → copy it into `.env` as `DISCORD_TOKEN`
   - OAuth2 → URL Generator → scopes `bot` **and** `applications.commands`; permissions:
     Send Messages, Attach Files, Read Message History → open the URL and add it to your server
     (if it's already in the server without `applications.commands`, open the new URL again)
3. **Roblox API key**, signed in as the **alt**: create.roblox.com → Open Cloud → API Keys →
   Create: Assets API with **Read** and **Write**, and the group 430052409 under its access.
   Copy it into `.env` as `ROBLOX_API_KEY` (more accounts: `ROBLOX_API_KEY_2` …).
4. `copy .env.example .env`, then fill in the token, the key, your Discord user id
   (`ALLOWED_USERS`) and your server id (`GUILD_ID`, so the commands appear straight away).

## Run it

```
py tools\cardbot\bot.py
```
Leave the window open while you use it (Ctrl+C stops it). Run only one copy at a time: two
copies with the same token keep knocking each other off ("session has been invalidated"). Keep Studio open with Rojo connected
if you want the art in Studio straight away; otherwise it's in the files and syncs next time.

Check a group/album without Discord:
```
py tools\cardbot\cards.py "TREASURE" "REBOOT" Haruto Jihoon
```

Renaming an album or a member isn't done here: those need `AlbumConstants.RENAMED_ALBUMS` so
saved cards move with them.

## Cover art

```
/packart group:TWS photo:…                         the group's art: pack sleeve + binder header
/packart group:BTS album:Love Yourself photo:…     that album's own cover (its binder page)
```
The photo is cropped to a centred square (the top of a tall photo) and saved in
`assets/Photocards/Groups/<Group>/Art/Group.jpg` or `assets/Photocards/<Group>/<Album>/Cover.jpg`.
An album without a cover shows the group's art.

### Album art from Spotify / iTunes / Deezer

`/cards` looks up the album's cover when it has none (a new album always). The cover shows in
the preview with where it came from, and uploads with the cards. **Upload without art** leaves it
out if it's the wrong one.

```
/checkalbumart                                   every album in the game with no cover
/checkalbumart group:TWS                         just one group
/checkalbumart skip:Palette, DRIP                leave out covers it got wrong
```
It looks each album up (Spotify first if there's a key in `.env`, then iTunes, then Deezer),
posts the covers it found and the ones it didn't, then uploads on **Upload**, 3 at a time.
The artist has to match the group and the title has to match the album, so game eras like
Christmas '26 are left out. Add store names that differ from the group's in
`cards.ARTIST_ALIASES` (`"TXT": ["TOMORROW X TOGETHER"]`).

Check one without Discord: `py tools\cardbot\cards.py --art "TWS" "Sparkling Blue"`
(saves `cover_check.jpg`).
