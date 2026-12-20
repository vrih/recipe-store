import type { PageServerLoad } from './$types';
import db from '$lib/server/db';
import { listItems } from '$lib/server/shopping';
import { buildShoppingList, shoppingListText } from '$lib/shoppingList';
import { encodeId } from '$lib/ids';

export const load: PageServerLoad = () => {
	const items = listItems(db);
	const aisles = buildShoppingList(items);
	// Recipes on the list, for the "from" chips (in the order they were added).
	const recipes = new Map<string, string>();
	for (const i of items) if (i.recipeId && i.recipeTitle) recipes.set(encodeId(i.recipeId), i.recipeTitle);
	return {
		aisles,
		text: shoppingListText(aisles),
		recipes: [...recipes].map(([eid, title]) => ({ eid, title })),
		total: aisles.reduce((n, a) => n + a.groups.length, 0),
		checked: aisles.reduce((n, a) => n + a.groups.filter((g) => g.checked).length, 0)
	};
};
