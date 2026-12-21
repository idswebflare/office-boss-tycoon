--!strict
-- The 11 penthouse decor spots and their 41 items, from the original LS table.
-- Positions (p) and sizes (box) are in metres in penthouse-local space, already scaled by 0.75
-- so the suite fits the tower footprint (24 x 19 m). y = 0 is the lower floor, MEZZ is the mezzanine.
-- [NEW] the bar is now a juice/smoothie bar (no alcohol) to keep the maturity rating low.

local MEZZ = 4.05 -- 5.4 m * 0.75

export type Item = { name: string, cost: number, desc: string, bonus: number? }
export type Spot = {
	key: string,
	name: string,
	emoji: string,
	p: Vector3,
	box: Vector3,
	use: string?, -- interaction verb
	useText: string?,
	vip: boolean?,
	items: { Item },
}

local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x * 0.75, y, z * 0.75)
end
local function b(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z) * 0.75
end

local Catalog = {}
Catalog.MEZZ = MEZZ
Catalog.HEIGHT = MEZZ * 2
Catalog.HALF_W = 12 -- x extent (metres)
Catalog.HALF_D = 9 -- z extent (metres)
Catalog.MEZZ_EDGE = 5.5 * 0.75 -- mezzanine covers z > this
Catalog.LIFT = Vector3.new(0, 0, 2.6)
Catalog.STAIR_CENTER = Vector3.new(-5.2, 0, 2.4)
Catalog.ARRIVE = Vector3.new(-10.4, 0, -6.6)

Catalog.Spots = {
	{
		key = "sofa", name = "Sofa", emoji = "🛋️", p = v(-9.5, 0, -4.2), box = b(3.4, 1, 1.2),
		use = "sit", useText = "Sit down",
		items = {
			{ name = "Cognac Leather Sofa", cost = 1.2e11, desc = "Deep-seated Italian leather." },
			{ name = "Emerald Velvet Sectional", cost = 1.5e12, desc = "Velvet chaise sectional on a brass plinth." },
			{ name = "Cloud Curve Sofa", cost = 2e13, desc = "A sweeping crescent of hand-loomed boucle." },
			{ name = "Gilded Chesterfield", cost = 3e14, desc = "Tufted black leather with gold buttons." },
		},
	},
	{
		key = "table", name = "Coffee table", emoji = "☕", p = v(-9.5, 0, -6.4), box = b(1.6, 0.5, 0.9),
		items = {
			{ name = "Walnut Coffee Table", cost = 8e10, desc = "Solid walnut, hand-oiled." },
			{ name = "Carrara Marble Drum", cost = 1e12, desc = "Carved from one block of marble." },
			{ name = "Smoked Glass & Brass", cost = 1.2e13, desc = "Floating glass in a brass frame." },
			{ name = "Diamond-Inlay Table", cost = 1.5e14, desc = "Black marble ringed with diamonds." },
		},
	},
	{
		key = "rug", name = "Rug", emoji = "🧶", p = v(-9.5, 0, -5.6), box = b(6.2, 0.06, 4.4),
		items = {
			{ name = "Grey Wool Rug", cost = 5e10, desc = "Thick New Zealand wool." },
			{ name = "Antique Persian Rug", cost = 6e11, desc = "Hand-knotted, 150 years old." },
			{ name = "Silk Ombre Rug", cost = 8e12, desc = "Pure silk fading from dusk to night." },
			{ name = "Gold-Thread Rug", cost = 1e14, desc = "Woven with real gold thread." },
		},
	},
	{
		key = "chand", name = "Chandelier", emoji = "💡", p = v(-9.5, 0, -5.6), box = b(2.6, 4.4, 2.6),
		use = "dim", useText = "Mood lighting",
		items = {
			{ name = "Brass Pendant Cluster", cost = 1.5e11, desc = "Nine hand-blown globes on brass drops." },
			{ name = "Crystal Waterfall", cost = 2e12, desc = "A cascade of cut crystal." },
			{ name = "Halo Rings", cost = 2.5e13, desc = "Three floating rings of light." },
			{ name = "Gold Sunburst", cost = 4e14, desc = "A 3-metre burst of golden rays." },
		},
	},
	{
		key = "car", name = "Showpiece car", emoji = "🏎️", p = v(8.5, 0, -6), box = b(4.8, 1.3, 4.8),
		use = "rev", useText = "Rev the engine",
		items = {
			{ name = "Vintage Scooter", cost = 2e11, desc = "A mint 1960s Italian scooter." },
			{ name = "Classic Roadster", cost = 3e12, desc = "Cherry-red 1950s convertible." },
			{ name = "Midnight Hypercar", cost = 4e13, desc = "1,500 horsepower. Never driven." },
			{ name = "Gold Hypercar", cost = 1e15, desc = "Plated in solid gold. The ultimate flex." },
		},
	},
	{
		key = "sculpt", name = "Sculpture", emoji = "🗿", p = v(0, 0, -7.4), box = b(1, 2.4, 1),
		use = "spin", useText = "Give it a spin",
		items = {
			{ name = "Abstract Marble Form", cost = 1e11, desc = "Interlocking rings of white marble." },
			{ name = "Amethyst Geode", cost = 1.2e12, desc = "A cave of purple crystal." },
			{ name = "Levitating Gold Orb", cost = 1.8e13, desc = "A gold sphere floating in mid-air." },
			{ name = "The Giant Diamond", cost = 3e14, desc = "The largest diamond on Earth, slowly turning." },
		},
	},
	{
		key = "bar", name = "Juice bar", emoji = "🥤", p = v(-9, 0, 10.3), box = b(4.6, 1.6, 2.6),
		use = "drink", useText = "Grab a smoothie",
		items = {
			{ name = "Brass Drinks Cart", cost = 1e11, desc = "Stocked with fresh juices." },
			{ name = "Marble & Walnut Bar", cost = 1.5e12, desc = "A proper bar with four leather stools." },
			{ name = "Backlit Onyx Bar", cost = 2e13, desc = "Glowing onyx and a wall of rare sodas." },
			{ name = "Gold Bar & Fountain", cost = 3e14, desc = "Solid gold counter and a sparkling-juice fountain." },
		},
	},
	{
		key = "aqua", name = "Aquarium", emoji = "🐠", p = v(8.5, 0, 10.4), box = b(3.2, 2, 1.2),
		use = "feed", useText = "Feed the fish",
		items = {
			{ name = "Reef Tank", cost = 1.5e11, desc = "A living coral reef." },
			{ name = "Floor-to-Ceiling Cylinder", cost = 2.5e12, desc = "Five metres of tropical ocean." },
			{ name = "Shark Tank", cost = 4e13, desc = "Two friendly reef sharks. Do not tap the glass." },
		},
	},
	{
		key = "desk", name = "Boss desk", emoji = "🖋️", p = Vector3.new(9 * 0.75, MEZZ, 8.3 * 0.75), box = b(2.8, 1.6, 2.2),
		use = "sit", useText = "Sit at the desk",
		items = {
			{ name = "Oak Executive Desk", cost = 1e11, desc = "Where empires are planned." },
			{ name = "Glass Command Desk", cost = 1.5e12, desc = "Three screens. Total control." },
			{ name = "Marble Slab & Throne", cost = 2e13, desc = "A monolith desk and a velvet throne." },
			{ name = "Solid Gold Desk", cost = 3e14, desc = "Gold desk. Gold throne. Gold everything." },
		},
	},
	{
		key = "piano", name = "Grand piano", emoji = "🎹", p = Vector3.new(-9 * 0.75, MEZZ, 7 * 0.75), box = b(1.6, 1.3, 2.8),
		use = "play", useText = "Play",
		items = {
			{ name = "Black Concert Grand", cost = 3e11, desc = "Hand-built concert grand." },
			{ name = "White Lacquer Grand", cost = 4e12, desc = "For playing at sunset." },
			{ name = "Crystal Grand Piano", cost = 6e13, desc = "A see-through crystal body on gold legs." },
		},
	},
	{
		key = "scope", name = "Telescope", emoji = "🔭", p = Vector3.new(-4.5 * 0.75, MEZZ, 5.9 * 0.75 + 1.2), box = b(1, 1.8, 1.4),
		use = "look", useText = "Look through it",
		items = {
			{ name = "Brass Telescope", cost = 6e10, desc = "Keep an eye on your competitors." },
			{ name = "Observatory Refractor", cost = 8e11, desc = "See the moons of Jupiter from your office." },
			{ name = "Gold Star-Gazer", cost = 1e13, desc = "Even the stars work for you now." },
		},
	},
	-- [NEW] game-pass spot: a gold statue of the owner's own avatar
	{
		key = "statue", name = "Statue of You", emoji = "🏆", p = Vector3.new(3.4, 0, -6.4), box = Vector3.new(1.2, 2.4, 1.2),
		vip = true,
		items = {
			{ name = "Golden Statue of You", cost = 1e11, desc = "VIP Decor pass. You, in solid gold.", bonus = 0.05 },
		},
	},
} :: { Spot }

function Catalog.byKey(key: string): (Spot?, number?)
	for i, s in ipairs(Catalog.Spots) do
		if s.key == key then
			return s, i
		end
	end
	return nil, nil
end

return Catalog
