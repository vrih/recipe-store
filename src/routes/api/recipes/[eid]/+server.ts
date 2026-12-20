import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { recipeIdFromEid, recipeDetail, setRecipeFlags, recipeInputFromJson } from '$lib/server/api';
import { updateRecipe, deleteRecipe, ConflictError, NotFoundError } from '$lib/server/edit';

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

/**
 * Save the whole recipe. Body: recipe fields plus `version` (the version the
 * edit started from). 409 with { message, currentVersion } if it changed since.
 */
export const PUT: RequestHandler = async ({ params, request }) => {
	const id = recipeIdFromEid(db, params.eid);
	const body = await request.json().catch(() => null);
	const input = recipeInputFromJson(body);
	if (!input) throw error(400, 'Title is required');
	const expected = Number((body as { version?: unknown }).version);
	if (!Number.isInteger(expected)) throw error(400, 'version is required');
	try {
		return json({ version: updateRecipe(db, id, expected, input) });
	} catch (err) {
		if (err instanceof ConflictError) {
			return json(
				{
					message: 'This recipe was changed elsewhere since you opened it.',
					currentVersion: err.currentVersion
				},
				{ status: 409 }
			);
		}
		if (err instanceof NotFoundError) throw error(404, 'Recipe not found');
		throw err;
	}
};

export const DELETE: RequestHandler = ({ params }) => {
	deleteRecipe(db, recipeIdFromEid(db, params.eid));
	return json({ ok: true });
};
