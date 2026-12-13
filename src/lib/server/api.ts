/**
 * JSON shapes for the native (SwiftUI) client. The web UI reads through
 * SvelteKit page loads; these helpers expose the same data as plain JSON with
 * raw markdown (the client renders it) and camelCase keys.
 */
import type Database from 'better-sqlite3';
import { error } from '@sveltejs/kit';
import { getRecipe, getRecipeImages, getRecipeTags, type RecipeCard } from './recipes.js';
import { parseIngredients, parseInstructions } from './parse.js';
import { getProgress } from './progress.js';
import { playlistIdsForRecipe } from './playlists.js';
import { thumbPathFor } from './images.js';
import type { RecipeInput } from './edit.js';
import { detectTimes } from '../times.js';
import { decodeId, encodeId } from '../ids.js';
import { imageUrl } from '../paths.js';

/** Decode an eid and confirm the recipe exists; 404 otherwise. */
export function recipeIdFromEid(db: Database.Database, eid: string): string {
	let id: string;
	try {
		id = decodeId(eid);
	} catch {
		throw error(404, 'Recipe not found');
	}
	if (!getRecipe(db, id)) throw error(404, 'Recipe not found');
	return id;
}

export interface CardJson {
	eid: string;
	title: string;
	favorite: boolean;
	wantToCook: boolean;
	thumb: string | null;
}

export function cardJson(c: RecipeCard): CardJson {
	return {
		eid: encodeId(c.id),
		title: c.title,
		favorite: c.favorite,
		wantToCook: c.want_to_cook,
		thumb: c.thumb ? imageUrl(c.thumb) : null
	};
}

export interface RecipeDetailJson {
	eid: string;
	title: string;
	text: string;
	yield: string;
	prepTime: string;
	cookTime: string;
	totalTime: string;
	link: string;
	notes: string;
	nutrition: string;
	favorite: boolean;
	wantToCook: boolean;
	version: number;
	updatedAt: number;
	tags: string[];
	images: { url: string; thumb: string }[];
	ingredients: { type: 'header' | 'item'; key: string; text: string }[];
	/** Each step carries the durations detected in it, for one-tap timers. */
	steps: { type: 'header' | 'step'; key: string; text: string; timers: { label: string; seconds: number }[] }[];
	/** Raw fields, for the editor. */
	ingredientsText: string;
	instructionsText: string;
	/** Completed cook-mode items as `${kind}:${key}`. */
	done: string[];
	playlistIds: number[];
}

/** Full recipe for the native client, or null if missing. */
export function recipeDetail(db: Database.Database, id: string): RecipeDetailJson | null {
	const r = getRecipe(db, id);
	if (!r) return null;
	return {
		eid: encodeId(r.id),
		title: r.title,
		text: r.text,
		yield: r.yield,
		prepTime: r.prep_time,
		cookTime: r.cook_time,
		totalTime: r.total_time,
		link: r.link,
		notes: r.notes,
		nutrition: r.nutrition,
		favorite: !!r.favorite,
		wantToCook: !!r.want_to_cook,
		version: r.version,
		updatedAt: r.updated_at,
		tags: getRecipeTags(db, id),
		images: getRecipeImages(db, id).map((p) => ({ url: imageUrl(p), thumb: imageUrl(thumbPathFor(p)) })),
		ingredients: parseIngredients(r.ingredients).map(({ type, key, text }) => ({ type, key, text })),
		steps: parseInstructions(r.instructions).map(({ type, key, text }) => ({
			type,
			key,
			text,
			timers: type === 'step' ? detectTimes(text).map(({ label, seconds }) => ({ label, seconds })) : []
		})),
		ingredientsText: r.ingredients,
		instructionsText: r.instructions,
		done: getProgress(db, id),
		playlistIds: playlistIdsForRecipe(db, id)
	};
}

/**
 * Set the favourite and/or want-to-cook flags. Returns the resulting flags, or
 * null if the recipe doesn't exist.
 */
export function setRecipeFlags(
	db: Database.Database,
	id: string,
	flags: { favorite?: boolean; wantToCook?: boolean },
	now = Date.now()
): { favorite: boolean; wantToCook: boolean } | null {
	const sets: string[] = [];
	const params: Record<string, unknown> = { id, now };
	if (typeof flags.favorite === 'boolean') {
		sets.push('favorite = @favorite');
		params.favorite = flags.favorite ? 1 : 0;
	}
	if (typeof flags.wantToCook === 'boolean') {
		sets.push('want_to_cook = @want');
		params.want = flags.wantToCook ? 1 : 0;
	}
	if (sets.length) {
		db.prepare(`UPDATE recipes SET ${sets.join(', ')}, updated_at = @now WHERE id = @id`).run(params);
	}
	const row = db.prepare('SELECT favorite, want_to_cook FROM recipes WHERE id = ?').get(id) as
		| { favorite: number; want_to_cook: number }
		| undefined;
	return row ? { favorite: !!row.favorite, wantToCook: !!row.want_to_cook } : null;
}

/**
 * Validate a JSON recipe body from the native client into a RecipeInput.
 * Returns null when the body isn't an object or the title is blank.
 */
export function recipeInputFromJson(body: unknown): RecipeInput | null {
	if (!body || typeof body !== 'object') return null;
	const b = body as Record<string, unknown>;
	const str = (k: string) => (typeof b[k] === 'string' ? (b[k] as string) : '');
	const input: RecipeInput = {
		title: str('title').trim(),
		text: str('text'),
		yield: str('yield').trim(),
		prepTime: str('prepTime').trim(),
		cookTime: str('cookTime').trim(),
		totalTime: str('totalTime').trim(),
		ingredients: str('ingredients'),
		instructions: str('instructions'),
		notes: str('notes'),
		nutrition: str('nutrition'),
		link: str('link').trim(),
		favorite: b.favorite === true,
		wantToCook: b.wantToCook === true,
		tags: Array.isArray(b.tags)
			? b.tags.filter((t): t is string => typeof t === 'string').map((t) => t.trim()).filter(Boolean)
			: []
	};
	return input.title ? input : null;
}
