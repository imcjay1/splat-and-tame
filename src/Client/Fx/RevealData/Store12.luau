--!strict
-- Unlock rows for the six store animals (22 Dec 2026). Type: RareSetSpec.Row; loader: RareSetData.
-- burst is the moment each Reveal clip pays off; beats are landings, clicks and catches. Blendle's `veil` is extra data for
-- the code that fades its skin beside the clip (docs/pets12.md); the loader ignores it.

local rows: { [string]: any } = {
	Dribbles = { -- lands behind the ribbon it has painted with one ear
		burst = 1.95, clipEnd = 4.0, finale = "geysers",
		main = "#17B8B0", light = "#FFF0D6", deep = "#0E9A9A", accent = "#F2683C",
		paints = { "#17B8B0", "#5FE3D6", "#F2683C", "#E8A562" },
		emblem = { "......44.", ".....444.", "....222..", "...222...", "..111....", ".1111....", "13111....", "1311.....", "11......." },
		beats = { 0.35, 0.7, 1.15, 1.98, 2.92 },
	},
	Rollodillo = { -- pops open in front of its own coral stroke
		burst = 2.5, clipEnd = 4.4, finale = "geysers",
		main = "#FF6B57", light = "#FFEBD0", deep = "#667DA5", accent = "#FFC24A",
		paints = { "#FF6B57", "#FF9A82", "#7C93BA", "#FFC24A" },
		emblem = { "111111133", "111111133", "2222222.3", "........3", "....33333", "....3....", "....4....", "....4....", "....4...." },
		beats = { 0.8, 1.75, 2.34, 2.86 },
	},
	Astrotter = { -- grabs the planet and is swung round by it
		burst = 1.95, clipEnd = 4.8, finale = "comets",
		main = "#36C7C0", light = "#FFFFFF", deep = "#33406E", accent = "#FF8A3C",
		paints = { "#FF5FA2", "#FFD25A", "#35C6F0", "#FF8A3C", "#36C7C0" },
		emblem = { "...111...", "..11211..", ".1112111.", ".1111111.", "444444444", ".1111111.", ".1121111.", "..11111..", "...111..." },
		beats = { 0.95, 1.95, 3.0 },
	},
	Sledgehog = { -- the hockey stop
		burst = 1.12, clipEnd = 4.0, finale = "sparkle",
		main = "#7FD4F7", light = "#FFFFFF", deep = "#C22E3E", accent = "#E8414A",
		paints = { "#7FD4F7", "#C9F1FF", "#FFFFFF", "#E8414A" },
		emblem = { "....2....", ".2..1..2.", "..1.1.1..", "...111...", "211121112", "...111...", "..1.1.1..", ".2..1..2.", "....2...." },
		beats = { 0.95, 1.55, 2.7 },
	},
	Blendle = { -- colour runs in from the tail
		burst = 1.95, clipEnd = 4.0, finale = "geysers",
		main = "#63CF5A", light = "#FFF1CF", deep = "#8A3F8F", accent = "#B765B8",
		paints = { "#FF4F6D", "#FFB31A", "#5BD46B", "#3DA5FF", "#B45CFF" },
		emblem = { "..11111..", ".1.....1.", "1..111..1", "1.1...1.1", "1.1.44..1", "1.1.....1", "1..11111.", ".1.......", "..1111333" },
		beats = { 0.5, 1.8, 2.5, 2.85 },
		veil = {
			-- back to front: how the skin leaves and returns. Seconds into the clip; stagger between neighbours.
			order = { "Coil", "Tail", "LegBL", "LegBR", "Body", "LegFL", "LegFR", "Head", "Tongue" },
			Trick = { fadeOut = { 0.80, 1.15 }, fadeIn = { 2.62, 3.05 }, stagger = 0.025, newCoat = 1.6 },
			Reveal = { fadeIn = { 1.75, 2.35 }, stagger = 0.035 },
		},
	},
	Swatchtail = { -- the last card clicks home
		burst = 2.78, clipEnd = 4.6, finale = "sparkle",
		main = "#22B5AE", light = "#FFF3DC", deep = "#33478F", accent = "#FFCB4A",
		paints = { "#FF4F6D", "#FF7A1A", "#FFB31A", "#4CC95E", "#2FCFC4", "#3D8FFF", "#A45CFF" },
		emblem = { "1..111..4", "11.111.44", "111111444", ".1111144.", "222111333", "222222333", "...222...", "....4....", "....4...." },
		beats = { 1.35, 1.81, 2.0, 2.19, 2.38, 2.57, 2.76, 3.4 },
	},
}

return rows
