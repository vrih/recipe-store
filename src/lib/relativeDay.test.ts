import { describe, it, expect } from 'vitest';
import { relativeDay } from './relativeDay';

const DAY = 86_400_000;
const now = new Date(2026, 11, 20, 18, 0).getTime();

describe('relativeDay', () => {
	it('says today for earlier the same day', () => {
		expect(relativeDay(new Date(2026, 11, 20, 0, 5).getTime(), now)).toBe('today');
	});
	it('says yesterday across midnight even when under 24h ago', () => {
		expect(relativeDay(new Date(2026, 11, 19, 23, 0).getTime(), now)).toBe('yesterday');
	});
	it('counts days, weeks, months and years', () => {
		expect(relativeDay(now - 5 * DAY, now)).toBe('5 days ago');
		expect(relativeDay(now - 21 * DAY, now)).toBe('3 weeks ago');
		expect(relativeDay(now - 120 * DAY, now)).toBe('4 months ago');
		expect(relativeDay(now - 400 * DAY, now)).toBe('a year ago');
		expect(relativeDay(now - 800 * DAY, now)).toBe('2 years ago');
	});
	it('treats future timestamps as today', () => {
		expect(relativeDay(now + DAY, now)).toBe('today');
	});
});
