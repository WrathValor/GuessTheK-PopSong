// K-POPPED! webhook proxy (Cloudflare Worker "pullswebhook")
// Discord turns away webhook calls that come straight from live Roblox servers, so the game
// posts here instead and this Worker passes the call on to Discord unchanged.
// Only our own webhook is let through (ALLOWED_WEBHOOK_ID), so nobody else can use it.
//
// It also makes the pictures for the #rare-pulls embeds (Engine/PullFeed), since Discord needs a
// normal web address for an image and Roblox pictures only have asset ids:
//   GET /render/<rarity>.png?i=<photoAssetId>&m=<member>&a=<artist>&p=<person>&s=<serial>&d=<unix>
//                              the whole card drawn like in game (card.js, Satori), 400×540
//   GET /card/<assetId>.png    the card's photo alone (a Roblox image asset), 420×420
//   GET /avatar/<userId>.png   the player's avatar headshot, 150×150
// Photos are looked up with Roblox's public thumbnails API. Everything is cached for a day.
//
// Deploy from this folder (it needs packages now, so pasting into the dashboard won't work):
//   npm install
//   npx wrangler login      (once: opens your browser)
//   npx wrangler deploy
// Secrets in Creator Hub › your game › Secrets: PullsWebhook = the Discord webhook URL with
// "https://discord.com" swapped for the Worker's address. AlbumConstants.PULL_FEED.ImageHost =
// the Worker's address.

import { ImageResponse } from "workers-og";
import { cardHtml, W, H } from "./card.js";

const ALLOWED_WEBHOOK_ID = "1577358967343161569";
const DAY = 86400;
const RARITIES = new Set(["luckydraw", "fansign", "polaroid", "oneofone"]);

// the card fonts (Fontsource's files on jsDelivr), fetched once per Worker instance
const FONT_FILES = [
  ["Dela Gothic One", 400, "dela-gothic-one@5/files/dela-gothic-one-latin-400-normal.woff"],
  ["Bricolage Grotesque", 800, "bricolage-grotesque@5/files/bricolage-grotesque-latin-800-normal.woff"],
  ["Caveat", 700, "caveat@5/files/caveat-latin-700-normal.woff"],
  ["Permanent Marker", 400, "permanent-marker@5/files/permanent-marker-latin-400-normal.woff"],
  ["Space Mono", 700, "space-mono@5/files/space-mono-latin-700-normal.woff"],
];
let fontsPromise = null;
function fonts() {
  fontsPromise ??= Promise.all(
    FONT_FILES.map(async ([name, weight, path]) => {
      const res = await fetch(`https://cdn.jsdelivr.net/npm/@fontsource/${path}`);
      if (!res.ok) throw new Error(`font ${name}: ${res.status}`);
      return { name, weight, style: "normal", data: await res.arrayBuffer() };
    }),
  ).catch((e) => {
    fontsPromise = null; // (try again next time)
    throw e;
  });
  return fontsPromise;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Roblox's thumbnails API answer → the picture's response, or null. A picture Roblox hasn't made
// at this size yet answers "Pending" at first, so it asks again a few times (Discord only
// fetches once).
async function thumbnail(apiUrl) {
  for (let attempt = 0; attempt < 5; attempt++) {
    const res = await fetch(apiUrl, { headers: { Accept: "application/json" } });
    if (res.ok) {
      const json = await res.json();
      const first = json && json.data && json.data[0];
      if (first && first.state === "Completed" && first.imageUrl) {
        const img = await fetch(first.imageUrl);
        return img.ok ? img : null;
      }
      if (first && first.state !== "Pending") return null; // (Blocked, Error…: it won't come)
    }
    await sleep(800);
  }
  return null;
}

const assetApi = (id) =>
  `https://thumbnails.roblox.com/v1/assets?assetIds=${id}&returnPolicy=PlaceHolder&size=420x420&format=Png&isCircular=false`;

// a picture's bytes → a data: URL for Satori
function dataUrl(bytes, type) {
  let bin = "";
  const view = new Uint8Array(bytes);
  for (let i = 0; i < view.length; i += 0x8000) {
    bin += String.fromCharCode.apply(null, view.subarray(i, i + 0x8000));
  }
  return `data:${type};base64,${btoa(bin)}`;
}

// answers from the cache, or makes it (make → Response) and keeps it for a day
async function cached(request, ctx, make) {
  const cache = caches.default;
  const hit = await cache.match(request);
  if (hit) return hit;
  const made = await make();
  if (!made || !made.ok) return made || new Response("Not found", { status: 404 });
  const res = new Response(made.body, {
    headers: { "Content-Type": "image/png", "Cache-Control": `public, max-age=${DAY}` },
  });
  ctx.waitUntil(cache.put(request, res.clone()));
  return res;
}

const text = (v, max) => String(v ?? "").slice(0, max);

async function renderCard(url) {
  const rarity = url.pathname.match(/^\/render\/(\w+)\.png$/)[1];
  const q = url.searchParams;
  const photoId = q.get("i");
  if (!RARITIES.has(rarity) || !/^\d{1,20}$/.test(photoId || "")) return null;
  const photo = await thumbnail(assetApi(photoId));
  if (!photo) return null;
  const serial = q.get("s");
  const html = cardHtml({
    rarity,
    member: text(q.get("m"), 24),
    artist: text(q.get("a"), 24),
    person: text(q.get("p"), 24) || undefined,
    serial: /^\d{1,7}$/.test(serial || "") ? Number(serial) : undefined,
    date: /^\d{1,12}$/.test(q.get("d") || "") ? Number(q.get("d")) : undefined,
    photo: dataUrl(await photo.arrayBuffer(), "image/png"),
  });
  return new ImageResponse(html, { width: W, height: H, fonts: await fonts() });
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);

    if (request.method === "GET") {
      if (/^\/render\/\w+\.png$/.test(url.pathname)) {
        return cached(request, ctx, () => renderCard(url));
      }
      const card = url.pathname.match(/^\/card\/(\d{1,20})\.png$/);
      if (card) {
        return cached(request, ctx, () => thumbnail(assetApi(card[1])));
      }
      const avatar = url.pathname.match(/^\/avatar\/(\d{1,20})\.png$/);
      if (avatar) {
        return cached(request, ctx, () =>
          thumbnail(`https://thumbnails.roblox.com/v1/users/avatar-headshot?userIds=${avatar[1]}&size=150x150&format=Png&isCircular=false`),
        );
      }
      return new Response("Not found", { status: 404 });
    }

    const match = url.pathname.match(/^\/api\/webhooks\/(\d+)\/[\w-]+$/);
    if (request.method !== "POST" || !match || match[1] !== ALLOWED_WEBHOOK_ID) {
      return new Response("Not found", { status: 404 });
    }
    const target = `https://discord.com${url.pathname}${url.search}`;
    const response = await fetch(target, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: await request.text(),
    });
    // pass Discord's answer straight back (Roblox only sees the status and body)
    return new Response(await response.text(), { status: response.status });
  },
};
