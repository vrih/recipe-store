import type { LayoutServerLoad } from './$types';
import db from '$lib/server/db';
import { activeCooks } from '$lib/server/progress';
import { parseInstructions } from '$lib/server/parse';
import { listItems } from '$lib/server/shopping';
import { buildShoppingList } from '$lib/shoppingList';

export const load: LayoutServerLoad = ({ url }) => {
	// Reading the pathname re-runs this on every navigation so the nav stays fresh.
	void url.pathname;
	const count = activeCooks(db, (i) => parseInstructions(i).filter((s) => s.type === 'step').length).length;
	return { cookingCount: count, shoppingCount: shoppingToBuy() };
};

/** Unticked rows on the shopping list, counted the way the list shows them (merged). */
function shoppingToBuy(): number {
	return buildShoppingList(listItems(db)).reduce(
		(n, a) => n + a.groups.filter((g) => !g.checked).length,
		0
	);
}
