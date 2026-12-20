import { describe, it, expect, beforeEach } from 'vitest';
import Database from 'better-sqlite3';
import { runMigrations } from './migrate.js';
import {
	listItems,
	addRecipe,
	addPlaylist,
	addText,
	setChecked,
	deleteItems,
	removeRecipe,
	clearChecked,
	clearAll,
	recipeOnList,
	uncheckedCount
} from './shopping.js';
import { createPlaylist, addToPlaylist } from './playlists.js';

let db: Database.Database;
const texts = () => listItems(db).map((i) => i.text);

beforeEach(() => {
	db = new Database(':memory:');
	db.pragma('foreign_keys = ON');
	runMigrations(db);
	const ins = db.prepare(
		'INSERT INTO recipes (id, title, ingredients, created_at, updated_at) VALUES (?, ?, ?, 0, 0)'
	);
	ins.run('r1', 'Chilli', '# Base\n2 onions\n500g beef mince\n200ml boiling water');
	ins.run('r2', 'Rice', '300g rice\n1 onion');
});

describe('shopping list store', () => {
	it("adds a recipe's ingredients, skipping headers and water", () => {
		expect(addRecipe(db, 'r1')).toBe(2);
		expect(texts()).toEqual(['2 onions', '500g beef mince']);
		expect(listItems(db)[0]).toMatchObject({ recipeId: 'r1', recipeTitle: 'Chilli', checked: false });
	});

	it('scales and replaces when a recipe is added again', () => {
		addRecipe(db, 'r1');
		addRecipe(db, 'r1', 2);
		expect(texts()).toEqual(['4 onions', '1000 g beef mince']);
	});

	it('returns null for a missing recipe', () => {
		expect(addRecipe(db, 'nope')).toBeNull();
	});

	it('adds a whole playlist', () => {
		const pl = createPlaylist(db, 'Tea')!;
		addToPlaylist(db, pl.id, 'r1');
		addToPlaylist(db, pl.id, 'r2');
		expect(addPlaylist(db, pl.id)).toBe(4);
		expect(addPlaylist(db, 999)).toBeNull();
	});

	it('adds free text one item per line', () => {
		expect(addText(db, 'kitchen roll\n\n  6 eggs  ')).toBe(2);
		expect(texts()).toEqual(['kitchen roll', '6 eggs']);
		expect(listItems(db)[0].recipeId).toBeNull();
	});

	it('ticks, clears ticked, deletes and clears all', () => {
		addRecipe(db, 'r1');
		addText(db, 'foil');
		const [a, b, c] = listItems(db).map((i) => i.id);
		setChecked(db, [a, b], true);
		expect(uncheckedCount(db)).toBe(1);
		setChecked(db, [b], false);
		clearChecked(db);
		expect(texts()).toEqual(['500g beef mince', 'foil']);
		deleteItems(db, [c, 'junk', -1]);
		expect(texts()).toEqual(['500g beef mince']);
		clearAll(db);
		expect(texts()).toEqual([]);
	});

	it('removes one recipe and knows what is on the list', () => {
		addRecipe(db, 'r1');
		addRecipe(db, 'r2');
		expect(recipeOnList(db, 'r2')).toBe(true);
		removeRecipe(db, 'r2');
		expect(recipeOnList(db, 'r2')).toBe(false);
		expect(texts()).toEqual(['2 onions', '500g beef mince']);
	});

	it('keeps lines when their recipe is deleted', () => {
		addRecipe(db, 'r2');
		db.prepare(`DELETE FROM recipes WHERE id = 'r2'`).run();
		expect(listItems(db).map((i) => [i.text, i.recipeId])).toEqual([
			['300g rice', null],
			['1 onion', null]
		]);
	});
});
