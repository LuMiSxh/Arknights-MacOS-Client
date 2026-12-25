// Draws the charts of fenced `chart` blocks. The chart code and its data load when
// a chart comes near the viewport, so the page stays idle on first paint.

import { mount } from 'svelte';

import type { BenchmarkRun, ChartSpec } from '$lib/content/chart.ts';
import { withBase } from '$lib/urls.ts';

const datasets = new Map<string, Promise<{ runs: BenchmarkRun[] }>>();

function loadDataset(src: string): Promise<{ runs: BenchmarkRun[] }> {
	let dataset = datasets.get(src);
	if (!dataset) {
		dataset = fetch(withBase(src)).then((response) => {
			if (!response.ok)
				throw new Error(`${src} returned HTTP ${response.status}`);
			return response.json();
		});
		datasets.set(src, dataset);
	}
	return dataset;
}

async function renderChart(block: HTMLElement): Promise<void> {
	// The build validates every spec before it writes the attribute.
	const spec: ChartSpec = JSON.parse(block.dataset.chart ?? '');
	try {
		const [{ runs }, { default: BenchmarkChart }] = await Promise.all([
			loadDataset(spec.src),
			import('../components/BenchmarkChart.svelte')
		]);
		block.replaceChildren();
		mount(BenchmarkChart, { target: block, props: { spec, runs } });
	} catch (error) {
		console.error(error);
		const message = block.querySelector('.chart-status');
		message?.classList.add('chart-error');
		if (message) message.textContent = 'Unable to load the chart';
	}
}

const observer = new IntersectionObserver(
	(entries) => {
		for (const { isIntersecting, target } of entries) {
			if (!isIntersecting || !(target instanceof HTMLElement)) continue;
			observer.unobserve(target);
			void renderChart(target);
		}
	},
	{ rootMargin: '400px 0px' }
);
for (const block of document.querySelectorAll('[data-chart]')) {
	const status = block.querySelector('.chart-status');
	if (status) status.textContent = 'Loading chart…';
	observer.observe(block);
}
