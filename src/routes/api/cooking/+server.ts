import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { activeCooks } from '$lib/server/progress';
import { parseInstructions } from '$lib/server/parse';
import { encodeId } from '$lib/ids';

/** Recipes currently being cooked ("Cooking now"), most recent first. */
export const GET: RequestHandler = () =>
	json({
		cooks: activeCooks(db, (i) => parseInstructions(i).filter((s) => s.type === 'step').length).map(
			({ id, ...rest }) => ({ eid: encodeId(id), ...rest })
		)
	});
