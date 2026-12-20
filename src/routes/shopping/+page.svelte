<script lang="ts">
	import { invalidateAll } from '$app/navigation';
	import type { PageData } from './$types';

	let { data }: { data: PageData } = $props();

	let newItem = $state('');
	let expanded = $state<Record<string, boolean>>({});
	/** Optimistic tick state, keyed by group key, until the server catches up. */
	let pending = $state<Record<string, boolean>>({});
	let shareMsg = $state('');

	const isChecked = (g: { key: string; checked: boolean }) => pending[g.key] ?? g.checked;

	async function call(method: string, body: unknown) {
		const res = await fetch('/api/shopping', {
			method,
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify(body)
		});
		if (res.ok) await invalidateAll();
		return res.ok;
	}

	async function toggle(g: PageData['aisles'][number]['groups'][number]) {
		const next = !isChecked(g);
		pending = { ...pending, [g.key]: next };
		await call('PATCH', { ids: g.ids, checked: next });
		const { [g.key]: _, ...rest } = pending;
		pending = rest;
	}

	async function add(e: Event) {
		e.preventDefault();
		if (!newItem.trim()) return;
		if (await call('POST', { text: newItem })) newItem = '';
	}

	const remove = (ids: number[]) => call('DELETE', { ids });
	const removeRecipe = (eid: string) => call('DELETE', { recipeEid: eid });
	const clearTicked = () => call('DELETE', { checked: true });
	async function clearAll() {
		if (confirm('Clear the whole shopping list?')) await call('DELETE', { all: true });
	}

	async function share() {
		shareMsg = '';
		if (!data.text) return;
		try {
			if (navigator.share) {
				await navigator.share({ title: 'Shopping list', text: data.text });
				return;
			}
		} catch (err) {
			if ((err as DOMException)?.name === 'AbortError') return;
		}
		try {
			await navigator.clipboard.writeText(data.text);
			shareMsg = 'Copied to clipboard';
		} catch {
			shareMsg = "Couldn't copy";
		}
		setTimeout(() => (shareMsg = ''), 2500);
	}
</script>

<svelte:head><title>Shopping list — Hearth</title></svelte:head>

<div class="wrap">
	<div class="head">
		<h1>Shopping list</h1>
		{#if data.total > 0}
			<div class="head-actions">
				<button type="button" class="btn" onclick={share}>Share / copy</button>
				{#if data.checked > 0}
					<button type="button" class="btn" onclick={clearTicked}>Clear ticked ({data.checked})</button>
				{/if}
				<button type="button" class="btn ghost" onclick={clearAll}>Clear all</button>
			</div>
		{/if}
	</div>
	{#if shareMsg}<p class="toast" role="status">{shareMsg}</p>{/if}

	<form class="add" onsubmit={add}>
		<input type="text" bind:value={newItem} placeholder="Add an item — kitchen roll, 6 eggs…" aria-label="Add an item" maxlength="200" />
		<button type="submit" class="btn primary" disabled={!newItem.trim()}>Add</button>
	</form>

	{#if data.recipes.length > 0}
		<div class="from">
			<span class="from-label">From</span>
			{#each data.recipes as r (r.eid)}
				<span class="chip">
					<a href="/recipe/{r.eid}">{r.title}</a>
					<button type="button" onclick={() => removeRecipe(r.eid)} aria-label="Remove {r.title}'s ingredients">×</button>
				</span>
			{/each}
		</div>
	{/if}

	{#if data.total === 0}
		<div class="empty">
			<p>Your list is empty.</p>
			<p>Add a recipe's ingredients with <strong>🛒 Add to shopping list</strong> on any recipe, or a whole playlist from its page.</p>
		</div>
	{:else}
		{#each data.aisles as a (a.aisle)}
			<section>
				<h2>{a.aisle}</h2>
				<ul>
					{#each a.groups as g (g.key)}
						{@const done = isChecked(g)}
						<li class:done>
							<div class="row">
								<label class="tick">
									<input type="checkbox" checked={done} onchange={() => toggle(g)} />
									<span class="name">{g.name}</span>
									{#if g.amount}<span class="amount">{g.amount}</span>{/if}
								</label>
								{#if g.lines.length > 1 || g.recipes.length > 0}
									<button
										type="button"
										class="more"
										aria-expanded={!!expanded[g.key]}
										onclick={() => (expanded = { ...expanded, [g.key]: !expanded[g.key] })}
										title="Show the original lines">{g.recipes.length > 0 ? g.recipes.join(', ') : `${g.lines.length} lines`}</button
									>
								{/if}
								<button type="button" class="del" onclick={() => remove(g.ids)} aria-label="Remove {g.name}">×</button>
							</div>
							{#if expanded[g.key]}
								<ul class="lines">
									{#each g.lines as l, i (i)}
										<li>{l.text}{#if l.recipeTitle}<span class="src"> — {l.recipeTitle}</span>{/if}</li>
									{/each}
								</ul>
							{/if}
						</li>
					{/each}
				</ul>
			</section>
		{/each}
	{/if}
</div>

<style>
	.wrap { max-width: 720px; margin: 0 auto; padding-bottom: 3rem; }
	.head { display: flex; align-items: center; justify-content: space-between; gap: 1rem; flex-wrap: wrap; }
	h1 { margin: 0.5rem 0; letter-spacing: -0.02em; }
	.head-actions { display: flex; gap: 0.4rem; flex-wrap: wrap; }
	.btn { font: inherit; font-size: 0.85rem; font-weight: 600; padding: 0.45rem 0.85rem; border: 1px solid #e4dbcc; border-radius: 10px; background: #fff; color: #2b2723; cursor: pointer; }
	.btn:hover { background: #f4e8e0; }
	.btn.ghost { color: #6e665c; }
	.btn.primary { background: #c0644a; border-color: #c0644a; color: #fff; font-weight: 700; }
	.btn.primary:disabled { opacity: 0.5; cursor: default; }
	.toast { margin: 0; color: #4f7a4a; font-weight: 600; font-size: 0.9rem; }
	.add { display: flex; gap: 0.5rem; margin: 1rem 0; }
	.add input { flex: 1; font: inherit; padding: 0.6rem 0.8rem; border: 1px solid #e4dbcc; border-radius: 10px; background: #fff; }
	.from { display: flex; flex-wrap: wrap; gap: 0.4rem; align-items: center; margin-bottom: 0.5rem; }
	.from-label { font-size: 0.8rem; font-weight: 700; text-transform: uppercase; letter-spacing: 0.06em; color: #9a8f81; margin-right: 0.25rem; }
	.chip { display: inline-flex; align-items: center; gap: 0.1rem; background: #fff; border: 1px solid #e4dbcc; border-radius: 99px; padding: 0.2rem 0.25rem 0.2rem 0.75rem; font-size: 0.85rem; font-weight: 600; }
	.chip a { color: #2b2723; text-decoration: none; }
	.chip button { background: none; border: none; color: #9a8f81; font-size: 1rem; cursor: pointer; padding: 0 0.4rem; min-height: unset; }
	.empty { color: #6e665c; background: #fff; border: 1px solid #e9e1d4; border-radius: 14px; padding: 1.25rem 1.5rem; margin-top: 1rem; }
	.empty p { margin: 0.25rem 0; }
	section { margin-top: 1.25rem; }
	h2 { font-size: 0.8rem; font-weight: 800; text-transform: uppercase; letter-spacing: 0.08em; color: #c0644a; margin: 0 0 0.4rem; }
	ul { list-style: none; margin: 0; padding: 0; }
	section > ul { background: #fff; border: 1px solid #e9e1d4; border-radius: 14px; overflow: hidden; }
	section > ul > li { border-top: 1px solid #f1ebe1; }
	section > ul > li:first-child { border-top: none; }
	.row { display: flex; align-items: center; gap: 0.5rem; padding: 0.15rem 0.5rem 0.15rem 0.9rem; }
	.tick { flex: 1; display: flex; align-items: center; gap: 0.75rem; min-height: 48px; cursor: pointer; min-width: 0; }
	.tick input { width: 20px; height: 20px; accent-color: #c0644a; flex-shrink: 0; }
	.name { font-weight: 600; }
	.amount { color: #6e665c; font-size: 0.9rem; white-space: nowrap; }
	li.done .name, li.done .amount { text-decoration: line-through; color: #b8ad9e; }
	.more { background: none; border: none; font: inherit; font-size: 0.78rem; color: #9a8f81; cursor: pointer; max-width: 40%; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; padding: 0.3rem; min-height: unset; }
	.more:hover { color: #2b2723; }
	.del { background: none; border: none; font-size: 1.15rem; color: #c9bfb1; cursor: pointer; padding: 0.3rem 0.5rem; min-height: unset; }
	.del:hover { color: #b3402a; }
	.lines { padding: 0 1rem 0.7rem 3rem; font-size: 0.85rem; color: #6e665c; }
	.lines li { padding: 0.15rem 0; }
	.src { color: #9a8f81; }
</style>
