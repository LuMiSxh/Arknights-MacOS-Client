<script lang="ts">
	import { onMount } from 'svelte';
	import { mount, unmount } from 'svelte';
	import { withBase } from '$lib/urls.js';
	import type { BenchmarkDataset, ChartSpec } from '$lib/content/chart.js';
	import { escapeHtml } from '$lib/content/html.js';

	function hasSrc(value: unknown): value is { src: string } {
		return (
			typeof value === 'object' &&
			value !== null &&
			'src' in value &&
			typeof value.src === 'string'
		);
	}

	function isBenchmarkDataset(value: unknown): value is BenchmarkDataset {
		return (
			typeof value === 'object' &&
			value !== null &&
			'schemaVersion' in value &&
			typeof value.schemaVersion === 'number' &&
			'runs' in value &&
			Array.isArray(value.runs)
		);
	}

	onMount(() => {
		let cancelled = false;
		const instances: Array<{
			instance: ReturnType<typeof mount>;
			element: HTMLElement;
		}> = [];
		const cache = new Map<string, Promise<BenchmarkDataset>>();

		function showError(block: HTMLElement, message: string): void {
			block.innerHTML = `<p class="chart-status chart-error">${escapeHtml(message)}</p>`;
		}

		function parseSpec(source: string): ChartSpec {
			const value: unknown = JSON.parse(source);
			if (!hasSrc(value)) {
				throw new Error('Chart spec needs a src string');
			}
			if (!value.src.startsWith('/') || value.src.startsWith('//')) {
				throw new Error('Chart src must be a site path');
			}
			return value;
		}

		async function load(src: string): Promise<BenchmarkDataset> {
			const url = new URL(withBase(src), window.location.origin).href;
			let promise = cache.get(url);
			if (!promise) {
				promise = fetch(url).then(async (response) => {
					if (!response.ok) {
						throw new Error(
							`Unable to load ${src} (HTTP ${response.status})`
						);
					}
					const value: unknown = await response.json();
					if (!isBenchmarkDataset(value)) {
						throw new Error(`Invalid chart dataset for ${src}`);
					}
					return value;
				});
				cache.set(url, promise);
			}
			return promise;
		}

		async function renderChart(block: HTMLElement): Promise<void> {
			const source = block.querySelector('code')?.textContent?.trim();
			if (!source) return;
			let spec: ChartSpec;
			try {
				spec = parseSpec(source);
			} catch (error) {
				showError(
					block,
					error instanceof Error
						? error.message
						: 'Invalid chart spec'
				);
				return;
			}
			block.innerHTML = '<p class="chart-status">Loading chart…</p>';
			try {
				const [dataset, { default: BenchmarkChart }] =
					await Promise.all([
						load(spec.src),
						import('./BenchmarkChart.svelte')
					]);
				if (cancelled) return;
				const target = document.createElement('div');
				target.className = 'benchmark-chart-mount';
				block.replaceChildren(target);
				const instance = mount(BenchmarkChart, {
					target,
					props: { spec, dataset }
				});
				instances.push({ instance, element: block });
			} catch (error) {
				if (cancelled) return;
				showError(
					block,
					error instanceof Error
						? error.message
						: 'Unable to load chart'
				);
			}
		}

		// uPlot and the chart code load only when a chart nears the viewport,
		// so pages with charts below the fold stay idle on first paint.
		const observer = new IntersectionObserver(
			(entries) => {
				for (const entry of entries) {
					if (!entry.isIntersecting) continue;
					observer.unobserve(entry.target);
					if (entry.target instanceof HTMLElement)
						void renderChart(entry.target);
				}
			},
			{ rootMargin: '400px 0px' }
		);
		for (const block of document.querySelectorAll<HTMLElement>(
			'.chart-shell[data-chart]'
		)) {
			observer.observe(block);
		}

		return () => {
			cancelled = true;
			observer.disconnect();
			for (const { instance } of instances) unmount(instance);
		};
	});
</script>
