import { describe, it, expect, beforeEach, vi } from 'vitest';
import Database from 'better-sqlite3';
import { runMigrations } from './migrate.js';
import { createRecipe, type RecipeInput } from './edit.js';
import { searchRecipeCards, listTags } from './recipes.js';

vi.mock('./images.js', () => ({
	saveImageBuffer: vi.fn(),
	deleteImageFile: vi.fn(),
	deleteRecipeImages: vi.fn(),
	thumbPathFor: (p: string) => p.replace(/\.\w+$/, '_thumb.webp')
}));

function freshDb(): Database.Database {
	const db = new Database(':memory:');
	db.pragma('foreign_keys = ON');
	runMigrations(db);
	return db;
}

function make(db: Database.Database, o: Partial<RecipeInput>): string {
	const base: RecipeInput = {
		title: '', text: '', yield: '', prepTime: '', cookTime: '', totalTime: '',
		ingredients: '', instructions: '', notes: '', nutrition: '', link: '',
		favorite: false, wantToCook: false, tags: []
	};
	return createRecipe(db, { ...base, ...o });
}

let db: Database.Database;
beforeEach(() => {
	db = freshDb();
	make(db, { title: 'Chocolate Cake', ingredients: 'flour\ncocoa\nsugar', tags: ['Dessert', 'Baking'], favorite: true });
	make(db, { title: 'Carrot Soup', ingredients: 'carrots\nstock', tags: ['Dinner', 'Soup'], wantToCook: true });
	make(db, { title: 'Beef Stew', ingredients: 'beef\npotato', tags: ['Dinner'] });
});

function titles(cards: { title: string }[]): string[] {
	return cards.map((c) => c.title).sort();
}

describe('searchRecipeCards — text', () => {
	it('matches titles by FTS prefix', () => {
		expect(titles(searchRecipeCards(db, { q: 'choc' }))).toEqual(['Chocolate Cake']);
	});

	it('matches ingredients', () => {
		expect(titles(searchRecipeCards(db, { q: 'carrot' }))).toEqual(['Carrot Soup']);
	});

	it('matches by tag name', () => {
		expect(titles(searchRecipeCards(db, { q: 'baking' }))).toEqual(['Chocolate Cake']);
	});

	it('returns everything for an empty query', () => {
		expect(searchRecipeCards(db, { q: '' })).toHaveLength(3);
	});

	it('does not throw on punctuation-only queries', () => {
		expect(() => searchRecipeCards(db, { q: '!!!' })).not.toThrow();
		expect(searchRecipeCards(db, { q: '!!!' })).toHaveLength(0);
	});

	it('does not throw on FTS special characters', () => {
		expect(() => searchRecipeCards(db, { q: 'cake AND "soup' })).not.toThrow();
	});

	it('treats % in the query as a literal character in tag matching, not a LIKE wildcard', () => {
		make(db, { title: 'Exact Tag Recipe', tags: ['unicorn%'] });
		make(db, { title: 'Prefix Tag Recipe', tags: ['unicorncake'] });
		// Neither title contains "unicorn", so FTS matches nothing here — this
		// exercises only the tag-name LIKE branch. Unescaped, '%' in the query
		// becomes a wildcard, so "unicorn%" would incorrectly also match the
		// "unicorncake" tag; escaped, it matches only a tag containing a literal "%".
		expect(titles(searchRecipeCards(db, { q: 'unicorn%' }))).toEqual(['Exact Tag Recipe']);
	});
});

describe('searchRecipeCards — pagination', () => {
	it('limits results and reports enough rows to detect a next page', () => {
		const page1 = searchRecipeCards(db, { sort: 'title', limit: 2, offset: 0 });
		expect(titles(page1)).toEqual(['Beef Stew', 'Carrot Soup']);

		const page2 = searchRecipeCards(db, { sort: 'title', limit: 2, offset: 2 });
		expect(titles(page2)).toEqual(['Chocolate Cake']);
	});
});

describe('searchRecipeCards — filters', () => {
	it('filters by a single tag', () => {
		expect(titles(searchRecipeCards(db, { tags: ['Dinner'] }))).toEqual(['Beef Stew', 'Carrot Soup']);
	});

	it('ANDs multiple tags', () => {
		expect(titles(searchRecipeCards(db, { tags: ['Dinner', 'Soup'] }))).toEqual(['Carrot Soup']);
	});

	it('filters by favourite', () => {
		expect(titles(searchRecipeCards(db, { favorite: true }))).toEqual(['Chocolate Cake']);
	});

	it('filters by want-to-cook', () => {
		expect(titles(searchRecipeCards(db, { wantToCook: true }))).toEqual(['Carrot Soup']);
	});

	it('combines text and tag filters', () => {
		expect(titles(searchRecipeCards(db, { q: 'soup', tags: ['Dinner'] }))).toEqual(['Carrot Soup']);
	});
});

describe('listTags', () => {
	it('lists tags with recipe counts', () => {
		const tags = listTags(db);
		const dinner = tags.find((t) => t.name === 'Dinner');
		expect(dinner?.count).toBe(2);
		expect(tags.find((t) => t.name === 'Baking')?.count).toBe(1);
	});
});

describe('searchRecipeCards — cooked sorts', () => {
	function idOf(title: string): string {
		return (db.prepare('SELECT id FROM recipes WHERE title = ?').get(title) as { id: string }).id;
	}
	function cook(title: string, at: number) {
		db.prepare('INSERT INTO cook_log (recipe_id, cooked_at) VALUES (?, ?)').run(idOf(title), at);
	}

	beforeEach(() => {
		cook('Beef Stew', 100);
		cook('Beef Stew', 300);
		cook('Carrot Soup', 200);
	});

	it('exposes the last cooked time on cards', () => {
		const stew = searchRecipeCards(db, {}).find((c) => c.title === 'Beef Stew')!;
		expect(stew.last_cooked).toBe(300);
		expect(searchRecipeCards(db, { q: 'choc' })[0].last_cooked).toBeNull();
	});

	it('sorts recently cooked first, never-cooked last', () => {
		expect(searchRecipeCards(db, { sort: 'cooked' }).map((c) => c.title)).toEqual([
			'Beef Stew',
			'Carrot Soup',
			'Chocolate Cake'
		]);
	});

	it('sorts longest-ago first for "not cooked lately", never-cooked last', () => {
		expect(searchRecipeCards(db, { sort: 'forgotten' }).map((c) => c.title)).toEqual([
			'Carrot Soup',
			'Beef Stew',
			'Chocolate Cake'
		]);
	});
});
