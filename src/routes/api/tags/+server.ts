import { json } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { listTags } from '$lib/server/recipes';

/** All tags with recipe counts. */
export const GET: RequestHandler = () => json({ tags: listTags(db) });
