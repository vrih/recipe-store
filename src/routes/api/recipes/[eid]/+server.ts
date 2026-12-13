import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { recipeIdFromEid, recipeDetail, setRecipeFlags } from '$lib/server/api';

/** Full recipe (raw markdown, parsed ingredients/steps, cook progress). */
export const GET: RequestHandler = ({ params }) => {
	const detail = recipeDetail(db, recipeIdFromEid(db, params.eid));
	if (!detail) throw error(404, 'Recipe not found');
	return json(detail);
};

/** Update flags. Body: { favorite?: boolean, wantToCook?: boolean }. */
export const PATCH: RequestHandler = async ({ params, request }) => {
	const id = recipeIdFromEid(db, params.eid);
	const body = await request.json().catch(() => null);
	if (!body || typeof body !== 'object') throw error(400, 'Invalid body');
	const result = setRecipeFlags(db, id, body as { favorite?: boolean; wantToCook?: boolean });
	if (!result) throw error(404, 'Recipe not found');
	return json(result);
};
