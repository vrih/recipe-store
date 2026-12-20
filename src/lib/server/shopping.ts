import type Database from 'better-sqlite3';
import { parseIngredients } from './parse.js';
import { getRecipe } from './recipes.js';
import { getPlaylist } from './playlists.js';
import { scaleIngredient } from '../scaleIngredient.js';
import { isSkippable, type ShoppingItem } from '../shoppingList.js';

export interface StoredItem extends ShoppingItem {
	recipeId: string | null;
}

export const MAX_ITEM_LENGTH = 200;
export const MAX_SCALE = 20;

/** Every item on the list, oldest first. */
export function listItems(db: Database.Database): StoredItem[] {
	const rows = db
		.prepare(
			`SELECT s.id, s.text, s.recipe_id, s.checked, r.title
			 FROM shopping_items s LEFT JOIN recipes r ON r.id = s.recipe_id
			 ORDER BY s.created_at, s.id`
		)
		.all() as { id: number; text: string; recipe_id: string | null; checked: number; title: string | null }[];
	return rows.map((r) => ({
		id: r.id,
		text: r.text,
		recipeId: r.recipe_id,
		recipeTitle: r.recipe_id ? r.title || 'Untitled' : null,
		checked: !!r.checked
	}));
}

/**
 * Put a recipe's ingredients on the list, scaled by `scale`. Any lines already
 * there from the same recipe are replaced, so re-adding at a different
 * servings count updates rather than duplicates. Returns the number of lines
 * added, or null if the recipe doesn't exist.
 */
export function addRecipe(
	db: Database.Database,
	recipeId: string,
	scale = 1,
	now = Date.now()
): number | null {
	const recipe = getRecipe(db, recipeId);
	if (!recipe) return null;
	const s = Number.isFinite(scale) && scale > 0 ? Math.min(scale, MAX_SCALE) : 1;
	const lines = parseIngredients(recipe.ingredients)
		.filter((i) => i.type === 'item')
		.map((i) => scaleIngredient(i.text, s).slice(0, MAX_ITEM_LENGTH))
		.filter((t) => !isSkippable(t));
	db.transaction(() => {
		db.prepare('DELETE FROM shopping_items WHERE recipe_id = ?').run(recipeId);
		const ins = db.prepare(
			'INSERT INTO shopping_items (text, recipe_id, checked, created_at) VALUES (?, ?, 0, ?)'
		);
		for (const t of lines) ins.run(t, recipeId, now);
	})();
	return lines.length;
}

/** Add every recipe in a playlist at its original servings. Null if no such playlist. */
export function addPlaylist(db: Database.Database, playlistId: number, now = Date.now()): number | null {
	const pl = getPlaylist(db, playlistId);
	if (!pl) return null;
	let n = 0;
	db.transaction(() => {
		for (const r of pl.recipes) n += addRecipe(db, r.id, 1, now) ?? 0;
	})();
	return n;
}

/** Add free-typed items, one per non-blank line. Returns how many were added. */
export function addText(db: Database.Database, text: string, now = Date.now()): number {
	const lines = text
		.split(/\r?\n/)
		.map((l) => l.trim().slice(0, MAX_ITEM_LENGTH))
		.filter(Boolean);
	const ins = db.prepare(
		'INSERT INTO shopping_items (text, recipe_id, checked, created_at) VALUES (?, NULL, 0, ?)'
	);
	db.transaction(() => {
		for (const l of lines) ins.run(l, now);
	})();
	return lines.length;
}

function idList(ids: unknown): number[] {
	return Array.isArray(ids) ? ids.map(Number).filter((n) => Number.isInteger(n) && n > 0) : [];
}

export function setChecked(db: Database.Database, ids: unknown, checked: boolean): void {
	const upd = db.prepare('UPDATE shopping_items SET checked = ? WHERE id = ?');
	db.transaction(() => {
		for (const id of idList(ids)) upd.run(checked ? 1 : 0, id);
	})();
}

export function deleteItems(db: Database.Database, ids: unknown): void {
	const del = db.prepare('DELETE FROM shopping_items WHERE id = ?');
	db.transaction(() => {
		for (const id of idList(ids)) del.run(id);
	})();
}

export function removeRecipe(db: Database.Database, recipeId: string): void {
	db.prepare('DELETE FROM shopping_items WHERE recipe_id = ?').run(recipeId);
}

export function clearChecked(db: Database.Database): void {
	db.prepare('DELETE FROM shopping_items WHERE checked = 1').run();
}

export function clearAll(db: Database.Database): void {
	db.prepare('DELETE FROM shopping_items').run();
}

export function recipeOnList(db: Database.Database, recipeId: string): boolean {
	return !!db.prepare('SELECT 1 FROM shopping_items WHERE recipe_id = ? LIMIT 1').get(recipeId);
}

/** Number of unticked raw lines (cheap badge count for the nav). */
export function uncheckedCount(db: Database.Database): number {
	return (
		db.prepare('SELECT COUNT(*) AS n FROM shopping_items WHERE checked = 0').get() as { n: number }
	).n;
}
