import { describe, it, expect, beforeEach } from 'vitest';
import Database from 'better-sqlite3';
import { runMigrations } from './migrate.js';
import { logCook, listCooks, cookStats, updateCook, deleteCook, cleanRating } from './cookLog.js';
import { startCooking, setProgress, getProgress, activeCooks } from './progress.js';

let db: Database.Database;
beforeEach(() => {
	db = new Database(':memory:');
	db.pragma('foreign_keys = ON');
	runMigrations(db);
	db.prepare(`INSERT INTO recipes (id, title, created_at, updated_at) VALUES ('r1', 'Soup', 0, 0), ('r2', 'Cake', 0, 0)`).run();
});

describe('cook log', () => {
	it('starts empty', () => {
		expect(listCooks(db, 'r1')).toEqual([]);
		expect(cookStats(db, 'r1')).toEqual({ count: 0, lastCookedAt: null, avgRating: null });
	});

	it('logs cooks newest first with stats', () => {
		logCook(db, 'r1', { cookedAt: 1000, rating: 4 }, 5000);
		logCook(db, 'r1', { cookedAt: 3000, rating: 5, note: '  more chilli  ' }, 5000);
		logCook(db, 'r1', { cookedAt: 2000 }, 5000);
		logCook(db, 'r2', {}, 5000);
		const cooks = listCooks(db, 'r1');
		expect(cooks.map((c) => c.cookedAt)).toEqual([3000, 2000, 1000]);
		expect(cooks[0].note).toBe('more chilli');
		expect(cookStats(db, 'r1')).toEqual({ count: 3, lastCookedAt: 3000, avgRating: 4.5 });
	});

	it('defaults to now and refuses future dates', () => {
		expect(logCook(db, 'r1', {}, 5000).cookedAt).toBe(5000);
		expect(logCook(db, 'r1', { cookedAt: 9999 }, 5000).cookedAt).toBe(5000);
	});

	it('ends the cook session and clears ticks', () => {
		startCooking(db, 'r1', Date.now());
		setProgress(db, 'r1', 'step', 's1', true);
		logCook(db, 'r1');
		expect(getProgress(db, 'r1')).toEqual([]);
		expect(activeCooks(db, () => 1)).toEqual([]);
	});

	it('cleans ratings', () => {
		expect(cleanRating(3)).toBe(3);
		expect(cleanRating('4')).toBe(4);
		expect(cleanRating(0)).toBeNull();
		expect(cleanRating(6)).toBeNull();
		expect(cleanRating(null)).toBeNull();
		expect(cleanRating('')).toBeNull();
	});

	it('updates and deletes only within the right recipe', () => {
		const e = logCook(db, 'r1', { rating: 2, note: 'meh' });
		expect(updateCook(db, 'r2', e.id, { rating: 5 })).toBe(false);
		expect(updateCook(db, 'r1', e.id, { rating: 5 })).toBe(true);
		expect(listCooks(db, 'r1')[0]).toMatchObject({ rating: 5, note: 'meh' });
		expect(updateCook(db, 'r1', e.id, { rating: null })).toBe(true);
		expect(listCooks(db, 'r1')[0].rating).toBeNull();
		expect(deleteCook(db, 'r2', e.id)).toBe(false);
		expect(deleteCook(db, 'r1', e.id)).toBe(true);
		expect(listCooks(db, 'r1')).toEqual([]);
	});

	it('goes when the recipe is deleted', () => {
		logCook(db, 'r1');
		db.prepare(`DELETE FROM recipes WHERE id = 'r1'`).run();
		expect(db.prepare('SELECT COUNT(*) AS n FROM cook_log').get()).toEqual({ n: 0 });
	});
});
