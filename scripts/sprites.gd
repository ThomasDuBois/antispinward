extends RefCounted
## Pixel-art sprites, built at runtime from ASCII art (one character = one art pixel; the game draws
## them at SCALE with nearest-neighbour filtering for the NES/SNES look). Easy to edit by hand:
## change the characters, keep every row in a sprite the same width (tests check this).

const SCALE := 2.0

const PALETTE := {
	"k": Color("1b2233"),   # outline
	"w": Color("f2f4f8"),   # suit
	"g": Color("b9c1d0"),   # suit shade
	"G": Color("7f8aa0"),   # dark gray (pack, boots)
	"v": Color("1d3f7a"),   # visor dark
	"V": Color("3f78d0"),   # visor
	"h": Color("b8e2ff"),   # visor glint
	"o": Color("f08a24"),   # orange accent
	"y": Color("ffd23f"),   # yellow light
	"p": Color("9a4fd0"),   # walker body
	"P": Color("6a2fa0"),   # walker shade
	"e": Color("ffffff"),   # eye white
	"b": Color("101018"),   # pupil
	"t": Color("f4f0d8"),   # teeth
	"f": Color("3a2a4a"),   # walker feet
	"m": Color("7d8aa5"),   # crate metal
	"M": Color("a9b6cf"),   # crate metal light
	"d": Color("4b5670"),   # crate dark
	"a": Color("ffb347"),   # crate bracket
	"r": Color("d03a3a"),   # sentry red
	"R": Color("7a1f2a"),   # sentry dark red
}

const PLAYER_UPPER := [
		"...kkkkkk...",
		"..kwwwwwwk..",
		".kwwkkkkkkk.",
		".kwkvvvVVVk.",
		".kwkvvVhVVk.",
		".kwkvvVVVVk.",
		".kwwkkkkkkk.",
		"..kwwwwwwk..",
		"..kkggggkk..",
		"kGGkwwwwwk..",
		"kGGkwwwwwwk.",
		"kGGkwoowwwk.",
		"kGGkwooywwk.",
		"kkkkwwwwwwk.",
		"..kwwggwwwk.",
		"..kkooooookk",
	]

const PLAYER_LEGS := {
	"idle": [
			"..kwwkwwwk..",
			"..kwwkwwwk..",
			"..kwgkwgwk..",
			"..kGGkGGGk..",
			"..kGGkGGGk..",
			"..kkkkkkkk..",
		],
	"runa": [
			"..kwwwwwwk..",
			".kwwkkkwwwk.",
			".kGwk.kwwk..",
			".kGGk.kwgk..",
			".kkkk.kGGGk.",
			"......kkkk..",
		],
	"runb": [
			"..kwwwwwwk..",
			".kwwwkkkwwk.",
			"..kwwk.kwGk.",
			"..kgwk.kGGk.",
			".kGGGk.kkkk.",
			"..kkkk......",
		],
	"jump": [
			"..kwwwwwwk..",
			".kwwkkkkwwk.",
			".kGGk..kGGk.",
			".kkkk..kkkk.",
			"............",
			"............",
		],
}

const WALKER_TOP := [
		"...kkkkk...",
		"..kpppppPk.",
		".kppppppppk",
		".kpkkppkkpk",
		".kpebppbepk",
		".kppppppppk",
		".kptpttptpk",
		"..kppppppk.",
		"..kPPPPPPk.",
	]

const WALKER_FEET := {
	"a": [
			".kffk.kffk.",
			".kkkk.kkkk.",
		],
	"b": [
			"..kffkkffk.",
			"..kkkkkkkk.",
		],
}

static var _cache := {}


static func texture(rows: Array, name: String) -> ImageTexture:
	if _cache.has(name):
		return _cache[name]
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			var ch: String = rows[y][x]
			if ch != ".":
				img.set_pixel(x, y, PALETTE[ch])
	var tex := ImageTexture.create_from_image(img)
	_cache[name] = tex
	return tex


## Astronaut body (helmet, torso, pack, legs) facing right; arms are drawn separately by the player.
## legs: "idle" | "runa" | "runb" | "jump"
static func player_rows(legs: String) -> Array:
	return PLAYER_UPPER + PLAYER_LEGS[legs]


static func player(legs: String) -> ImageTexture:
	return texture(player_rows(legs), "player_" + legs)


static func walker_rows(feet: String) -> Array:
	return WALKER_TOP + WALKER_FEET[feet]


static func walker(feet: String) -> ImageTexture:
	return texture(walker_rows(feet), "walker_" + feet)


## A stationary sentry (cannot be stomped): a spiked red turret, 11x11 like the walker.
const SENTRY := [
		"k....k....k",
		".k...k...k.",
		"..kkkkkkk..",
		".kRRRRRRRk.",
		"kkRrrrrrRkk",
		"kRrreerrrRk",
		"kRrrebrrrRk",
		"kkRrrrrrRkk",
		".kRRRRRRRk.",
		"..kkkkkkk..",
		".k.k.k.k.k.",
	]


static func sentry() -> ImageTexture:
	return texture(SENTRY, "sentry")


## 10x10 supply crate: metal frame, X brace, orange corner brackets.
static func crate_rows() -> Array:
	var rows := []
	for y in 10:
		var row := ""
		for x in 10:
			var c := "m"
			if x == 0 or x == 9 or y == 0 or y == 9:
				c = "k"
			elif x == 1 or y == 1:
				c = "M"
			elif x == 8 or y == 8:
				c = "d"
			elif x == y or x + y == 9:
				c = "d"
			if (x <= 2 and y <= 2 or x >= 7 and y <= 2 or x <= 2 and y >= 7 or x >= 7 and y >= 7) and c != "k":
				c = "a"
			row += c
		rows.append(row)
	return rows


static func crate() -> ImageTexture:
	return texture(crate_rows(), "crate")
