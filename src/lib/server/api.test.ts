import { describe, it, expect, beforeEach } from 'vitest';
import Database from 'better-sqlite3';
import { runMigrations } from './migrate.js';
import { recipeDetail, setRecipeFlags, recipeIdFromEid, recipeInputFromJson } from './api.js';
import { setProgress } from './progress.js';
import { encodeId } from '../ids.js';

let db: Database.Database;
beforeEach(() => {
	db = new Database(':memory:');
	db.pragma('foreign_keys = ON');
	runMigrations(db);
	db.prepare(
		`INSERT INTO recipes (id, title, ingredients, instructions, created_at, updated_at)
		 VALUES ('example.com/soup', 'Soup', '# Base\n1 onion\n2 carrots', 'Chop.\n\nSimmer 20 minutes.', 0, 0)`
	).run();
	db.prepare(`INSERT INTO recipe_images (recipe_id, position, path) VALUES ('example.com/soup', 0, 'images/ab/0.jpg')`).run();
});

describe('native API helpers', () => {
	it('builds a recipe detail with parsed items, images and progress', () => {
		const d = recipeDetail(db, 'example.com/soup')!;
		expect(d.eid).toBe(encodeId('example.com/soup'));
		expect(d.ingredients.map((i) => i.type)).toEqual(['header', 'item', 'item']);
		expect(d.steps.filter((s) => s.type === 'step')).toHaveLength(2);
		expect(d.images).toEqual([{ url: '/api/images/ab/0.jpg', thumb: '/api/images/ab/0_thumb.webp' }]);
		expect(d.done).toEqual([]);
		expect(d.steps.map((s) => s.timers)).toEqual([[], [{ label: '20 min', seconds: 1200 }]]);
		expect(d.ingredientsText).toBe('# Base\n1 onion\n2 carrots');

		setProgress(db, 'example.com/soup', 'ingredient', d.ingredients[1].key, true);
		expect(recipeDetail(db, 'example.com/soup')!.done).toEqual([`ingredient:${d.ingredients[1].key}`]);
		expect(recipeDetail(db, 'missing')).toBeNull();
	});

	it('sets flags independently', () => {
		expect(setRecipeFlags(db, 'example.com/soup', { favorite: true })).toEqual({ favorite: true, wantToCook: false });
		expect(setRecipeFlags(db, 'example.com/soup', { wantToCook: true })).toEqual({ favorite: true, wantToCook: true });
		expect(setRecipeFlags(db, 'example.com/soup', {})).toEqual({ favorite: true, wantToCook: true });
		expect(setRecipeFlags(db, 'missing', { favorite: true })).toBeNull();
	});

	it('rejects unknown or malformed eids with 404', () => {
		expect(recipeIdFromEid(db, encodeId('example.com/soup'))).toBe('example.com/soup');
		expect(() => recipeIdFromEid(db, encodeId('nope'))).toThrow();
		expect(() => recipeIdFromEid(db, '!!!')).toThrow();
	});

	it('validates JSON recipe input', () => {
		expect(recipeInputFromJson(null)).toBeNull();
		expect(recipeInputFromJson({ title: '   ' })).toBeNull();
		const input = recipeInputFromJson({
			title: ' Stew ',
			ingredients: '1 leek',
			favorite: true,
			wantToCook: 'yes',
			tags: [' Winter ', '', 3, 'Soup'],
			yield: 4
		})!;
		expect(input.title).toBe('Stew');
		expect(input.ingredients).toBe('1 leek');
		expect(input.favorite).toBe(true);
		expect(input.wantToCook).toBe(false);
		expect(input.tags).toEqual(['Winter', 'Soup']);
		expect(input.yield).toBe('');
	});
});
