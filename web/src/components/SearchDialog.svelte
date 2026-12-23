<script lang="ts">
	import { onMount } from 'svelte';
	import { scrollDeltaFor } from '$lib/scroll.js';

	interface PagefindResultData {
		url: string;
		excerpt: string;
		meta: { title?: string };
		sub_results?: Array<{
			url: string;
			title: string;
			excerpt: string;
		}>;
	}

	interface PagefindModule {
		search: (query: string) => Promise<{
			results: Array<{ data: () => Promise<PagefindResultData> }>;
		}>;
	}

	interface Result {
		url: string;
		title: string;
		excerpt: string;
		section?: string;
	}

	let dialog = $state<HTMLDialogElement>();
	let input = $state<HTMLInputElement>();
	let resultsList = $state<HTMLUListElement>();
	let query = $state('');
	let results = $state<Result[]>([]);
	let selected = $state(0);
	let state = $state<'idle' | 'loading' | 'ready' | 'empty' | 'error'>(
		'idle'
	);
	let searchToken = 0;
	let debounce: number | undefined;
	let pagefind: Promise<PagefindModule> | undefined;

	function loadPagefind(): Promise<PagefindModule> {
		if (!pagefind) {
			const base = import.meta.env.BASE_URL || '/';
			const url = `${base.replace(/\/+$/, '')}/pagefind/pagefind.js`;
			pagefind = import(
				/* @vite-ignore */ url
			) as Promise<PagefindModule>;
		}
		return pagefind;
	}

	function open() {
		if (!dialog) return;
		if (!dialog.open) dialog.showModal();
		reset();
		requestAnimationFrame(() => input?.focus());
	}

	function reset() {
		query = '';
		results = [];
		selected = 0;
		state = 'idle';
		window.clearTimeout(debounce);
	}

	function close() {
		dialog?.close();
	}

	function onInput(event: Event) {
		query = (event.target as HTMLInputElement).value;
		window.clearTimeout(debounce);
		debounce = window.setTimeout(() => void search(), 140);
	}

	async function search() {
		const value = query.trim();
		if (!value) {
			results = [];
			state = 'idle';
			return;
		}
		const token = ++searchToken;
		state = 'loading';
		try {
			const module = await loadPagefind();
			const response = await module.search(value);
			const pages = await Promise.all(
				response.results.slice(0, 6).map((result) => result.data())
			);
			if (token !== searchToken) return;
			const next: Result[] = [];
			for (const page of pages) {
				next.push({
					url: page.url,
					title: page.meta.title ?? page.url,
					excerpt: page.excerpt
				});
				for (const section of (page.sub_results ?? []).slice(0, 2)) {
					if (section.url === page.url) continue;
					next.push({
						url: section.url,
						title: section.title,
						section: page.meta.title,
						excerpt: section.excerpt
					});
					if (next.length >= 10) break;
				}
				if (next.length >= 10) break;
			}
			results = next;
			selected = 0;
			state = results.length ? 'ready' : 'empty';
		} catch {
			if (token !== searchToken) return;
			results = [];
			state = 'error';
		}
	}

	function move(direction: 1 | -1) {
		if (!results.length) return;
		selected = (selected + direction + results.length) % results.length;
		const item = resultsList?.children[selected];
		if (!resultsList || !(item instanceof HTMLElement)) return;
		const delta = scrollDeltaFor(
			resultsList.getBoundingClientRect(),
			item.getBoundingClientRect()
		);
		if (delta) resultsList.scrollBy({ top: delta, behavior: 'auto' });
	}

	function activate() {
		const result = results[selected];
		if (!result) return;
		close();
		window.location.href = result.url;
	}

	function onKeydown(event: KeyboardEvent) {
		const key = event.key.toLowerCase();
		if (dialog?.open && key === 'escape') {
			event.preventDefault();
			close();
			return;
		}
		if ((event.metaKey || event.ctrlKey) && key === 'k') {
			event.preventDefault();
			if (dialog?.open) close();
			else open();
			return;
		}
		if (!dialog?.open) return;
		if (key === 'arrowdown') {
			event.preventDefault();
			move(1);
		} else if (key === 'arrowup') {
			event.preventDefault();
			move(-1);
		} else if (key === 'enter') {
			const target = event.target;
			if (
				target instanceof HTMLButtonElement ||
				target instanceof HTMLAnchorElement
			)
				return;
			event.preventDefault();
			activate();
		}
	}

	onMount(() => {
		const onDocumentClick = (event: MouseEvent) => {
			if (!(event.target instanceof Element)) return;
			const trigger =
				event.target.closest<HTMLElement>('[data-open-search]');
			if (!trigger) return;
			event.preventDefault();
			trigger
				.closest<HTMLDetailsElement>('details.menu')
				?.removeAttribute('open');
			open();
		};
		document.addEventListener('click', onDocumentClick);
		document.addEventListener('keydown', onKeydown);
		return () => {
			document.removeEventListener('click', onDocumentClick);
			document.removeEventListener('keydown', onKeydown);
			window.clearTimeout(debounce);
		};
	});
</script>

<dialog
	class="search-dialog"
	bind:this={dialog}
	aria-labelledby="search-title"
	onclose={reset}
	onclick={(event) => {
		if (event.target === dialog) close();
	}}
>
	<div class="search-panel">
		<header class="search-header">
			<h2 id="search-title">Search documentation</h2>
			<button
				class="search-close"
				type="button"
				aria-label="Close search"
				onclick={close}
			>
				Close
			</button>
		</header>

		<label class="search-field">
			<svg viewBox="0 0 20 20" width="16" height="16" aria-hidden="true">
				<circle
					cx="8.5"
					cy="8.5"
					r="5.5"
					fill="none"
					stroke="currentColor"
					stroke-width="1.8"
				/>
				<path
					d="m13 13 4 4"
					stroke="currentColor"
					stroke-width="1.8"
					stroke-linecap="round"
				/>
			</svg>
			<span class="sr-only">Search documentation</span>
			<input
				bind:this={input}
				bind:value={query}
				type="search"
				placeholder="Try “Wine prefix” or “IN-DLD”"
				autocomplete="off"
				spellcheck="false"
				oninput={onInput}
			/>
			<kbd>⌘K</kbd>
		</label>

		<div class="search-results-wrap" aria-busy={state === 'loading'}>
			{#if state === 'idle'}
				<p class="search-hint">
					Search page titles, headings, descriptions, and body text.
				</p>
			{:else if state === 'loading'}
				<p class="search-hint" role="status">Loading results…</p>
			{:else if state === 'empty'}
				<p class="search-hint" role="status">
					No matching pages. Try a shorter phrase or a related term.
				</p>
			{:else if state === 'error'}
				<p class="search-hint search-error" role="alert">
					Search is unavailable right now. Try again.
				</p>
			{:else}
				<p class="search-count" aria-live="polite">
					{results.length} result{results.length === 1 ? '' : 's'}
				</p>
				<ul
					class="search-results"
					bind:this={resultsList}
					aria-label="Search results"
				>
					{#each results as result, index (result.url + result.title)}
						<li>
							<a
								id={`search-result-${index}`}
								href={result.url}
								data-selected={selected === index
									? 'true'
									: undefined}
								aria-current={selected === index
									? 'location'
									: undefined}
								onmouseenter={() => (selected = index)}
								onfocus={() => (selected = index)}
								onclick={close}
							>
								<strong>{result.title}</strong>
								{#if result.section}
									<small>{result.section}</small>
								{/if}
								<span class="search-excerpt">
									{@html result.excerpt}
								</span>
							</a>
						</li>
					{/each}
				</ul>
			{/if}
		</div>

		<footer class="search-footer">
			<span><kbd>↑</kbd><kbd>↓</kbd> move</span>
			<span><kbd>Enter</kbd> open</span>
			<span><kbd>Esc</kbd> close</span>
		</footer>
	</div>
</dialog>

<style>
	.search-dialog {
		width: min(44rem, calc(100vw - 2rem));
		max-height: min(80dvh, 44rem);
		margin: auto;
		border: 1px solid var(--color-stroke);
		border-radius: var(--radius-panel);
		background: var(--color-sheet-solid);
		padding: 0;
		color: var(--color-ink);
		box-shadow: 0 28px 80px rgb(0 0 0 / 0.7);
	}

	.search-dialog::backdrop {
		background: rgb(0 0 0 / 0.68);
		-webkit-backdrop-filter: blur(4px);
		backdrop-filter: blur(4px);
	}

	.search-panel {
		display: grid;
		max-height: inherit;
		grid-template-rows: auto auto minmax(0, 1fr) auto;
	}

	.search-header {
		display: flex;
		align-items: center;
		justify-content: space-between;
		gap: 1rem;
		border-bottom: 1px solid var(--color-hairline);
		padding: 1rem 1.25rem 0.75rem;
	}

	.search-header h2 {
		margin: 0;
		font-family: var(--font-display);
		font-size: 1rem;
		font-weight: 500;
	}

	.search-close {
		border: 1px solid var(--color-stroke);
		border-radius: 999px;
		background: var(--color-control);
		padding: 0.35rem 0.8rem;
		color: var(--color-ink-2);
		cursor: pointer;
		font: inherit;
		font-size: 0.75rem;
	}

	.search-close:hover {
		background: var(--color-control-hover);
		color: var(--color-ink);
	}

	.search-field {
		display: flex;
		align-items: center;
		gap: 0.6rem;
		border-bottom: 1px solid var(--color-hairline);
		padding: 0.75rem 1.25rem;
		color: var(--color-ink-3);
	}

	.search-field input {
		flex: 1;
		min-width: 0;
		border: 0;
		background: transparent;
		padding: 0.25rem 0;
		color: var(--color-ink);
		font: inherit;
		font-size: 1rem;
		outline: none;
	}

	.search-field input::placeholder {
		color: var(--color-ink-3);
	}

	.search-field kbd,
	.search-footer kbd {
		border: 1px solid var(--color-hairline);
		border-radius: 5px;
		background: var(--color-sheet);
		padding: 0.05rem 0.3rem;
		color: var(--color-ink-3);
		font-family: var(--font-mono);
		font-size: 0.65rem;
	}

	.search-results-wrap {
		overflow-y: auto;
		padding: 0.5rem 0.5rem 0.75rem;
	}

	.search-hint,
	.search-count {
		margin: 0;
		padding: 0.75rem;
		color: var(--color-ink-3);
		font-size: 0.85rem;
	}

	.search-count {
		font-family: var(--font-mono);
		font-size: 0.7rem;
	}

	.search-error {
		color: var(--color-warning);
	}

	.search-results {
		display: grid;
		gap: 0.15rem;
		margin: 0;
		padding: 0;
		list-style: none;
	}

	.search-results a {
		display: grid;
		gap: 0.1rem;
		border: 1px solid transparent;
		border-radius: var(--radius-control);
		padding: 0.55rem 0.75rem;
		color: var(--color-ink);
		text-decoration: none;
	}

	.search-results a:hover,
	.search-results a[data-selected='true'] {
		border-color: var(--color-accent-stroke);
		background: var(--color-accent-glass);
	}

	.search-results strong {
		font-size: 0.9rem;
		font-weight: 500;
	}

	.search-results small {
		color: var(--color-ink-3);
		font-size: 0.72rem;
	}

	.search-excerpt {
		overflow: hidden;
		color: var(--color-ink-2);
		font-size: 0.75rem;
		line-height: 1.45;
		display: -webkit-box;
		-webkit-box-orient: vertical;
		-webkit-line-clamp: 2;
	}

	.search-excerpt :global(mark) {
		background: color-mix(in srgb, var(--color-accent) 35%, transparent);
		color: var(--color-ink);
	}

	.search-footer {
		display: flex;
		flex-wrap: wrap;
		gap: 1rem;
		border-top: 1px solid var(--color-hairline);
		padding: 0.6rem 1.25rem;
		color: var(--color-ink-3);
		font-size: 0.68rem;
	}
</style>
