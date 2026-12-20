import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { recipeIdFromEid } from '$lib/server/api';
import {
	listItems,
	addRecipe,
	addPlaylist,
	addText,
	setChecked,
	deleteItems,
	removeRecipe,
	clearChecked,
	clearAll
} from '$lib/server/shopping';
import { buildShoppingList, shoppingListText } from '$lib/shoppingList';
import { encodeId } from '$lib/ids';

function snapshot() {
	const items = listItems(db);
	const aisles = buildShoppingList(items);
	return {
		items: items.map(({ recipeId, ...rest }) => ({
			...rest,
			recipeEid: recipeId ? encodeId(recipeId) : null
		})),
		aisles,
		text: shoppingListText(aisles)
	};
}

/** The raw items plus the merged, aisle-grouped view and a plain-text export. */
export const GET: RequestHandler = () => json(snapshot());

/**
 * Add to the list. Body, any of:
 *   { recipes: [{ eid, scale? }] }  — a recipe's ingredients (replacing its earlier lines)
 *   { playlistId }                  — every recipe in a playlist
 *   { text }                        — free-typed items, one per line
 */
export const POST: RequestHandler = async ({ request }) => {
	const body = await request.json().catch(() => ({}));
	let added = 0;
	if (Array.isArray(body.recipes)) {
		for (const r of body.recipes) {
			const id = recipeIdFromEid(db, String(r?.eid ?? ''));
			added += addRecipe(db, id, Number(r?.scale ?? 1)) ?? 0;
		}
	}
	if (body.playlistId !== undefined) {
		const n = addPlaylist(db, Number(body.playlistId));
		if (n === null) throw error(404, 'Playlist not found');
		added += n;
	}
	if (typeof body.text === 'string') added += addText(db, body.text);
	return json({ added, ...snapshot() });
};

/** Tick or untick items. Body: { ids: number[], checked: boolean }. */
export const PATCH: RequestHandler = async ({ request }) => {
	const body = await request.json().catch(() => ({}));
	if (typeof body.checked !== 'boolean') throw error(400, 'checked must be a boolean');
	setChecked(db, body.ids, body.checked);
	return json(snapshot());
};

/**
 * Remove items. Body, one of:
 *   { ids: number[] }  — those items
 *   { recipeEid }      — everything that came from a recipe
 *   { checked: true }  — everything ticked
 *   { all: true }      — the whole list
 */
export const DELETE: RequestHandler = async ({ request }) => {
	const body = await request.json().catch(() => ({}));
	if (body.all === true) clearAll(db);
	else if (body.checked === true) clearChecked(db);
	else if (typeof body.recipeEid === 'string') removeRecipe(db, recipeIdFromEid(db, body.recipeEid));
	else if (Array.isArray(body.ids)) deleteItems(db, body.ids);
	else throw error(400, 'Nothing to delete');
	return json(snapshot());
};
