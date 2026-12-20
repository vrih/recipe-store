<script lang="ts">
	/**
	 * Modal for recording that a recipe was cooked: date, optional 1–5 stars,
	 * optional note. Logging also ends the recipe's cook session server-side.
	 */
	let {
		eid,
		title = '',
		open = $bindable(false),
		showDate = true,
		onlogged
	}: {
		eid: string;
		title?: string;
		open?: boolean;
		showDate?: boolean;
		onlogged?: () => void | Promise<void>;
	} = $props();

	let dialog: HTMLDialogElement;
	let rating = $state<number | null>(null);
	let note = $state('');
	let date = $state('');
	let saving = $state(false);
	let failed = $state(false);

	function today(): string {
		const d = new Date();
		const pad = (n: number) => String(n).padStart(2, '0');
		return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
	}

	$effect(() => {
		if (open && !dialog.open) {
			rating = null;
			note = '';
			date = today();
			failed = false;
			dialog.showModal();
		} else if (!open && dialog.open) {
			dialog.close();
		}
	});

	/** Epoch ms for the chosen day: now if it's today, otherwise midday that day. */
	function cookedAt(): number | undefined {
		if (!showDate || !date || date === today()) return undefined;
		const [y, m, d] = date.split('-').map(Number);
		return new Date(y, m - 1, d, 12).getTime();
	}

	async function save(e: Event) {
		e.preventDefault();
		saving = true;
		failed = false;
		try {
			const res = await fetch(`/api/recipes/${eid}/cooks`, {
				method: 'POST',
				headers: { 'Content-Type': 'application/json' },
				body: JSON.stringify({ rating, note, cookedAt: cookedAt() })
			});
			if (!res.ok) throw new Error(String(res.status));
			open = false;
			await onlogged?.();
		} catch {
			failed = true;
		} finally {
			saving = false;
		}
	}
</script>

<dialog bind:this={dialog} onclose={() => (open = false)} aria-labelledby="log-cook-title">
	<form onsubmit={save}>
		<h2 id="log-cook-title">How did it go?</h2>
		{#if title}<p class="sub">{title}</p>{/if}

		{#if showDate}
			<label class="field">
				<span>Cooked on</span>
				<input type="date" bind:value={date} max={today()} required />
			</label>
		{/if}

		<div class="field">
			<span>Rating <em>(optional)</em></span>
			<div class="stars" role="radiogroup" aria-label="Rating">
				{#each [1, 2, 3, 4, 5] as n (n)}
					<button
						type="button"
						role="radio"
						aria-checked={rating === n}
						aria-label="{n} star{n > 1 ? 's' : ''}"
						class:on={rating !== null && n <= rating}
						onclick={() => (rating = rating === n ? null : n)}>★</button
					>
				{/each}
			</div>
		</div>

		<label class="field">
			<span>Note <em>(optional)</em></span>
			<textarea bind:value={note} rows="3" maxlength="2000" placeholder="Too salty — halve the soy next time"></textarea>
		</label>

		{#if failed}<p class="err">Couldn't save — try again.</p>{/if}

		<div class="actions">
			<button type="button" class="ghost" onclick={() => (open = false)}>Cancel</button>
			<button type="submit" class="primary" disabled={saving}>{saving ? 'Saving…' : 'Save'}</button>
		</div>
	</form>
</dialog>

<style>
	dialog {
		border: none;
		border-radius: 18px;
		padding: 1.5rem;
		width: min(420px, calc(100vw - 2rem));
		background: #fff;
		color: #2b2723;
		box-shadow: 0 20px 60px rgba(43, 39, 35, 0.25);
	}
	dialog::backdrop {
		background: rgba(43, 39, 35, 0.4);
	}
	h2 {
		margin: 0;
		font-size: 1.25rem;
		letter-spacing: -0.02em;
	}
	.sub {
		margin: 0.25rem 0 0;
		color: #6e665c;
		font-size: 0.9rem;
	}
	.field {
		display: flex;
		flex-direction: column;
		gap: 0.35rem;
		margin-top: 1rem;
		font-size: 0.85rem;
		font-weight: 700;
		color: #6e665c;
	}
	em {
		font-style: normal;
		font-weight: 500;
		color: #9a8f81;
	}
	input,
	textarea {
		font: inherit;
		font-weight: 500;
		font-size: 0.95rem;
		color: #2b2723;
		padding: 0.55rem 0.7rem;
		border: 1px solid #e4dbcc;
		border-radius: 10px;
		background: #fdfbf7;
	}
	textarea {
		resize: vertical;
	}
	.stars {
		display: flex;
		gap: 0.15rem;
	}
	.stars button {
		font-size: 1.7rem;
		line-height: 1;
		background: none;
		border: none;
		padding: 0.15rem;
		min-height: 44px;
		min-width: 40px;
		cursor: pointer;
		color: #e4dbcc;
	}
	.stars button.on {
		color: #d99a2b;
	}
	.err {
		color: #b3402a;
		font-size: 0.85rem;
		margin: 0.75rem 0 0;
	}
	.actions {
		display: flex;
		justify-content: flex-end;
		gap: 0.5rem;
		margin-top: 1.25rem;
	}
	.actions button {
		font: inherit;
		font-weight: 700;
		font-size: 0.9rem;
		padding: 0.6rem 1.1rem;
		border-radius: 10px;
		cursor: pointer;
	}
	.ghost {
		background: #fff;
		border: 1px solid #e4dbcc;
		color: #2b2723;
	}
	.primary {
		background: #c0644a;
		border: 1px solid #c0644a;
		color: #fff;
	}
	.primary:disabled {
		opacity: 0.6;
	}
</style>
