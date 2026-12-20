/**
 * Friendly "how long ago" for a past timestamp, at day granularity:
 * "today", "yesterday", "5 days ago", "3 weeks ago", "4 months ago", "2 years ago".
 * Pure / client-safe.
 */
export function relativeDay(ts: number, now = Date.now()): string {
	const startOfDay = (t: number) => {
		const d = new Date(t);
		d.setHours(0, 0, 0, 0);
		return d.getTime();
	};
	const days = Math.round((startOfDay(now) - startOfDay(ts)) / 86_400_000);
	if (days <= 0) return 'today';
	if (days === 1) return 'yesterday';
	if (days < 14) return `${days} days ago`;
	if (days < 60) return `${Math.floor(days / 7)} weeks ago`;
	if (days < 365) return `${Math.floor(days / 30)} months ago`;
	const years = Math.floor(days / 365);
	return years === 1 ? 'a year ago' : `${years} years ago`;
}
