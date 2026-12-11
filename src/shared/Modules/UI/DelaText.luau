--| DelaText
-- Dela Gothic One, the boards' heading font, for labels. Roblox has no such font and can't take font
-- files, so the letters come from one image (ATLAS, drawn from the Google Fonts release, SIL OFL)
-- and each label gets a child Frame "Dela" of ImageLabel letters (G1, G2, …) laid out from GLYPHS.
-- The label keeps its Text (code still sets .Text as usual) but draws it invisibly.
--   label:SetAttribute("Dela", true)    in a Build module: marks a heading label
--   DelaText.Render(label)              lays its letters out now (Build calls it in Studio, so
--                                       the letters are saved as instances)
--   DelaText.RenderAll(root)            Render for every marked label under root
--   DelaText.Clear(label)               back to the label's own text (Modules/UI/TitleChip's S1 titles)
--   DelaText.Bind(root)                 at runtime: re-lays every marked label under root (and ones
--                                       added later, such as cloned rows) when its Text, TextColor3,
--                                       TextTransparency or TextSize change
-- Follows the label's TextSize, TextColor3, TextTransparency, X/Y alignment, TextWrapped,
-- TextTruncate, TextScaled (+ UITextSizeConstraint) and AutomaticSize (the label is sized to the
-- letters). A "Tracking" attribute (in ems) adds letter spacing. RichText: <font transparency="x"> spans only (other tags are dropped). A character the
-- image lacks shows the label's own text (Gotham) instead.

local ATLAS = "rbxassetid://131172155789709"
local EM = 48 -- the image's font size
local PAD = 5 -- room around each letter in the image
local ASC, DESC = 56, 14 -- the font's ascent and descent at EM
local CELL = 80 -- a letter's cell height in the image

-- character = { x, y, w, advance, colour emoji? }
local GLYPHS: { [string]: { any } } = {
	["0"] = { 557, 0, 55, 44.02 },
	["1"] = { 612, 0, 39, 28.22 },
	["2"] = { 651, 0, 51, 40.08 },
	["3"] = { 702, 0, 53, 42.29 },
	["4"] = { 755, 0, 55, 44.35 },
	["5"] = { 810, 0, 53, 42.43 },
	["6"] = { 863, 0, 52, 41.09 },
	["7"] = { 915, 0, 48, 37.3 },
	["8"] = { 963, 0, 53, 42.05 },
	["9"] = { 0, 80, 52, 41.09 },
	[" "] = { 0, 0, 20, 9.6 },
	["!"] = { 20, 0, 25, 14.83 },
	["\""] = { 45, 0, 35, 24.05 },
	["#"] = { 80, 0, 55, 44.35 },
	["$"] = { 135, 0, 53, 42.58 },
	["%"] = { 188, 0, 53, 42.67 },
	["&"] = { 241, 0, 48, 37.01 },
	["'"] = { 289, 0, 25, 14.11 },
	["("] = { 314, 0, 28, 17.18 },
	[")"] = { 342, 0, 28, 17.18 },
	["*"] = { 370, 0, 33, 22.99 },
	["+"] = { 403, 0, 38, 27.46 },
	[","] = { 441, 0, 24, 13.06 },
	["-"] = { 465, 0, 34, 23.52 },
	["."] = { 499, 0, 24, 13.06 },
	["/"] = { 523, 0, 34, 23.95 },
	[":"] = { 52, 80, 24, 13.06 },
	[";"] = { 76, 80, 24, 13.06 },
	["<"] = { 100, 80, 37, 26.26 },
	["="] = { 137, 80, 40, 29.62 },
	[">"] = { 177, 80, 37, 26.26 },
	["?"] = { 214, 80, 47, 36.67 },
	["@"] = { 261, 80, 52, 41.38 },
	["A"] = { 313, 80, 56, 45.26 },
	["B"] = { 369, 80, 53, 42.91 },
	["C"] = { 422, 80, 56, 45.26 },
	["D"] = { 478, 80, 53, 42.86 },
	["E"] = { 531, 80, 52, 41.62 },
	["F"] = { 583, 80, 52, 41.28 },
	["G"] = { 635, 80, 55, 44.11 },
	["H"] = { 690, 80, 55, 44.06 },
	["I"] = { 745, 80, 42, 31.73 },
	["J"] = { 787, 80, 53, 42.43 },
	["K"] = { 840, 80, 54, 43.97 },
	["L"] = { 894, 80, 49, 38.59 },
	["M"] = { 943, 80, 63, 52.46 },
	["N"] = { 0, 160, 55, 44.11 },
	["O"] = { 55, 160, 57, 46.61 },
	["P"] = { 112, 160, 53, 42.67 },
	["Q"] = { 165, 160, 57, 46.61 },
	["R"] = { 222, 160, 53, 42.38 },
	["S"] = { 275, 160, 55, 44.35 },
	["T"] = { 330, 160, 56, 45.07 },
	["U"] = { 386, 160, 55, 44.16 },
	["V"] = { 441, 160, 54, 43.34 },
	["W"] = { 495, 160, 63, 52.61 },
	["X"] = { 558, 160, 53, 42.24 },
	["Y"] = { 611, 160, 56, 45.26 },
	["Z"] = { 667, 160, 52, 41.52 },
	["["] = { 719, 160, 28, 17.28 },
	["\\"] = { 747, 160, 34, 23.95 },
	["]"] = { 781, 160, 28, 17.28 },
	["^"] = { 809, 160, 40, 29.52 },
	["_"] = { 849, 160, 36, 25.44 },
	["`"] = { 885, 160, 39, 28.8 },
	["a"] = { 924, 160, 46, 35.57 },
	["b"] = { 970, 160, 46, 35.71 },
	["c"] = { 0, 240, 44, 33.94 },
	["d"] = { 44, 240, 46, 35.23 },
	["e"] = { 90, 240, 45, 34.8 },
	["f"] = { 135, 240, 33, 22.56 },
	["g"] = { 168, 240, 46, 35.71 },
	["h"] = { 214, 240, 44, 33.36 },
	["i"] = { 258, 240, 27, 16.7 },
	["j"] = { 285, 240, 26, 15.5 },
	["k"] = { 311, 240, 46, 35.81 },
	["l"] = { 357, 240, 26, 15.17 },
	["m"] = { 383, 240, 63, 52.7 },
	["n"] = { 446, 240, 44, 33.36 },
	["o"] = { 490, 240, 46, 35.33 },
	["p"] = { 536, 240, 46, 35.23 },
	["q"] = { 582, 240, 46, 35.23 },
	["r"] = { 628, 240, 38, 27.7 },
	["s"] = { 666, 240, 45, 34.03 },
	["t"] = { 711, 240, 35, 24.62 },
	["u"] = { 746, 240, 44, 33.36 },
	["v"] = { 790, 240, 44, 33.5 },
	["w"] = { 834, 240, 53, 42.24 },
	["x"] = { 887, 240, 43, 32.78 },
	["y"] = { 930, 240, 44, 33.5 },
	["z"] = { 974, 240, 43, 32.21 },
	["{"] = { 0, 320, 27, 16.9 },
	["|"] = { 27, 320, 22, 12 },
	["}"] = { 49, 320, 27, 16.9 },
	["~"] = { 76, 320, 49, 38.4 },
	["·"] = { 125, 320, 24, 13.92 },
	["–"] = { 149, 320, 38, 27.6 },
	["—"] = { 187, 320, 45, 34.13 },
	["…"] = { 232, 320, 50, 39.26 },
	["★"] = { 282, 320, 50, 39.98 },
	["☆"] = { 332, 320, 50, 39.98 },
	["▶"] = { 382, 320, 52, 41.34 },
	["▲"] = { 434, 320, 58, 47.51 },
	["▼"] = { 492, 320, 58, 47.51 },
	["✓"] = { 550, 320, 46, 35.95 },
	["✔"] = { 596, 320, 49, 38.44 },
	["✕"] = { 645, 320, 50, 39.21 },
	["✚"] = { 695, 320, 52, 41.53 },
	["☹"] = { 747, 320, 58, 48 },
	["⚠"] = { 805, 320, 52, 41.34 },
	["♥"] = { 857, 320, 39, 28.5 },
	["→"] = { 896, 320, 58, 48 },
	["←"] = { 954, 320, 58, 48 },
	["↻"] = { 0, 400, 48, 37.52 },
	["●"] = { 48, 400, 39, 28.99 },
	["○"] = { 87, 400, 39, 28.99 },
	["×"] = { 126, 400, 38, 27.12 },
	["’"] = { 164, 400, 25, 14.11 },
	["‘"] = { 189, 400, 25, 14.59 },
	["“"] = { 214, 400, 34, 23.52 },
	["”"] = { 248, 400, 34, 23.47 },
	["−"] = { 282, 400, 38, 27.46 },
	["≥"] = { 320, 400, 37, 26.34 },
	["≤"] = { 357, 400, 37, 26.34 },
	["÷"] = { 394, 400, 36, 25.01 },
	["₩"] = { 430, 400, 56, 45.3 },
	["🔒"] = { 486, 400, 76, 65.91, true },
	["👑"] = { 562, 400, 76, 65.91, true },
}

-- pair = kerning at EM (added to the first letter's advance)
local KERN: { [string]: number } = {
	["//"]=-3.84, ["/0"]=-2.88, ["/2"]=-3.84, ["/3"]=-2.88, ["/5"]=-1.44, ["/6"]=-2.88, ["/A"]=-3.84, ["/C"]=-2.88,
	["/G"]=-2.88, ["/J"]=-3.84, ["/O"]=-2.88, ["/Q"]=-2.88, ["/a"]=-5.76, ["/c"]=-5.76, ["/d"]=-5.76, ["/e"]=-5.76,
	["/j"]=-3.36, ["/o"]=-5.76, ["/q"]=-5.76, ["/s"]=-5.76, ["/t"]=-1.92, ["/y"]=-5.76, ["0/"]=-2.88, ["07"]=-2.4,
	["0A"]=-2.88, ["0J"]=-2.88, ["0M"]=-0.96, ["0T"]=-2.4, ["0V"]=-2.4, ["0W"]=-2.4, ["0X"]=-2.88, ["0Y"]=-2.4,
	["0g"]=-0.96, ["0j"]=-1.92, ["10"]=-2.4, ["12"]=-2.4, ["13"]=-1.92, ["14"]=-2.88, ["16"]=-2.4, ["17"]=-2.88,
	["1B"]=-0.96, ["1C"]=-2.4, ["1D"]=-0.96, ["1G"]=-2.4, ["1J"]=-4.32, ["1K"]=-0.96, ["1L"]=-0.96, ["1N"]=-0.96,
	["1O"]=-2.4, ["1Q"]=-2.4, ["1S"]=-1.92, ["1T"]=-2.88, ["1U"]=-2.4, ["1V"]=-2.88, ["1W"]=-3.84, ["1Y"]=-2.88,
	["1Z"]=-1.44, ["1b"]=-0.96, ["1c"]=-0.96, ["1d"]=-0.96, ["1e"]=-0.96, ["1k"]=-0.96, ["1l"]=-0.96, ["1o"]=-0.96,
	["1q"]=-0.96, ["1t"]=-2.88, ["1v"]=-3.84, ["1w"]=-3.84, ["1y"]=-3.36, ["27"]=-1.92, ["2T"]=-1.92, ["2V"]=-1.92,
	["2W"]=-1.92, ["2Y"]=-1.92, ["47"]=-3.36, ["4T"]=-3.36, ["4V"]=-3.36, ["4W"]=-3.36, ["4Y"]=-3.36, ["64"]=-1.44,
	["67"]=-0.96, ["6T"]=-0.96, ["6V"]=-0.96, ["6W"]=-0.96, ["6Y"]=-0.96, ["7/"]=-3.84, ["70"]=-2.88, ["72"]=-3.84,
	["73"]=-2.88, ["75"]=-1.44, ["76"]=-2.88, ["7A"]=-3.84, ["7C"]=-2.88, ["7G"]=-2.88, ["7J"]=-3.84, ["7O"]=-2.88,
	["7Q"]=-2.88, ["7a"]=-5.76, ["7c"]=-5.76, ["7d"]=-5.76, ["7e"]=-5.76, ["7j"]=-3.36, ["7o"]=-5.76, ["7q"]=-5.76,
	["7s"]=-5.76, ["7t"]=-1.92, ["7y"]=-5.76, ["9/"]=-2.88, ["97"]=-2.4, ["9A"]=-2.88, ["9J"]=-2.88, ["9M"]=-0.96,
	["9T"]=-2.4, ["9V"]=-2.4, ["9W"]=-2.4, ["9X"]=-2.88, ["9Y"]=-2.4, ["9g"]=-0.96, ["9j"]=-1.92, ["A0"]=-2.4,
	["A2"]=-2.4, ["A3"]=-1.92, ["A4"]=-2.88, ["A6"]=-2.4, ["A7"]=-2.88, ["AB"]=-0.96, ["AC"]=-2.4, ["AD"]=-0.96,
	["AG"]=-2.4, ["AJ"]=-4.32, ["AK"]=-0.96, ["AL"]=-0.96, ["AN"]=-0.96, ["AO"]=-2.4, ["AQ"]=-2.4, ["AS"]=-1.92,
	["AT"]=-2.88, ["AU"]=-2.4, ["AV"]=-2.88, ["AW"]=-3.84, ["AY"]=-2.88, ["AZ"]=-1.44, ["Ab"]=-0.96, ["Ac"]=-0.96,
	["Ad"]=-0.96, ["Ae"]=-0.96, ["Ak"]=-0.96, ["Al"]=-0.96, ["Ao"]=-0.96, ["Aq"]=-0.96, ["At"]=-2.88, ["Av"]=-3.84,
	["Aw"]=-3.84, ["Ay"]=-3.36, ["B/"]=-2.88, ["B7"]=-0.96, ["BA"]=-2.88, ["BJ"]=-2.88, ["BM"]=-0.96, ["BT"]=-0.96,
	["BV"]=-0.96, ["BW"]=-0.96, ["BX"]=-2.88, ["BY"]=-0.96, ["Bg"]=-0.96, ["Bj"]=-1.92, ["C0"]=-1.44, ["C6"]=-1.44,
	["CC"]=-1.44, ["CG"]=-1.44, ["CO"]=-1.44, ["CQ"]=-1.44, ["D/"]=-2.88, ["D7"]=-2.4, ["DA"]=-2.88, ["DJ"]=-2.88,
	["DM"]=-0.96, ["DT"]=-2.4, ["DV"]=-2.4, ["DW"]=-2.4, ["DX"]=-2.88, ["DY"]=-2.4, ["Dg"]=-0.96, ["Dj"]=-1.92,
	["E/"]=-2.88, ["E7"]=-2.4, ["EA"]=-2.88, ["EJ"]=-2.88, ["EM"]=-0.96, ["ET"]=-2.4, ["EV"]=-2.4, ["EW"]=-2.4,
	["EX"]=-2.88, ["EY"]=-2.4, ["Eg"]=-0.96, ["Ej"]=-1.92, ["F/"]=-2.88, ["F7"]=-2.4, ["FA"]=-2.88, ["FJ"]=-2.88,
	["FM"]=-0.96, ["FT"]=-2.4, ["FV"]=-2.4, ["FW"]=-2.4, ["FX"]=-2.88, ["FY"]=-2.4, ["Fg"]=-0.96, ["Fj"]=-1.92,
	["K0"]=-4.9, ["K6"]=-4.9, ["K7"]=-0.48, ["KC"]=-4.9, ["KG"]=-4.9, ["KO"]=-4.9, ["KQ"]=-4.9, ["KT"]=-0.48,
	["KV"]=-0.48, ["KW"]=-0.48, ["KY"]=-0.48, ["Ka"]=-0.96, ["Kc"]=-4.32, ["Kd"]=-4.32, ["Ke"]=-4.32, ["Ko"]=-4.32,
	["Kq"]=-4.32, ["Kv"]=-3.84, ["Kw"]=-3.84, ["L0"]=-2.4, ["L2"]=-2.4, ["L3"]=-1.92, ["L4"]=-2.88, ["L6"]=-2.4,
	["L7"]=-6.24, ["LB"]=-0.96, ["LC"]=-2.4, ["LD"]=-0.96, ["LG"]=-2.4, ["LJ"]=-4.32, ["LK"]=-0.96, ["LL"]=-0.96,
	["LN"]=-0.96, ["LO"]=-2.4, ["LQ"]=-2.4, ["LS"]=-1.92, ["LT"]=-6.24, ["LU"]=-2.4, ["LV"]=-6.24, ["LW"]=-3.84,
	["LY"]=-6.24, ["LZ"]=-1.44, ["Lb"]=-0.96, ["Lc"]=-0.96, ["Ld"]=-0.96, ["Le"]=-0.96, ["Lk"]=-0.96, ["Ll"]=-0.96,
	["Lo"]=-0.96, ["Lq"]=-0.96, ["Lt"]=-2.88, ["Lv"]=-3.84, ["Lw"]=-3.84, ["Ly"]=-3.36, ["M0"]=-0.96, ["M6"]=-0.96,
	["MC"]=-0.96, ["MG"]=-0.96, ["MO"]=-0.96, ["MQ"]=-0.96, ["O/"]=-2.88, ["O7"]=-2.4, ["OA"]=-2.88, ["OJ"]=-2.88,
	["OM"]=-0.96, ["OT"]=-2.4, ["OV"]=-2.4, ["OW"]=-2.4, ["OX"]=-2.88, ["OY"]=-2.4, ["Og"]=-0.96, ["Oj"]=-1.92,
	["P/"]=-4.8, ["P7"]=-2.4, ["PA"]=-4.8, ["PJ"]=-4.32, ["PM"]=-0.96, ["PS"]=-0.48, ["PT"]=-2.4, ["PV"]=-2.4,
	["PW"]=-2.4, ["PX"]=-2.88, ["PY"]=-2.4, ["Pg"]=-1.44, ["Pj"]=-1.92, ["Q/"]=-2.88, ["Q7"]=-2.88, ["QA"]=-2.88,
	["QJ"]=-2.88, ["QM"]=-0.96, ["QT"]=-2.88, ["QV"]=-2.88, ["QW"]=-2.88, ["QX"]=-2.88, ["QY"]=-2.88, ["Qg"]=-0.96,
	["Qj"]=-1.92, ["Qy"]=-0.96, ["R/"]=-2.88, ["R3"]=-1.92, ["R7"]=-2.4, ["RA"]=-2.88, ["RJ"]=-2.88, ["RM"]=-0.96,
	["RT"]=-2.4, ["RV"]=-2.4, ["RW"]=-2.4, ["RX"]=-2.88, ["RY"]=-2.4, ["Rc"]=-2.4, ["Rd"]=-2.4, ["Re"]=-2.4,
	["Rg"]=-0.96, ["Rj"]=-1.92, ["Ro"]=-2.4, ["Rq"]=-2.4, ["S7"]=-1.92, ["ST"]=-1.92, ["SV"]=-1.92, ["SW"]=-1.92,
	["SY"]=-1.92, ["T/"]=-3.84, ["T0"]=-2.88, ["T2"]=-3.84, ["T3"]=-2.88, ["T5"]=-1.44, ["T6"]=-2.88, ["TA"]=-3.84,
	["TC"]=-2.88, ["TG"]=-2.88, ["TJ"]=-3.84, ["TO"]=-2.88, ["TQ"]=-2.88, ["Ta"]=-5.76, ["Tc"]=-7.2, ["Td"]=-7.2,
	["Te"]=-7.2, ["Tj"]=-3.36, ["To"]=-7.2, ["Tq"]=-7.2, ["Ts"]=-5.76, ["Tt"]=-1.92, ["Ty"]=-3.36, ["V/"]=-3.84,
	["V0"]=-2.88, ["V2"]=-3.84, ["V3"]=-2.88, ["V5"]=-1.44, ["V6"]=-2.88, ["VA"]=-3.84, ["VC"]=-2.88, ["VG"]=-2.88,
	["VJ"]=-3.84, ["VO"]=-2.88, ["VQ"]=-2.88, ["Va"]=-5.76, ["Vc"]=-5.76, ["Vd"]=-5.76, ["Ve"]=-5.76, ["Vj"]=-3.36,
	["Vo"]=-5.76, ["Vq"]=-5.76, ["Vs"]=-5.76, ["Vt"]=-1.92, ["Vy"]=-5.76, ["W/"]=-3.84, ["W0"]=-2.88, ["W2"]=-3.84,
	["W3"]=-2.88, ["W5"]=-1.44, ["W6"]=-2.88, ["WA"]=-3.84, ["WC"]=-2.88, ["WG"]=-2.88, ["WJ"]=-3.84, ["WO"]=-2.88,
	["WQ"]=-2.88, ["Wa"]=-1.44, ["Wc"]=-1.92, ["Wd"]=-1.92, ["We"]=-1.92, ["Wj"]=-3.36, ["Wo"]=-1.92, ["Wq"]=-1.92,
	["Ws"]=-5.76, ["Wt"]=-1.92, ["Wy"]=-5.76, ["X0"]=-4.9, ["X6"]=-4.9, ["X7"]=-0.48, ["XC"]=-4.9, ["XG"]=-4.9,
	["XO"]=-4.9, ["XQ"]=-4.9, ["XT"]=-0.48, ["XV"]=-0.48, ["XW"]=-0.48, ["XY"]=-0.48, ["Xa"]=-0.96, ["Xc"]=-2.88,
	["Xd"]=-2.88, ["Xe"]=-2.88, ["Xo"]=-2.88, ["Xq"]=-2.88, ["Xv"]=-3.84, ["Xw"]=-3.84, ["Y/"]=-3.84, ["Y0"]=-2.88,
	["Y2"]=-3.84, ["Y3"]=-2.88, ["Y5"]=-1.44, ["Y6"]=-2.88, ["YA"]=-3.84, ["YC"]=-2.88, ["YG"]=-2.88, ["YJ"]=-3.84,
	["YO"]=-2.88, ["YQ"]=-2.88, ["Ya"]=-5.76, ["Yc"]=-5.76, ["Yd"]=-5.76, ["Ye"]=-5.76, ["Yj"]=-3.36, ["Yo"]=-5.76,
	["Yq"]=-5.76, ["Ys"]=-5.76, ["Yt"]=-1.92, ["Yy"]=-5.76, ["Z7"]=-1.92, ["ZT"]=-1.92, ["ZV"]=-1.92, ["ZW"]=-1.92,
	["ZY"]=-1.92, ["b/"]=-3.84, ["b7"]=-5.76, ["bA"]=-3.84, ["bJ"]=-3.84, ["bT"]=-5.76, ["bV"]=-5.76, ["bW"]=-5.76,
	["bY"]=-5.76, ["bv"]=-1.92, ["bw"]=-1.92, ["bx"]=-0.96, ["by"]=-2.88, ["c/"]=-3.84, ["c7"]=-5.76, ["cA"]=-3.84,
	["cJ"]=-3.84, ["cT"]=-5.76, ["cV"]=-5.76, ["cW"]=-5.76, ["cY"]=-5.76, ["cv"]=-1.92, ["cw"]=-1.92, ["cx"]=-0.96,
	["cy"]=-2.88, ["e/"]=-3.84, ["e7"]=-5.76, ["eA"]=-3.84, ["eJ"]=-3.84, ["eT"]=-5.76, ["eV"]=-5.76, ["eW"]=-5.76,
	["eY"]=-5.76, ["ev"]=-1.92, ["ew"]=-1.92, ["ex"]=-0.96, ["ey"]=-2.88, ["fc"]=-0.96, ["fd"]=-0.96, ["fe"]=-0.96,
	["fo"]=-0.96, ["fq"]=-0.96, ["h7"]=-6.72, ["hT"]=-6.72, ["hV"]=-6.72, ["hW"]=-6.72, ["hY"]=-6.72, ["ht"]=-0.96,
	["j/"]=-1.44, ["jA"]=-1.44, ["jB"]=0.48, ["jD"]=0.48, ["jJ"]=-1.44, ["jK"]=0.48, ["jL"]=0.48, ["jN"]=0.48,
	["jX"]=-2.4, ["jb"]=0.48, ["jk"]=0.48, ["jl"]=0.48, ["k0"]=-0.96, ["k5"]=-1.92, ["k6"]=-0.96, ["k7"]=-3.36,
	["kC"]=-0.96, ["kG"]=-0.96, ["kO"]=-0.96, ["kQ"]=-0.96, ["kT"]=-3.36, ["kV"]=-3.36, ["kW"]=-3.36, ["kY"]=-3.36,
	["ka"]=-1.44, ["kc"]=-3.84, ["kd"]=-3.84, ["ke"]=-3.84, ["ko"]=-3.84, ["kq"]=-3.84, ["m7"]=-2.88, ["mT"]=-2.88,
	["mV"]=-2.88, ["mW"]=-2.88, ["mY"]=-2.88, ["o/"]=-3.84, ["o7"]=-5.76, ["oA"]=-3.84, ["oJ"]=-3.84, ["oT"]=-5.76,
	["oV"]=-5.76, ["oW"]=-5.76, ["oY"]=-5.76, ["ov"]=-1.92, ["ow"]=-1.92, ["ox"]=-0.96, ["oy"]=-2.88, ["p/"]=-3.84,
	["p7"]=-5.76, ["pA"]=-3.84, ["pJ"]=-3.84, ["pT"]=-5.76, ["pV"]=-5.76, ["pW"]=-5.76, ["pY"]=-5.76, ["pv"]=-1.92,
	["pw"]=-1.92, ["px"]=-0.96, ["py"]=-2.88, ["r/"]=-7.68, ["r0"]=-2.88, ["r2"]=-1.44, ["r3"]=-3.36, ["r5"]=-1.92,
	["r6"]=-2.88, ["r7"]=-3.84, ["r8"]=-1.92, ["rA"]=-7.68, ["rC"]=-2.88, ["rG"]=-2.88, ["rJ"]=-7.68, ["rO"]=-2.88,
	["rQ"]=-2.88, ["rT"]=-3.84, ["rV"]=-3.84, ["rW"]=-2.4, ["rX"]=-3.36, ["rY"]=-3.84, ["ra"]=-2.88, ["rc"]=-1.44,
	["rd"]=-1.44, ["re"]=-1.44, ["rg"]=-3.84, ["ro"]=-1.44, ["rq"]=-1.44, ["rs"]=-3.36, ["ru"]=-1.44, ["rv"]=-2.4,
	["rw"]=-2.4, ["ry"]=-3.94, ["s/"]=-2.88, ["s7"]=-4.8, ["sA"]=-2.88, ["sJ"]=-2.88, ["sT"]=-4.8, ["sV"]=-4.8,
	["sW"]=-4.8, ["sY"]=-4.8, ["st"]=-0.96, ["t7"]=-1.92, ["tT"]=-1.92, ["tV"]=-1.92, ["tW"]=-1.92, ["tY"]=-1.92,
	["v/"]=-2.88, ["v7"]=-1.44, ["vA"]=-2.88, ["vJ"]=-2.88, ["vS"]=-1.44, ["vT"]=-1.44, ["vV"]=-1.44, ["vW"]=-1.44,
	["vX"]=-5.28, ["vY"]=-1.44, ["vc"]=-2.4, ["vd"]=-2.4, ["ve"]=-2.4, ["vg"]=-2.4, ["vo"]=-2.4, ["vq"]=-2.4,
	["w/"]=-2.88, ["w7"]=-0.96, ["wA"]=-2.88, ["wJ"]=-2.88, ["wS"]=-1.44, ["wT"]=-0.96, ["wV"]=-0.96, ["wW"]=-0.96,
	["wX"]=-5.28, ["wY"]=-0.96, ["wc"]=-2.4, ["wd"]=-2.4, ["we"]=-2.4, ["wg"]=-2.4, ["wo"]=-2.4, ["wq"]=-2.4,
	["x0"]=-0.96, ["x5"]=-1.92, ["x6"]=-0.96, ["x7"]=-4.8, ["xC"]=-0.96, ["xG"]=-0.96, ["xO"]=-0.96, ["xQ"]=-0.96,
	["xT"]=-4.8, ["xV"]=-4.8, ["xW"]=-4.8, ["xY"]=-4.8, ["xa"]=-1.44, ["xc"]=-0.96, ["xd"]=-0.96, ["xe"]=-0.96,
	["xo"]=-0.96, ["xq"]=-0.96, ["y/"]=-2.88, ["y7"]=-1.44, ["yA"]=-2.88, ["yJ"]=-2.88, ["yS"]=-1.44, ["yT"]=-1.44,
	["yV"]=-1.44, ["yW"]=-1.44, ["yX"]=-5.28, ["yY"]=-1.44, ["yc"]=-2.4, ["yd"]=-2.4, ["ye"]=-2.4, ["yg"]=-2.4,
	["yo"]=-2.4, ["yq"]=-2.4, ["☹↻"]=3.23, ["✔↻"]=3.23, ["✕↻"]=3.23,
}

local DelaText = {}

local LINE = (ASC + DESC) / EM -- line height per point of size
local ELLIPSIS = "…"
local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }

local bound: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local busy: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
-- the TextTransparency show() last wrote: with deferred signals the change event fires after busy
-- is cleared, so the handler compares against this instead (else it stored the 1 that hides the
-- label's own text as its alpha, and the letters vanished: the agency start's step labels)
local wrote: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any

-- a GuiObject's size on one axis in design px (offsets up the tree; the screen is 1280×720)
local function content(gui: Instance?, axis: string): number
	if not gui or not gui:IsA("GuiObject") then
		return if axis == "X" then 1280 else 720
	end
	local d = if axis == "X" then (gui :: GuiObject).Size.X else (gui :: GuiObject).Size.Y
	local v = d.Offset + (if d.Scale ~= 0 then d.Scale * content(gui.Parent, axis) else 0)
	local pad = gui:FindFirstChildOfClass("UIPadding")
	if pad then
		local a, b = if axis == "X" then pad.PaddingLeft else pad.PaddingTop, if axis == "X" then pad.PaddingRight else pad.PaddingBottom
		v -= a.Offset + b.Offset + (a.Scale + b.Scale) * v
	end
	return v
end

local function box(label: GuiObject, axis: string): number
	local d = if axis == "X" then label.Size.X else label.Size.Y
	return d.Offset + d.Scale * content(label.Parent, axis)
end

-- the text as { character, transparency } pairs (RichText: <font transparency> spans only)
local function parse(text: string, rich: boolean, alpha: number): { { any } }
	local out = {}
	local stack = { alpha }
	local i = 1
	while i <= #text do
		local c = string.sub(text, i, i)
		if rich and c == "<" then
			local close = string.find(text, ">", i, true)
			if close then
				local tag = string.sub(text, i + 1, close - 1)
				local t = string.match(tag, '^font%s.-transparency%s*=%s*"([%d%.]+)"')
				if t then
					table.insert(stack, 1 - (1 - alpha) * (1 - (tonumber(t) or 0)))
				elseif string.match(tag, "^/font") and #stack > 1 then
					table.remove(stack)
				elseif string.match(tag, "^font") then
					table.insert(stack, stack[#stack])
				end
				i = close + 1
				continue
			end
		elseif rich and c == "&" then
			local semi = string.find(text, ";", i, true)
			local name = semi and string.sub(text, i + 1, semi - 1)
			if name and ENTITIES[name] then
				table.insert(out, { ENTITIES[name], stack[#stack] })
				i = (semi :: number) + 1
				continue
			end
		end
		-- one UTF-8 character
		local n = if string.byte(c) >= 240 then 4 elseif string.byte(c) >= 224 then 3 elseif string.byte(c) >= 192 then 2 else 1
		table.insert(out, { string.sub(text, i, i + n - 1), stack[#stack] })
		i += n
	end
	return out
end

local track = 0 -- the label being rendered's Tracking, at EM

local function advance(chars: { { any } }, from: number, to: number): number
	local w = 0
	for i = from, to do
		local g = GLYPHS[chars[i][1]]
		w += if g then g[4] else 0
		if i < to then
			w += (KERN[chars[i][1] .. chars[i + 1][1]] or 0) + track
		end
	end
	return w / EM
end

-- splits into lines (by "\n", and by words when `width` is given), widths at size 1
local function lines(chars: { { any } }, width: number?): { { any } }
	local out = {}
	local start = 1
	local i = 1
	local lastSpace = nil
	while i <= #chars do
		local ch = chars[i][1]
		if ch == "\n" then
			table.insert(out, { start, i - 1 })
			start, lastSpace = i + 1, nil
		else
			if ch == " " then
				lastSpace = i
			end
			if width and i > start and advance(chars, start, i) > width then
				if lastSpace and lastSpace > start then
					table.insert(out, { start, lastSpace - 1 })
					start = lastSpace + 1
				else
					table.insert(out, { start, i - 1 })
					start = i
				end
				lastSpace = nil
			end
		end
		i += 1
	end
	table.insert(out, { start, #chars })
	return out
end

local function show(label: any, own: boolean)
	-- (drawn as its own text, a label sized by its text sizes itself again)
	if own then
		local x, y = label:GetAttribute("DelaAutoX") == true, label:GetAttribute("DelaAutoY") == true
		label.AutomaticSize = if x and y then Enum.AutomaticSize.XY elseif x then Enum.AutomaticSize.X elseif y then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
	end
	busy[label] = true
	local t = if own then label:GetAttribute("DelaAlpha") or 0 else 1
	wrote[label] = t
	label.TextTransparency = t
	busy[label] = nil
	local holder = label:FindFirstChild("Dela")
	if holder then
		holder.Visible = not own
	end
end

function DelaText.Render(label: any)
	if label:GetAttribute("DelaAlpha") == nil then
		label:SetAttribute("DelaAlpha", label.TextTransparency)
		local auto = label.AutomaticSize
		label:SetAttribute("DelaAutoX", auto == Enum.AutomaticSize.X or auto == Enum.AutomaticSize.XY)
		label:SetAttribute("DelaAutoY", auto == Enum.AutomaticSize.Y or auto == Enum.AutomaticSize.XY)
		label.AutomaticSize = Enum.AutomaticSize.None
	end
	label.AutomaticSize = Enum.AutomaticSize.None
	local alpha = label:GetAttribute("DelaAlpha") :: number
	track = (tonumber(label:GetAttribute("Tracking")) or 0) * EM
	local autoX, autoY = label:GetAttribute("DelaAutoX") == true, label:GetAttribute("DelaAutoY") == true
	local chars = parse(label.Text, label.RichText, alpha)
	for _, c in chars do
		if c[1] ~= "\n" and not GLYPHS[c[1]] then
			return show(label, true)
		end
	end

	-- the size, and the lines
	local size = label.TextSize
	local width = if autoX then nil else box(label, "X")
	if label.TextScaled then
		local cap = label:FindFirstChildOfClass("UITextSizeConstraint")
		local one = math.max(advance(chars, 1, #chars), 0.01)
		size = math.min(if cap then cap.MaxTextSize else 100, (width or 1000) / one, box(label, "Y") / LINE)
	end
	local rows = lines(chars, if label.TextWrapped and width then width / size else nil)
	if width and not label.TextWrapped and label.TextTruncate ~= Enum.TextTruncate.None and #rows == 1 then
		local row = rows[1]
		if advance(chars, row[1], row[2]) * size > width + 0.5 then
			local dots = GLYPHS[ELLIPSIS][4] / EM
			while row[2] >= row[1] and (advance(chars, row[1], row[2]) + dots) * size > width do
				row[2] -= 1
			end
			row[2] += 1
			chars[row[2]] = { ELLIPSIS, chars[math.max(row[2] - 1, 1)] and chars[math.max(row[2] - 1, 1)][2] or alpha }
		end
	end
	local widest = 0
	for _, row in rows do
		widest = math.max(widest, advance(chars, row[1], row[2]) * size)
	end
	local lh = LINE * size

	-- the label follows the letters when it was sized by its text
	if autoX or autoY then
		local s = label.Size
		label.Size = UDim2.new(if autoX then 0 else s.X.Scale, if autoX then math.ceil(widest) else s.X.Offset, if autoY then 0 else s.Y.Scale, if autoY then math.ceil(lh * #rows) else s.Y.Offset)
	end

	-- the letters
	local holder = label:FindFirstChild("Dela")
	if not holder then
		holder = Instance.new("Frame")
		holder.Name = "Dela"
		holder.BackgroundTransparency = 1
		holder.Parent = label
	end
	local ax = if label.TextXAlignment == Enum.TextXAlignment.Center then 0.5 elseif label.TextXAlignment == Enum.TextXAlignment.Right then 1 else 0
	local ay = if label.TextYAlignment == Enum.TextYAlignment.Top then 0 elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then 1 else 0.5
	holder.AnchorPoint = Vector2.new(ax, ay)
	holder.Position = UDim2.fromScale(ax, ay)
	-- (UDim offsets are whole pixels, so the letters are placed by scale within the holder,
	-- which keeps their fractional advances)
	local hw, hh = math.max(math.ceil(widest), 1), math.max(math.ceil(lh * #rows), 1)
	holder.Size = UDim2.fromOffset(hw, hh)
	holder.ZIndex = label.ZIndex
	local k = size / EM
	local used = 0
	for r, row in rows do
		local pen = (hw - advance(chars, row[1], row[2]) * size) * ax
		for i = row[1], row[2] do
			local c = chars[i]
			local g = GLYPHS[c[1]]
			if c[1] ~= " " then
				used += 1
				local img = holder:FindFirstChild("G" .. used)
				if not img then
					local first = holder:FindFirstChild("G1")
					img = if first then first:Clone() else Instance.new("ImageLabel")
					img.Name = "G" .. used
					img.BackgroundTransparency = 1
					img.Image = ATLAS
					img.Parent = holder
				end
				img.Visible = true
				img.ZIndex = label.ZIndex
				img.ImageRectOffset = Vector2.new(g[1], g[2])
				img.ImageRectSize = Vector2.new(g[3], CELL)
				img.Position = UDim2.fromScale((pen - PAD * k) / hw, ((r - 1) * lh - PAD * k) / hh)
				img.Size = UDim2.fromScale(g[3] * k / hw, CELL * k / hh)
				img.ImageColor3 = if g[5] then Color3.new(1, 1, 1) else label.TextColor3
				img.ImageTransparency = c[2]
			end
			pen += (g[4] + (if i < row[2] then (KERN[c[1] .. chars[i + 1][1]] or 0) + track else 0)) * k
		end
	end
	local extra = used + 1
	while holder:FindFirstChild("G" .. extra) do
		holder["G" .. extra].Visible = false
		extra += 1
	end
	show(label, false)
	return nil
end

local function bind(label: Instance)
	if not (label:IsA("TextLabel") or label:IsA("TextButton")) or label:GetAttribute("Dela") ~= true or bound[label] then
		return
	end
	bound[label] = true
	local l = label :: any
	local function redo()
		DelaText.Render(l)
	end
	redo()
	for _, prop in { "Text", "TextColor3", "TextSize", "RichText" } do
		l:GetPropertyChangedSignal(prop):Connect(redo)
	end
	l:GetPropertyChangedSignal("TextTransparency"):Connect(function()
		if not busy[l] and l.TextTransparency ~= wrote[l] then
			l:SetAttribute("DelaAlpha", l.TextTransparency)
			redo()
		end
	end)
end

-- keeps every marked label under root (and any added later, such as cloned rows) drawn as its
-- text, colour, size or transparency change
function DelaText.Bind(root: Instance)
	bind(root)
	for _, d in root:GetDescendants() do
		bind(d)
	end
	root.DescendantAdded:Connect(bind)
end

-- puts a rendered label back to its own text (letters gone, its AutomaticSize back)
function DelaText.Clear(label: any)
	local holder = label:FindFirstChild("Dela")
	if holder then
		holder:Destroy()
	end
	local alpha = label:GetAttribute("DelaAlpha")
	if alpha == nil then
		return
	end
	local x, y = label:GetAttribute("DelaAutoX") == true, label:GetAttribute("DelaAutoY") == true
	busy[label] = true
	label.TextTransparency = alpha
	busy[label] = nil
	wrote[label] = nil
	label.AutomaticSize = if x and y then Enum.AutomaticSize.XY elseif x then Enum.AutomaticSize.X elseif y then Enum.AutomaticSize.Y else Enum.AutomaticSize.None
	for _, name in { "DelaAlpha", "DelaAutoX", "DelaAutoY" } do
		label:SetAttribute(name, nil)
	end
end

-- lays out every marked label under root now (Build modules, in Studio)
function DelaText.RenderAll(root: Instance)
	for _, d in root:GetDescendants() do
		if (d:IsA("TextLabel") or d:IsA("TextButton")) and d:GetAttribute("Dela") == true then
			DelaText.Render(d)
		end
	end
end

return DelaText
