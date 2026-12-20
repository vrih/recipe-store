import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { recipeIdFromEid } from '$lib/server/api';
import { listCooks, cookStats, logCook } from '$lib/server/cookLog';

/** The recipe's cook log (newest first) plus summary stats. */
export const GET: RequestHandler = ({ params }) => {
	const id = recipeIdFromEid(db, params.eid);
	return json({ cooks: listCooks(db, id), stats: cookStats(db, id) });
};

/**
 * Log a cook. Body (all optional): { cookedAt?: epoch ms, rating?: 1–5, note?: string }.
 * Also ends the recipe's cook session, clearing its ticks.
 */
export const POST: RequestHandler = async ({ params, request }) => {
	const id = recipeIdFromEid(db, params.eid);
	const body = await request.json().catch(() => ({}));
	const entry = logCook(db, id, {
		cookedAt: typeof body.cookedAt === 'number' ? body.cookedAt : undefined,
		rating: body.rating,
		note: body.note
	});
	return json({ cook: entry, stats: cookStats(db, id) });
};
