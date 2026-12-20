import { describe, it, expect } from 'vitest';
import {
	parseLine,
	aisleFor,
	buildShoppingList,
	shoppingListText,
	formatAmount,
	isSkippable,
	type ShoppingItem
} from './shoppingList';

const pick = (text: string) => {
	const p = parseLine(text);
	return { qty: p.qty, unit: p.unit, key: p.key };
};

describe('parseLine', () => {
	it('reads plain counts', () => {
		expect(pick('2 onions, finely chopped')).toEqual({ qty: 2, unit: '', key: 'onion' });
		expect(pick('1 large red onion')).toEqual({ qty: 1, unit: '', key: 'red onion' });
	});

	it('reads attached and spaced metric units, normalising to g / ml', () => {
		expect(pick('200g spaghetti')).toEqual({ qty: 200, unit: 'g', key: 'spaghetti' });
		expect(pick('1.5 kg potatoes')).toEqual({ qty: 1500, unit: 'g', key: 'potato' });
		expect(pick('500ml chicken stock')).toEqual({ qty: 500, unit: 'ml', key: 'chicken stock' });
		expect(pick('1 litre milk')).toEqual({ qty: 1000, unit: 'ml', key: 'milk' });
	});

	it('reads spoons, cups and count units', () => {
		expect(pick('2 tbsp olive oil')).toEqual({ qty: 2, unit: 'tbsp', key: 'olive oil' });
		expect(pick('½ tsp ground cumin')).toEqual({ qty: 0.5, unit: 'tsp', key: 'ground cumin' });
		expect(pick('3 cloves garlic, crushed')).toEqual({ qty: 3, unit: 'clove', key: 'garlic' });
		expect(pick('2 garlic cloves')).toEqual({ qty: 2, unit: 'clove', key: 'garlic' });
		expect(pick('2 tins of chickpeas')).toEqual({ qty: 2, unit: 'tin', key: 'chickpea' });
		expect(pick('a pinch of salt')).toEqual({ qty: 1, unit: 'pinch', key: 'salt' });
	});

	it('treats ground pepper as black pepper', () => {
		expect(pick('freshly ground black pepper').key).toBe('black pepper');
		expect(pick('Ground pepper, to taste').key).toBe('black pepper');
		expect(pick('¼ tsp ground white pepper').key).toBe('white pepper');
	});

	it('reads rashers as a unit', () => {
		expect(pick('12 rashers smoked streaky bacon')).toEqual({ qty: 12, unit: 'rasher', key: 'smoked streaky bacon' });
	});

	it('uses the top of a range', () => {
		expect(pick('2-3 carrots')).toEqual({ qty: 3, unit: '', key: 'carrot' });
	});

	it('handles "2 x 400g tins" as a total weight', () => {
		expect(pick('2 x 400g tins chopped tomatoes')).toEqual({ qty: 800, unit: 'g', key: 'tinned tomato' });
		expect(pick('400g tin of chopped tomatoes')).toEqual({ qty: 400, unit: 'g', key: 'tinned tomato' });
	});

	it('keeps tinned and fresh tomatoes apart', () => {
		expect(pick('4 tomatoes, chopped').key).toBe('tomato');
		expect(pick('400g chopped tomatoes').key).toBe('tinned tomato');
	});

	it('drops parentheticals and serving notes', () => {
		expect(pick('100g butter (softened)').key).toBe('butter');
		expect(pick('Olive oil, for frying')).toEqual({ qty: null, unit: null, key: 'olive oil' });
		expect(pick('Salt and pepper to taste').key).toBe('salt and pepper');
	});

	it('does not mistake a word starting with "a" for a quantity', () => {
		expect(pick('avocado, sliced')).toEqual({ qty: null, unit: null, key: 'avocado' });
	});
});

describe('aisleFor', () => {
	it.each([
		['red onion', 'Fruit & veg'],
		['fresh coriander', 'Fruit & veg'],
		['green beans', 'Fruit & veg'],
		['red pepper', 'Fruit & veg'],
		['ground coriander', 'Herbs & spices'],
		['black pepper', 'Herbs & spices'],
		['pepper', 'Herbs & spices'],
		['chicken thighs', 'Meat & fish'],
		['chicken stock', 'Cupboard'],
		['fish sauce', 'Cupboard'],
		['coconut milk', 'Cupboard'],
		['peanut butter', 'Cupboard'],
		['tinned tomato', 'Cupboard'],
		['unsalted butter', 'Dairy, eggs & chilled'],
		['eggs', 'Dairy, eggs & chilled'],
		['eggplant', 'Fruit & veg'],
		['butternut squash', 'Fruit & veg'],
		['frozen peas', 'Frozen'],
		['sourdough bread', 'Bakery'],
		['kitchen roll', 'Other'],
		['baking paper', 'Other'],
		['dried cranberries', 'Cupboard'],
		['brandy', 'Cupboard'],
		['washing up liquid', 'Other']
	])('%s → %s', (name, aisle) => {
		expect(aisleFor(name)).toBe(aisle);
	});
});

describe('formatAmount', () => {
	it('promotes large metric amounts', () => {
		expect(formatAmount(450, 'g')).toBe('450g');
		expect(formatAmount(1250, 'g')).toBe('1.25kg');
		expect(formatAmount(1500, 'ml')).toBe('1.5l');
	});
	it('pluralises count units', () => {
		expect(formatAmount(3, 'clove')).toBe('3 cloves');
		expect(formatAmount(1, 'clove')).toBe('1 clove');
		expect(formatAmount(1.5, 'tbsp')).toBe('1½ tbsp');
		expect(formatAmount(2, '')).toBe('2');
	});
});

describe('buildShoppingList', () => {
	let nextId = 1;
	const item = (text: string, recipeTitle: string | null = null, checked = false): ShoppingItem => ({
		id: nextId++,
		text,
		recipeTitle,
		checked
	});

	it('merges the same ingredient across recipes and sums shared units', () => {
		const list = buildShoppingList([
			item('2 onions, diced', 'Chilli'),
			item('1 onion', 'Gravy'),
			item('200g rice', 'Chilli'),
			item('1 kg rice', 'Risotto')
		]);
		const groups = list.flatMap((a) => a.groups);
		const onion = groups.find((g) => g.key === 'onion')!;
		expect(onion.amount).toBe('3');
		expect(onion.recipes).toEqual(['Chilli', 'Gravy']);
		expect(onion.lines).toHaveLength(2);
		expect(groups.find((g) => g.key === 'rice')!.amount).toBe('1.2kg');
	});

	it('lists amounts in different units side by side', () => {
		const [aisle] = buildShoppingList([item('2 tbsp olive oil'), item('100ml olive oil')]);
		expect(aisle.groups[0].amount).toBe('2 tbsp + 100ml');
	});

	it('leaves the amount blank when nothing was quantified', () => {
		const [aisle] = buildShoppingList([item('Salt'), item('Sea salt flakes')]);
		expect(aisle.groups.map((g) => g.amount)).toEqual(['', '']);
	});

	it('orders aisles in walking order and groups alphabetically', () => {
		const list = buildShoppingList([item('milk'), item('2 carrots'), item('1 apple'), item('mystery')]);
		expect(list.map((a) => a.aisle)).toEqual(['Fruit & veg', 'Dairy, eggs & chilled', 'Other']);
		expect(list[0].groups.map((g) => g.name)).toEqual(['Apple', 'Carrots']);
	});

	it('only counts a group as checked when every line is', () => {
		const list = buildShoppingList([item('1 lemon', null, true), item('2 lemons', null, false)]);
		expect(list[0].groups[0].checked).toBe(false);
	});

	it('exports what is still to buy as text', () => {
		const text = shoppingListText(
			buildShoppingList([item('2 carrots'), item('1 lemon', null, true), item('milk')])
		);
		expect(text).toBe('Fruit & veg\n- Carrots (2)\n\nDairy, eggs & chilled\n- Milk');
	});
});

describe('isSkippable', () => {
	it('skips water and ice', () => {
		expect(isSkippable('200ml boiling water')).toBe(true);
		expect(isSkippable('Water')).toBe(true);
		expect(isSkippable('Ice cubes')).toBe(true);
		expect(isSkippable('2 tbsp rose water')).toBe(false);
	});
});
