import type Database from 'better-sqlite3';
import { endCooking } from './progress.js';

export interface CookEntry {
	id: number;
	cookedAt: number;
	rating: number | null;
	note: string;
}

export interface CookStats {
	count: number;
	lastCookedAt: number | null;
	/** Mean of the rated entries, or null when none are rated. */
	avgRating: number | null;
}

export const MAX_NOTE_LENGTH = 2000;

/** Clamp a rating to 1–5, or null for anything else (unrated). */
export function cleanRating(rating: unknown): number | null {
	const n = Number(rating);
	if (rating === null || rating === undefined || rating === '' || !Number.isFinite(n)) return null;
	const r = Math.round(n);
	return r >= 1 && r <= 5 ? r : null;
}

function cleanNote(note: unknown): string {
	return typeof note === 'string' ? note.trim().slice(0, MAX_NOTE_LENGTH) : '';
}

/** A recipe's cook log, most recent first. */
export function listCooks(db: Database.Database, recipeId: string): CookEntry[] {
	return db
		.prepare(
			`SELECT id, cooked_at AS cookedAt, rating, note FROM cook_log
			 WHERE recipe_id = ? ORDER BY cooked_at DESC, id DESC`
		)
		.all(recipeId) as CookEntry[];
}

export function cookStats(db: Database.Database, recipeId: string): CookStats {
	return db
		.prepare(
			`SELECT COUNT(*) AS count, MAX(cooked_at) AS lastCookedAt, AVG(rating) AS avgRating
			 FROM cook_log WHERE recipe_id = ?`
		)
		.get(recipeId) as CookStats;
}

/**
 * Record that a recipe was cooked. Also ends any open cook session (and its
 * ticks), since logging it means the cook is finished.
 */
export function logCook(
	db: Database.Database,
	recipeId: string,
	opts: { cookedAt?: number; rating?: unknown; note?: unknown } = {},
	now = Date.now()
): CookEntry {
	const cookedAt =
		typeof opts.cookedAt === 'number' && Number.isFinite(opts.cookedAt) && opts.cookedAt <= now
			? Math.round(opts.cookedAt)
			: now;
	const rating = cleanRating(opts.rating);
	const note = cleanNote(opts.note);
	return db.transaction(() => {
		const info = db
			.prepare('INSERT INTO cook_log (recipe_id, cooked_at, rating, note) VALUES (?, ?, ?, ?)')
			.run(recipeId, cookedAt, rating, note);
		endCooking(db, recipeId);
		return { id: Number(info.lastInsertRowid), cookedAt, rating, note };
	})();
}

/** Change the rating and/or note of an entry. Returns false if it doesn't belong to the recipe. */
export function updateCook(
	db: Database.Database,
	recipeId: string,
	id: number,
	patch: { rating?: unknown; note?: unknown }
): boolean {
	const row = db.prepare('SELECT rating, note FROM cook_log WHERE id = ? AND recipe_id = ?').get(
		id,
		recipeId
	) as { rating: number | null; note: string } | undefined;
	if (!row) return false;
	const rating = 'rating' in patch ? cleanRating(patch.rating) : row.rating;
	const note = 'note' in patch ? cleanNote(patch.note) : row.note;
	db.prepare('UPDATE cook_log SET rating = ?, note = ? WHERE id = ?').run(rating, note, id);
	return true;
}

export function deleteCook(db: Database.Database, recipeId: string, id: number): boolean {
	return (
		db.prepare('DELETE FROM cook_log WHERE id = ? AND recipe_id = ?').run(id, recipeId).changes > 0
	);
}
