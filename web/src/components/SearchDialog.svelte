<script lang="ts">
	import { onMount } from 'svelte';
	import { withBase } from '$lib/urls.ts';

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
	let failures = 0;

	function loadPagefind(): Promise<PagefindModule> {
		// Browsers remember a module that failed to load, so a retry needs a new address.
		const retry = failures ? `?retry=${failures}` : '';
		return (pagefind ??= import(
			/* @vite-ignore */ withBase(`/pagefind/pagefind.js${retry}`)
		));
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
		searchToken++;
		window.clearTimeout(debounce);
	}

	function close() {
		dialog?.close();
	}

	function onInput() {
		window.clearTimeout(debounce);
		debounce = window.setTimeout(() => void search(), 140);
	}

	async function search() {
		const token = ++searchToken;
		const value = query.trim();
		if (!value) {
			results = [];
			state = 'idle';
			return;
		}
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
			pagefind = undefined;
			failures++;
			if (token !== searchToken) return;
			results = [];
			state = 'error';
		}
	}

	function move(direction: 1 | -1) {
		if (!results.length) return;
		selected = (selected + direction + results.length) % results.length;
		resultsList?.children[selected]?.scrollIntoView({ block: 'nearest' });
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
	class="m-auto max-h-[min(80dvh,44rem)] w-[min(44rem,calc(100vw-2rem))] flex-col p-0 open:flex"
	bind:this={dialog}
	aria-labelledby="search-title"
	onclose={reset}
	onclick={(event) => {
		if (event.target === dialog) close();
	}}
>
	<header
		class="flex items-center justify-between gap-4 border-b border-hairline px-5 py-3"
	>
		<h2 class="font-medium" id="search-title">Search documentation</h2>
		<button
			class="capsule"
			type="button"
			aria-label="Close search"
			onclick={close}
		>
			Close
		</button>
	</header>

	<label
		class="flex items-center gap-3 border-b border-hairline px-5 py-4 text-ink-3 has-focus-visible:text-ink"
	>
		<svg
			viewBox="0 0 24 24"
			width="16"
			height="16"
			fill="none"
			stroke="currentColor"
			stroke-width="1.5"
			stroke-linecap="round"
			aria-hidden="true"
		>
			<circle cx="11" cy="11" r="8" />
			<path d="m21 21-4.3-4.3" />
		</svg>
		<span class="sr-only">Search documentation</span>
		<input
			class="min-w-0 flex-1 bg-transparent text-ink outline-none placeholder:text-ink-3"
			bind:this={input}
			bind:value={query}
			type="search"
			placeholder="Try “Wine prefix” or “IN-DLD”"
			autocomplete="off"
			spellcheck="false"
			oninput={onInput}
		/>
		<kbd class="kbd">⌘K</kbd>
	</label>

	<div
		class="min-h-0 overflow-y-auto p-2 text-sm"
		aria-busy={state === 'loading'}
	>
		{#if state === 'idle'}
			<p class="p-3">
				Search page titles, headings, descriptions, and body text.
			</p>
		{:else if state === 'loading'}
			<p class="p-3" role="status">Loading results…</p>
		{:else if state === 'empty'}
			<p class="p-3" role="status">
				No matching pages. Try a shorter phrase or a related term.
			</p>
		{:else if state === 'error'}
			<div class="flex flex-wrap items-center gap-3 p-3">
				<p class="text-warning" role="alert">
					Search is unavailable right now.
				</p>
				<button
					class="capsule"
					type="button"
					onclick={() => {
						input?.focus();
						void search();
					}}
				>
					Try again
				</button>
			</div>
		{:else}
			<p class="px-3 py-2 text-xs text-ink-3" aria-live="polite">
				{results.length} result{results.length === 1 ? '' : 's'}
			</p>
			<ul
				class="grid gap-1"
				bind:this={resultsList}
				aria-label="Search results"
			>
				{#each results as result, index (result.url + result.title)}
					<li>
						<a
							class="grid rounded-control px-3 py-2 aria-[current]:bg-accent-glass"
							href={result.url}
							aria-current={selected === index
								? 'location'
								: undefined}
							onmouseenter={() => (selected = index)}
							onfocus={() => (selected = index)}
							onclick={close}
						>
							<strong class="font-medium">
								{result.title}
							</strong>
							{#if result.section}
								<small class="text-xs text-ink-3">
									{result.section}
								</small>
							{/if}
							<span class="line-clamp-2 text-xs leading-snug">
								{@html result.excerpt}
							</span>
						</a>
					</li>
				{/each}
			</ul>
		{/if}
	</div>

	<footer
		class="flex flex-wrap gap-4 border-t border-hairline px-5 py-3 text-xs text-ink-3"
	>
		<span><kbd class="kbd">↑</kbd> <kbd class="kbd">↓</kbd> move</span>
		<span><kbd class="kbd">Enter</kbd> open</span>
		<span><kbd class="kbd">Esc</kbd> close</span>
	</footer>
</dialog>
