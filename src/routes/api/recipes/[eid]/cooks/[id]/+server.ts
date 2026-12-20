import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { recipeIdFromEid } from '$lib/server/api';
import { updateCook, deleteCook } from '$lib/server/cookLog';

function entryId(raw: string): number {
	const n = Number(raw);
	if (!Number.isInteger(n) || n <= 0) throw error(404, 'Entry not found');
	return n;
}

/** Edit an entry's rating and/or note. Body: { rating?: 1–5 | null, note?: string }. */
export const PATCH: RequestHandler = async ({ params, request }) => {
	const id = recipeIdFromEid(db, params.eid);
	const body = await request.json().catch(() => ({}));
	const patch: { rating?: unknown; note?: unknown } = {};
	if ('rating' in body) patch.rating = body.rating;
	if ('note' in body) patch.note = body.note;
	if (!updateCook(db, id, entryId(params.id), patch)) throw error(404, 'Entry not found');
	return json({ ok: true });
};

export const DELETE: RequestHandler = ({ params }) => {
	const id = recipeIdFromEid(db, params.eid);
	if (!deleteCook(db, id, entryId(params.id))) throw error(404, 'Entry not found');
	return json({ ok: true });
};
