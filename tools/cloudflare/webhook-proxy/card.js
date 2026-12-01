// K-POPPED! pull card, drawn as HTML for Satori (Cloudflare Worker: /render/...).
// A still copy of the in-game rarity looks (Modules/UI/CardDecor, canvas board "38 · Card
// types v2"), at 2× the canvas's 150×216 card. Satori draws flexbox + gradients + shadows,
// so the moving pieces (sweeps, spinning rims, dust) become still ones.
//
// cardHtml({ rarity, member, person?, artist, photo, serial?, date? }) → HTML string,
// laid out on a W × H transparent canvas.

export const W = 400;
export const H = 540;

const INK = "#1E1B2E";
const esc = (s) =>
  String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const svg = (body, size) =>
  `data:image/svg+xml;utf8,${encodeURIComponent(`<svg xmlns="http://www.w3.org/2000/svg" width="${size}" height="${size}" viewBox="0 0 100 100">${body}</svg>`)}`;

// a 4-point sparkle ✦ and a heart ♡, as pictures (the fonts don't all have them)
const sparkle = (colour, size) =>
  svg(`<path d="M50 0 C55 35 65 45 100 50 C65 55 55 65 50 100 C45 65 35 55 0 50 C35 45 45 35 50 0Z" fill="${colour}"/>`, size);
const heart = (fill, stroke, size) =>
  svg(`<path d="M50 88 C20 66 6 50 6 32 C6 18 17 8 30 8 C39 8 46 13 50 20 C54 13 61 8 70 8 C83 8 94 18 94 32 C94 50 80 66 50 88Z" fill="${fill}" stroke="${stroke}" stroke-width="9"/>`, size);

const img = (src, w, h, style = "") => `<img src="${src}" width="${w}" height="${h}" style="${style}" />`;

// the photo, filling its window
const photoImg = (photo, w, h) =>
  `<img src="${esc(photo)}" width="${w}" height="${h}" style="width:${w}px;height:${h}px;object-fit:cover" />`;

// a gold tag chip (LUCKY DRAW, serials)
const goldChip = (text, size, extra = "") =>
  `<div style="display:flex;padding:2px 10px;border:3px solid ${INK};border-radius:10px;background:linear-gradient(135deg,#F6D77E,#C9952B);font-family:'Dela Gothic One';font-size:${size}px;color:${INK};${extra}">${esc(text)}</div>`;

// the usual print: frame, photo window, foot with the name + group
function print({ frame, photo, member, artist, photoBorder = INK, nameColour = INK, groupColour = "#5C566B", overlays = "", outside = "", front = "", shadow = true }) {
  return `
<div style="display:flex;position:absolute;left:50px;top:60px;width:300px;height:432px">
  ${outside}
  <div style="display:flex;flex-direction:column;position:absolute;left:0;top:0;width:300px;height:432px;box-sizing:border-box;border:6px solid ${INK};border-radius:24px;padding:16px 16px 0 16px;${frame};${shadow ? `box-shadow:10px 10px 0 ${INK}` : ""}">
    <div style="display:flex;position:relative;width:256px;height:332px;border:4px solid ${photoBorder};border-radius:16px;overflow:hidden;background:#FFD2E5">
      ${photoImg(photo, 248, 324)}
      ${overlays}
    </div>
    <div style="display:flex;justify-content:space-between;align-items:center;height:72px;padding:0 4px">
      <div style="display:flex;font-family:'Dela Gothic One';font-size:24px;color:${nameColour}">${esc(member)}</div>
      <div style="display:flex;font-family:'Bricolage Grotesque';font-weight:800;font-size:18px;color:${groupColour}">${esc(artist)}</div>
    </div>
  </div>
  ${front}
</div>`;
}

function luckyDraw(c) {
  return print({
    ...c,
    frame:
      "background-color:#E8C15A;background-image:radial-gradient(circle,#FFFFFF 2px,transparent 3px),radial-gradient(circle,#FFF1B8 2px,transparent 3px),linear-gradient(135deg,#FFF1B8 0%,#F6D77E 30%,#E8C15A 55%,#C9952B 80%,#F6D77E 100%);background-size:18px 18px,26px 26px,100% 100%;background-position:0 0,8px 12px,0 0",
    overlays: `
      <div style="display:flex;position:absolute;left:0;top:0;width:248px;height:324px;background-image:linear-gradient(115deg,rgba(255,255,255,0) 30%,rgba(255,241,184,.55) 45%,rgba(255,255,255,0) 60%)"></div>
      <div style="display:flex;position:absolute;left:10px;top:10px">${goldChip("LUCKY DRAW", 16)}</div>`,
  });
}

function fansign(c) {
  const who = (c.person || c.member || "").toLowerCase();
  return print({
    ...c,
    frame: "background-image:linear-gradient(135deg,#FFD2E5 0%,#F6F8FC 25%,#BFD7F2 50%,#E9E1FB 75%,#FFB8DA 100%)",
    overlays: `
      <div style="display:flex;position:absolute;left:0;top:0;width:248px;height:324px;background-image:linear-gradient(115deg,rgba(255,158,196,0) 20%,rgba(255,158,196,.28) 32%,rgba(158,216,245,.3) 42%,rgba(167,233,184,.26) 52%,rgba(255,224,122,.22) 60%,rgba(185,166,255,0) 72%)"></div>
      ${c.serial ? `<div style="display:flex;position:absolute;right:10px;top:10px">${goldChip(`#${c.serial}`, 16)}</div>` : ""}
      <div style="display:flex;flex-direction:column;position:absolute;left:14px;bottom:16px;padding:8px 12px;border-radius:12px;background:rgba(255,255,255,.88);transform:rotate(-4deg);font-family:'Caveat';font-weight:700;font-size:24px;line-height:1;color:${INK}">
        <div style="display:flex;align-items:center">to. you ${img(heart("#FF5A9E", "#FF5A9E", 18), 18, 18, "margin-left:4px")}</div>
        <div style="display:flex">thank u for</div>
        <div style="display:flex">coming!! - ${esc(who)}</div>
      </div>`,
    front: `
      <div style="display:flex;align-items:center;position:absolute;left:-14px;top:30px;padding:2px 14px;border:4px solid ${INK};border-radius:8px;background-image:linear-gradient(90deg,#C9D3E3,#FFFFFF,#FF9EC4,#FFFFFF,#C9D3E3);box-shadow:4px 4px 0 ${INK};transform:rotate(-8deg);font-family:'Dela Gothic One';font-size:18px;color:${INK}">
        ${img(heart("#FF5A9E", INK, 18), 18, 18, "margin-right:6px")}FANSIGN
      </div>`,
  });
}

function polaroid(c) {
  const who = c.person || c.member || "";
  const caption = `${who.toLowerCase()} `;
  const date = c.date ? new Date(c.date * 1000) : new Date();
  const stamp = `'${String(date.getUTCFullYear()).slice(2)} ${String(date.getUTCMonth() + 1).padStart(2, "0")} ${String(date.getUTCDate()).padStart(2, "0")}`;
  return `
<div style="display:flex;position:absolute;left:50px;top:60px;width:300px;height:432px">
  <div style="display:flex;flex-direction:column;position:absolute;left:0;top:0;width:300px;height:432px;box-sizing:border-box;background:#FBFAF6;border:6px solid ${INK};border-radius:8px;padding:18px 18px 0 18px;box-shadow:10px 10px 0 ${INK}">
    <div style="display:flex;position:relative;width:252px;height:300px;border:3px solid #3A3550;overflow:hidden;background:#D9C7B8">
      ${photoImg(c.photo, 246, 294)}
      ${img(sparkle("#FFFFFF", 26), 26, 26, "position:absolute;left:18px;top:22px")}
      ${img(sparkle("#FFFFFF", 18), 18, 18, "position:absolute;right:26px;top:58px")}
      ${img(sparkle("#FFFFFF", 22), 22, 22, "position:absolute;right:70px;bottom:52px")}
      <div style="display:flex;position:absolute;left:16px;top:104px;transform:rotate(-14deg);font-family:'Permanent Marker';font-size:44px;white-space:nowrap;color:#F4F4F8;text-shadow:2px 2px 0 rgba(30,27,46,.6)">${esc(who)}</div>
      <div style="display:flex;position:absolute;right:10px;bottom:6px;font-family:'Space Mono';font-weight:700;font-size:20px;color:#FF8A3D;text-shadow:0 0 6px rgba(255,138,61,.7)">${esc(stamp)}</div>
    </div>
    <div style="display:flex;justify-content:space-between;align-items:center;height:96px">
      <div style="display:flex;align-items:center;font-family:'Caveat';font-weight:700;font-size:24px;color:#2C3FA8;white-space:nowrap;max-width:200px;overflow:hidden">${esc(caption)}${img(heart("none", "#2C3FA8", 26), 26, 26, "margin:0 8px")}${esc((c.artist || "").toLowerCase())}</div>
      ${c.serial ? goldChip(`#${c.serial}`, 18) : ""}
    </div>
  </div>
  <div style="display:flex;position:absolute;left:120px;top:-20px;width:116px;height:40px;transform:rotate(-4deg);background-image:repeating-linear-gradient(45deg,rgba(255,158,196,.9) 0px,rgba(255,158,196,.9) 12px,rgba(255,224,122,.9) 12px,rgba(255,224,122,.9) 24px);border:2px solid rgba(30,27,46,.25)"></div>
</div>`;
}

function oneOfOne(c) {
  return print({
    ...c,
    shadow: false,
    front: `      <div style="display:flex;align-items:center;justify-content:center;position:absolute;right:-30px;top:-32px;width:96px;height:96px;border-radius:48px;border:5px solid ${INK};background-image:radial-gradient(circle at 35% 30%,#FFF1B8,#E8C15A 45%,#A87A1E);box-shadow:6px 6px 0 ${INK};font-family:'Dela Gothic One';font-size:26px;color:${INK}">1/1</div>`,
    photoBorder: "#E8C15A",
    nameColour: "#F6D77E",
    groupColour: "#F6D77E",
    artist: "ONLY ONE",
    frame:
      "border-color:#1E1B2E;background-color:#14111F;background-image:radial-gradient(circle,#FFE7A0 1.6px,transparent 2.4px),radial-gradient(circle,#FFFFFF 1.2px,transparent 2px),radial-gradient(ellipse at 30% 20%,#3B2F66,#14111F 70%);background-size:46px 46px,34px 34px,100% 100%;background-position:6px 10px,22px 4px,0 0",
    overlays: `
      <div style="display:flex;position:absolute;left:0;top:0;width:248px;height:324px;background-image:linear-gradient(125deg,rgba(255,90,78,.18),rgba(255,224,122,.18),rgba(167,233,184,.18),rgba(158,216,245,.18),rgba(185,166,255,.18),rgba(255,158,196,.18))"></div>
      <div style="display:flex;position:absolute;left:0;top:0;width:248px;height:324px;background-image:linear-gradient(110deg,rgba(255,255,255,0) 35%,rgba(255,255,255,.45) 48%,rgba(255,255,255,0) 60%)"></div>
      ${img(sparkle("#FFE7A0", 26), 26, 26, "position:absolute;left:18px;top:22px")}
      ${img(sparkle("#FFE7A0", 18), 18, 18, "position:absolute;right:22px;top:78px")}
      ${img(sparkle("#FFE7A0", 22), 22, 22, "position:absolute;left:46px;bottom:34px")}`,
    outside: `
      <div style="display:flex;position:absolute;left:-10px;top:-10px;width:320px;height:452px;border:4px solid ${INK};border-radius:32px;background-image:linear-gradient(135deg,#FF5A4E,#FFE07A 20%,#A7E9B8 40%,#9ED8F5 60%,#B9A6FF 80%,#FF9EC4);box-shadow:0 0 26px rgba(255,211,107,.75)"></div>`,
  });
}

const DRAW = { luckydraw: luckyDraw, fansign, polaroid, oneofone: oneOfOne };

export function cardHtml(c) {
  const draw = DRAW[c.rarity] || luckyDraw;
  return `<div style="display:flex;position:relative;width:${W}px;height:${H}px">${draw(c)}</div>`;
}
