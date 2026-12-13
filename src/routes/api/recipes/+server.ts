import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { searchRecipeCards, type SortKey } from '$lib/server/recipes';
import { cardJson, recipeInputFromJson } from '$lib/server/api';
import { createRecipe } from '$lib/server/edit';
import { encodeId } from '$lib/ids';

const SORTS: SortKey[] = ['created', 'updated', 'title'];
const DEFAULT_LIMIT = 60;
const MAX_LIMIT = 200;

/**
 * Search/list recipes for the native client. Query params mirror the web index:
 * q, tag (repeatable), fav=1, want=1, sort=created|updated|title, offset, limit.
 */
export const GET: RequestHandler = ({ url }) => {
	const sp = url.searchParams;
	const sortParam = sp.get('sort') as SortKey;
	const sort = SORTS.includes(sortParam) ? sortParam : 'created';
	const num = (k: string) => {
		const n = Number(sp.get(k));
		return Number.isFinite(n) && n > 0 ? Math.floor(n) : 0;
	};
	const offset = num('offset');
	const limit = Math.min(num('limit') || DEFAULT_LIMIT, MAX_LIMIT);

	// One extra row tells us whether another page exists.
	const rows = searchRecipeCards(db, {
		q: sp.get('q') ?? '',
		tags: sp.getAll('tag'),
		favorite: sp.get('fav') === '1',
		wantToCook: sp.get('want') === '1',
		sort,
		limit: limit + 1,
		offset
	});
	const hasMore = rows.length > limit;
	return json({
		recipes: rows.slice(0, limit).map(cardJson),
		nextOffset: hasMore ? offset + limit : null
	});
};

/** Create a recipe. Body: recipe fields as JSON (title required). Returns { eid }. */
export const POST: RequestHandler = async ({ request }) => {
	const input = recipeInputFromJson(await request.json().catch(() => null));
	if (!input) throw error(400, 'Title is required');
	return json({ eid: encodeId(createRecipe(db, input)) }, { status: 201 });
};
