import { json, error } from '@sveltejs/kit';
import type { RequestHandler } from './$types';
import db from '$lib/server/db';
import { renamePlaylist, deletePlaylist, getPlaylist } from '$lib/server/playlists';
import { encodeId } from '$lib/ids';
import { imageUrl } from '$lib/paths';

function parseId(raw: string): number {
	const id = Number(raw);
	if (!Number.isInteger(id) || id <= 0) throw error(400, 'Invalid id');
	return id;
}

/** A playlist with its recipes in order. */
export const GET: RequestHandler = ({ params }) => {
	const playlist = getPlaylist(db, parseId(params.id));
	if (!playlist) throw error(404, 'Playlist not found');
	return json({
		id: playlist.id,
		name: playlist.name,
		recipes: playlist.recipes.map((r) => ({
			eid: encodeId(r.id),
			title: r.title,
			thumb: r.thumb ? imageUrl(r.thumb) : null
		}))
	});
};

/** Rename. Body: { name: string } */
export const PATCH: RequestHandler = async ({ params, request }) => {
	const { name } = await request.json();
	if (!renamePlaylist(db, parseId(params.id), typeof name === 'string' ? name : '')) {
		throw error(400, 'Invalid name or playlist');
	}
	return json({ ok: true });
};

export const DELETE: RequestHandler = ({ params }) => {
	deletePlaylist(db, parseId(params.id));
	return json({ ok: true });
};
