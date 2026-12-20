/**
 * Turn raw ingredient lines into a shopping list: parse quantity / unit /
 * name, merge lines for the same ingredient (summing amounts that share a
 * unit), and group the result by supermarket aisle.
 *
 * It's a heuristic — ingredient lines are free text — so it errs towards *not*
 * merging: lines only combine when their cleaned-up names match exactly, and
 * every merged row keeps its original lines so nothing is hidden.
 *
 * Pure / client-safe.
 */
import { parseLeadingQuantity, formatQuantity } from './scaleIngredient';

// ── Units ──────────────────────────────────────────────────────────────────

interface UnitDef {
	/** Canonical unit amounts are summed in. */
	base: string;
	/** Multiplier into `base`. */
	factor: number;
}

/** Spelling → canonical unit. Metric mass/volume collapse to g / ml. */
const UNIT_ALIASES: [RegExp, UnitDef][] = [
	[/^(?:kg|kgs|kilos?|kilograms?)$/, { base: 'g', factor: 1000 }],
	[/^(?:g|gr|grams?|grammes?)$/, { base: 'g', factor: 1 }],
	[/^(?:mg|milligrams?)$/, { base: 'g', factor: 0.001 }],
	[/^(?:l|ltrs?|lit(?:er|re)s?)$/, { base: 'ml', factor: 1000 }],
	[/^(?:ml|millilit(?:er|re)s?)$/, { base: 'ml', factor: 1 }],
	[/^(?:cl|centilit(?:er|re)s?)$/, { base: 'ml', factor: 10 }],
	[/^(?:lbs?|pounds?)$/, { base: 'oz', factor: 16 }],
	[/^(?:oz|ounces?)$/, { base: 'oz', factor: 1 }],
	[/^(?:tsps?|teaspoons?)$/, { base: 'tsp', factor: 1 }],
	[/^(?:tbsps?|tbs|tablespoons?)$/, { base: 'tbsp', factor: 1 }],
	[/^(?:cups?)$/, { base: 'cup', factor: 1 }],
	[/^(?:cloves?)$/, { base: 'clove', factor: 1 }],
	[/^(?:tins?|cans?)$/, { base: 'tin', factor: 1 }],
	[/^(?:jars?)$/, { base: 'jar', factor: 1 }],
	[/^(?:packs?|packets?)$/, { base: 'pack', factor: 1 }],
	[/^(?:bunch(?:es)?)$/, { base: 'bunch', factor: 1 }],
	[/^(?:handfuls?)$/, { base: 'handful', factor: 1 }],
	[/^(?:pinch(?:es)?)$/, { base: 'pinch', factor: 1 }],
	[/^(?:sprigs?)$/, { base: 'sprig', factor: 1 }],
	[/^(?:slices?)$/, { base: 'slice', factor: 1 }],
	[/^(?:sticks?)$/, { base: 'stick', factor: 1 }],
	[/^(?:stalks?)$/, { base: 'stalk', factor: 1 }],
	[/^(?:heads?)$/, { base: 'head', factor: 1 }],
	[/^(?:sheets?)$/, { base: 'sheet', factor: 1 }],
	[/^(?:rashers?)$/, { base: 'rasher', factor: 1 }],
	[/^(?:bags?)$/, { base: 'bag', factor: 1 }],
	[/^(?:bottles?)$/, { base: 'bottle', factor: 1 }]
];

const PLURAL_UNIT: Record<string, string> = {
	cup: 'cups',
	clove: 'cloves',
	tin: 'tins',
	jar: 'jars',
	pack: 'packs',
	bunch: 'bunches',
	handful: 'handfuls',
	pinch: 'pinches',
	sprig: 'sprigs',
	slice: 'slices',
	stick: 'sticks',
	stalk: 'stalks',
	head: 'heads',
	sheet: 'sheets',
	rasher: 'rashers',
	bag: 'bags',
	bottle: 'bottles'
};

function lookupUnit(word: string): UnitDef | null {
	const w = word.toLowerCase().replace(/\.$/, '');
	for (const [re, def] of UNIT_ALIASES) if (re.test(w)) return def;
	return null;
}

// ── Names ──────────────────────────────────────────────────────────────────

/** Words describing size/prep that don't change what you buy. */
const DESCRIPTORS =
	/\b(?:large|medium|small|big|fresh|freshly|ripe|good|quality|organic|free[- ]range|heaped|level|rounded|generous|roughly|finely|thinly|coarsely|chopped|diced|sliced|minced|grated|crushed|peeled|halved|quartered|trimmed|deseeded|softened|melted|beaten|cooked|uncooked|extra|about|approx\.?|approximately)\b/g;

function singularWord(w: string): string {
	if (w.length <= 3) return w;
	if (/ies$/.test(w)) return w.slice(0, -3) + 'y';
	if (/(?:oes|shes|ches|xes|sses)$/.test(w)) return w.slice(0, -2);
	if (/[^su]s$/.test(w)) return w.slice(0, -1);
	return w;
}

/**
 * The cleaned name shown on the list ("red onions") and the key lines merge on
 * ("red onion"). Strips parentheticals, anything after a comma or dash, size /
 * prep words, a leading "of", and a trailing "to taste" / "for frying".
 */
export function cleanName(rest: string): { name: string; key: string } {
	let s = rest
		.replace(/\([^)]*\)/g, ' ')
		.split(/,|\s[-–—]\s|;/)[0]
		.replace(/\b(?:to taste|to serve|for (?:frying|serving|greasing|dusting|the \w+)|plus extra|or more|optional)\b.*$/i, '')
		.trim();
	s = s.replace(/^of\s+/i, '');
	// Tinned tomatoes are a different product from fresh ones, so keep the prep word.
	s = s.replace(/\b(?:chopped|crushed|diced|plum)\s+(tomato)/i, 'tinned $1');
	// "freshly ground black pepper" is just black pepper.
	s = s.replace(/\b(?:freshly\s+)?ground\s+((?:black|white)\s+)?pepper/i, (_, c) => `${c ?? 'black '}pepper`);
	const name = s
		.toLowerCase()
		.replace(DESCRIPTORS, ' ')
		.replace(/[^\p{L}\p{N}'& ]+/gu, ' ')
		.replace(/\s+/g, ' ')
		.trim();
	const key = name.replace(/&/g, 'and').split(' ').map(singularWord).join(' ');
	const fallback = rest.trim().toLowerCase();
	return { name: name || fallback, key: key || fallback };
}

// ── Line parsing ───────────────────────────────────────────────────────────

export interface ParsedLine {
	qty: number | null;
	/** Canonical unit ('' for a plain count), or null when there's no quantity. */
	unit: string | null;
	name: string;
	key: string;
}

export function parseLine(text: string): ParsedLine {
	const line = text.trim();
	const q = parseLeadingQuantity(line);
	if (!q) {
		const { name, key } = cleanName(line);
		return { qty: null, unit: null, name, key };
	}

	let qty = q.qty;
	let rest = q.rest;
	let unit = '';

	// "x" multiplier: "2 x 400g tins of tomatoes" → 2 tins.
	const mult = rest.match(/^x\s*/i);
	if (mult) {
		const inner = parseLeadingQuantity(rest.slice(mult[0].length));
		if (inner) {
			// Treat "2 x 400g tin" as 800g where a mass/volume follows directly.
			const innerUnit = inner.rest.match(/^([a-z]+)\.?\b\s*/i);
			const def = innerUnit ? lookupUnit(innerUnit[1]) : null;
			if (def && (def.base === 'g' || def.base === 'ml')) {
				qty = qty * inner.qty * def.factor;
				unit = def.base;
				rest = inner.rest.slice(innerUnit![0].length).replace(/^(?:tins?|cans?|jars?|packs?|packets?)\s+/i, '');
			}
		}
	}

	if (!unit) {
		// Unit attached ("200g") or as the next word ("2 tbsp", "3 cloves").
		const um = rest.match(/^([a-z]+)\.?(?=\s|$)\s*/i);
		const def = um ? lookupUnit(um[1]) : null;
		if (def && um) {
			qty = qty * def.factor;
			unit = def.base;
			rest = rest.slice(um[0].length);
		}
	}

	rest = rest.replace(/^of\s+/i, '');
	// "400g tin of tomatoes": the weight is what we sum; drop the container word.
	if (unit === 'g' || unit === 'ml') rest = rest.replace(/^(?:tins?|cans?|jars?|packs?|packets?|bags?|bottles?)\s+(?:of\s+)?/i, '');
	let { name, key } = cleanName(rest);

	// "2 garlic cloves" reads the unit last.
	if (!unit) {
		const trail = name.match(/\s+(cloves?|tins?|cans?|bunch(?:es)?|sprigs?|stalks?|heads?)$/i);
		const def = trail ? lookupUnit(trail[1]) : null;
		if (def && trail) {
			unit = def.base;
			name = name.slice(0, -trail[0].length);
			({ key } = cleanName(name));
		}
	}

	return { qty, unit, name, key };
}

// ── Aisles ─────────────────────────────────────────────────────────────────

export const AISLES = [
	'Fruit & veg',
	'Meat & fish',
	'Dairy, eggs & chilled',
	'Bakery',
	'Cupboard',
	'Herbs & spices',
	'Frozen',
	'Other'
] as const;
export type Aisle = (typeof AISLES)[number];

const w = (words: string) => new RegExp(`\\b(?:${words})(?:s|es)?\\b`, 'i');

/** First match wins, so the more specific rules come first. */
const AISLE_RULES: [RegExp, Aisle][] = [
	[/\b(?:kitchen roll|toilet roll|kitchen paper|tin ?foil|foil|cling ?film|baking paper|parchment|bin bags?|washing|detergent|soap|sponges?|bleach)\b/i, 'Other'],
	[w('frozen|ice cream'), 'Frozen'],
	[/\b(?:green|runner|broad|french|fine) beans?\b|\bsugar snap|\bmangetout\b/i, 'Fruit & veg'],
	[/^(?:freshly )?(?:ground )?(?:black )?pepper$|\bground pepper\b/i, 'Herbs & spices'],
	[/\bdried (?:cranberr|apricot|fig|date|cherr|mango|fruit|mushroom|porcini)/i, 'Cupboard'],
	[/\bdried (?:thyme|rosemary|basil|mint|parsley|sage|dill|tarragon|oregano|chilli|chili)/i, 'Herbs & spices'],
	[
		w(
			"cumin|paprika|turmeric|cinnamon|nutmeg|cayenne|garam masala|curry powder|five spice|allspice|cardamom|star anise|fennel seed|coriander seed|mustard seed|cumin seed|bay leaf|bay leave|oregano|saffron|sumac|za'?atar|salt|sea salt|black pepper|white pepper|peppercorn|chilli flake|chili flake|chilli powder|chili powder|garlic powder|onion powder|ground ginger|ground coriander|ground clove|mixed spice|spice|seasoning|vanilla extract"
		),
		'Herbs & spices'
	],
	[
		w(
			'stock|broth|bouillon|stock cube|passata|puree|purée|tomato paste|paste|ketchup|mayo|mayonnaise|mustard|vinegar|soy sauce|soy|tamari|worcestershire|sauce|honey|syrup|maple syrup|jam|oil|tinned|canned|chopped tomato|plum tomato|coconut milk|coconut cream|chickpea|lentil|bean|rice|pasta|spaghetti|penne|linguine|fusilli|rigatoni|lasagne|lasagna|tagliatelle|orzo|noodle|flour|sugar|cornflour|cornstarch|baking powder|bicarbonate of soda|baking soda|yeast|oat|chocolate|cocoa|nut|almond|walnut|cashew|peanut|pecan|hazelnut|pine nut|pistachio|sesame seed|seed|raisin|sultana|breadcrumb|panko|couscous|bulgur|quinoa|polenta|cereal|wine|beer|cider|brandy|cognac|rum|sherry|vodka|gin|whisky|whiskey|vermouth|marsala|mirin|sake|gelatine|gelatin|caper|olive|anchov(?:y|ie)|tuna|stock pot|tahini|miso|harissa|pesto|stuffing|cracker|biscuit'
		),
		'Cupboard'
	],
	[
		w(
			'chicken|beef|pork|lamb|mince|bacon|pancetta|chorizo|sausage|ham|prosciutto|salami|pepperoni|turkey|duck|steak|venison|veal|gammon|guanciale|salmon|cod|haddock|prawn|shrimp|fish|mussel|clam|squid|crab|lobster|scallop|mackerel|sea bass|trout|sardine|monkfish|hake|pollock|kipper'
		),
		'Meat & fish'
	],
	[
		w(
			'milk|butter|cream|double cream|single cream|soured cream|sour cream|cheese|parmesan|cheddar|mozzarella|feta|halloumi|ricotta|mascarpone|yoghurt|yogurt|egg|yolk|crème fraîche|creme fraiche|buttermilk|ghee|paneer|gruyère|gruyere|pecorino|goat cheese|goats cheese|quark|custard|pastry|puff pastry|filo|tofu|hummus|houmous|fresh pasta|gnocchi'
		),
		'Dairy, eggs & chilled'
	],
	[
		w(
			'bread|loaf|loave|baguette|roll|bun|tortilla|wrap|pitta|pita|naan|brioche|croissant|ciabatta|focaccia|sourdough|crumpet|bagel|muffin'
		),
		'Bakery'
	],
	[
		w(
			"onion|red onion|shallot|garlic|ginger|potato|sweet potato|carrot|celery|celeriac|leek|tomato|cherry tomato|pepper|bell pepper|courgette|zucchini|aubergine|eggplant|mushroom|spinach|kale|cabbage|lettuce|rocket|arugula|cucumber|broccoli|tenderstem|cauliflower|pea|sweetcorn|corn on the cob|squash|butternut|pumpkin|parsnip|swede|turnip|beetroot|radish|fennel|asparagus|avocado|lemon|lime|orange|apple|pear|banana|berry|berrie|strawberr(?:y|ie)|raspberr(?:y|ie)|blueberr(?:y|ie)|blackberr(?:y|ie)|grape|mango|pineapple|cherry|cherrie|peach|plum|fig|apricot|kiwi|melon|watermelon|rhubarb|pomegranate|parsley|coriander|cilantro|basil|mint|thyme|rosemary|sage|dill|chive|tarragon|chilli|chili|chillie|spring onion|scallion|lemongrass|salad|salad leave|watercress|pak choi|bok choy|sprout|chard|artichoke|okra|herb|bay|samphire|edamame|jalapeño|jalapeno|lamb's lettuce"
		),
		'Fruit & veg'
	]
];

export function aisleFor(name: string): Aisle {
	for (const [re, aisle] of AISLE_RULES) if (re.test(name)) return aisle;
	return 'Other';
}

// ── Merging ────────────────────────────────────────────────────────────────

export interface ShoppingItem {
	id: number;
	text: string;
	recipeTitle: string | null;
	checked: boolean;
}

export interface ShoppingGroup {
	key: string;
	name: string;
	/** Combined amount, e.g. "450g", "2 tbsp + 100ml", or '' when unknown. */
	amount: string;
	ids: number[];
	checked: boolean;
	lines: { text: string; recipeTitle: string | null }[];
	recipes: string[];
}

export interface ShoppingAisle {
	aisle: Aisle;
	groups: ShoppingGroup[];
}

function formatMetric(n: number): string {
	const r = Math.round(n * 100) / 100;
	return String(r);
}

/** "450g", "1.25kg", "300ml", "2 tbsp", "3 cloves", "2". */
export function formatAmount(qty: number, unit: string): string {
	if (unit === 'g') return qty >= 1000 ? `${formatMetric(qty / 1000)}kg` : `${Math.round(qty)}g`;
	if (unit === 'ml') return qty >= 1000 ? `${formatMetric(qty / 1000)}l` : `${Math.round(qty)}ml`;
	if (unit === 'oz') return qty >= 16 ? `${formatQuantity(qty / 16)}lb` : `${formatQuantity(qty)}oz`;
	const n = formatQuantity(qty);
	if (!unit) return n;
	const plural = qty > 1 && PLURAL_UNIT[unit] ? PLURAL_UNIT[unit] : unit;
	return `${n} ${plural}`;
}

function capitalise(s: string): string {
	return s.charAt(0).toUpperCase() + s.slice(1);
}

/** Merge raw items into named groups, bucketed by aisle in a fixed order. */
export function buildShoppingList(items: ShoppingItem[]): ShoppingAisle[] {
	const groups = new Map<
		string,
		{ name: string; totals: Map<string, number>; unquantified: boolean; items: ShoppingItem[] }
	>();

	for (const item of items) {
		const p = parseLine(item.text);
		let g = groups.get(p.key);
		if (!g) {
			g = { name: p.name, totals: new Map(), unquantified: false, items: [] };
			groups.set(p.key, g);
		}
		g.items.push(item);
		if (p.qty === null || p.unit === null) g.unquantified = true;
		else g.totals.set(p.unit, (g.totals.get(p.unit) ?? 0) + p.qty);
	}

	const byAisle = new Map<Aisle, ShoppingGroup[]>();
	for (const [key, g] of groups) {
		// Counted units first ("3"), then the rest in insertion order.
		const parts = [...g.totals.entries()]
			.sort(([a], [b]) => (a === '' ? -1 : b === '' ? 1 : 0))
			.map(([unit, qty]) => formatAmount(qty, unit));
		const group: ShoppingGroup = {
			key,
			name: capitalise(g.name),
			amount: parts.join(' + '),
			ids: g.items.map((i) => i.id),
			checked: g.items.every((i) => i.checked),
			lines: g.items.map((i) => ({ text: i.text, recipeTitle: i.recipeTitle })),
			recipes: [...new Set(g.items.map((i) => i.recipeTitle).filter((t): t is string => !!t))]
		};
		const aisle = aisleFor(g.name);
		if (!byAisle.has(aisle)) byAisle.set(aisle, []);
		byAisle.get(aisle)!.push(group);
	}

	return AISLES.filter((a) => byAisle.has(a)).map((aisle) => ({
		aisle,
		groups: byAisle.get(aisle)!.sort((a, b) => a.name.localeCompare(b.name))
	}));
}

/** Plain-text version of what's still to buy, for sharing or pasting elsewhere. */
export function shoppingListText(aisles: ShoppingAisle[]): string {
	const out: string[] = [];
	for (const a of aisles) {
		const todo = a.groups.filter((g) => !g.checked);
		if (!todo.length) continue;
		if (out.length) out.push('');
		out.push(a.aisle);
		for (const g of todo) out.push(`- ${g.name}${g.amount ? ` (${g.amount})` : ''}`);
	}
	return out.join('\n');
}

/** True for lines not worth putting on a list (tap water, ice). */
export function isSkippable(text: string): boolean {
	return /^(?:cold|warm|hot|boiling|tap|lukewarm)?\s*water$|^ice(?: cubes?)?$/i.test(parseLine(text).key);
}
