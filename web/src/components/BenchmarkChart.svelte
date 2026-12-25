<script lang="ts">
	import { onMount } from 'svelte';
	import uPlot from 'uplot';
	import 'uplot/dist/uPlot.min.css';
	import type { BenchmarkRun, ChartSpec } from '$lib/content/chart.ts';

	let { spec, runs: allRuns }: { spec: ChartSpec; runs: BenchmarkRun[] } =
		$props();

	let host: HTMLDivElement;

	const runs = $derived(
		allRuns.filter(
			({ label, samples }) =>
				samples.length > 0 && !/metal\s*fx/i.test(label)
		)
	);
	// uPlot draws a canvas, so the accessible name must describe the series in words.
	const description = $derived(
		`${spec.title}. ${spec.unit}. ${runs.length} series: ${runs
			.map((run) => run.label)
			.join(', ')}.`
	);

	// The harness samples once per second, so the sample index is the second. Using the index
	// instead of elapsed_seconds keeps both runs on one shared x axis: their elapsed values
	// differ by a few hundred milliseconds and would otherwise produce two disjoint series.
	function chartData(): uPlot.AlignedData {
		const seconds = Math.max(...runs.map(({ samples }) => samples.length));
		const x = Array.from({ length: seconds }, (_, second) => second);
		return [
			x,
			...runs.map(({ samples }) =>
				x.map((second) => samples[second]?.[spec.metric] ?? null)
			)
		];
	}

	const HEIGHT = 320;
	// Below this width the axis titles and the roomy tick spacing cost more plot area than they give.
	const COMPACT_WIDTH = 520;

	function chartOptions(width: number): uPlot.Options {
		const compact = width < COMPACT_WIDTH;
		// uPlot draws labels outside the canvas unless padding or axis size reserves room for them.
		const yAxisSize = compact ? 36 : 50;
		const font = `${compact ? 10 : 12}px system-ui, sans-serif`;
		const styles = getComputedStyle(document.documentElement);
		const token = (name: string) => styles.getPropertyValue(name).trim();
		const axis = {
			font,
			labelFont: `500 ${font}`,
			stroke: token('--color-ink-3'),
			grid: { stroke: token('--color-divider') },
			ticks: { stroke: token('--color-hairline') }
		};
		return {
			width,
			height: HEIGHT,
			// The axis sizes reserve the room for the labels at the bottom and on the left.
			padding: [12, compact ? 8 : 12, 0, 0],
			// One cursor across every chart on the page, so a hover reads all metrics at once.
			// Drag-zoom and live values would capture touch gestures and reflow the legend while the
			// page scrolls, so compact charts keep a static legend and leave vertical swipes to the page.
			cursor: {
				drag: { x: !compact, y: false },
				sync: { key: 'benchmark' }
			},
			legend: { show: true, live: !compact },
			scales: { x: { time: false } },
			series: [
				{ label: 'Seconds' },
				...runs.map(({ label, slot }) => ({
					label,
					stroke: token(`--color-chart-${(slot % 4) + 1}`),
					width: 2,
					points: { show: false },
					value: (_chart: uPlot, value: number | null) =>
						value === null ? '—' : value.toFixed(1)
				}))
			],
			// The unit is already in the chart header, so the compact axes drop their titles.
			axes: [
				{
					...axis,
					label: compact ? undefined : 'Seconds',
					size: compact ? 28 : 50,
					space: compact ? 56 : 80
				},
				{
					...axis,
					label: compact ? undefined : spec.unit,
					size: yAxisSize
				}
			]
		};
	}

	onMount(() => {
		if (runs.length === 0) return;
		const data = chartData();
		let chart = new uPlot(chartOptions(host.clientWidth), data, host);
		new ResizeObserver(() => {
			const width = host.clientWidth;
			if (!width) return;
			// Crossing the breakpoint changes axis options, which uPlot only reads at construction.
			if (width < COMPACT_WIDTH !== chart.width < COMPACT_WIDTH) {
				chart.destroy();
				chart = new uPlot(chartOptions(width), data, host);
			} else chart.setSize({ width, height: HEIGHT });
		}).observe(host);
	});
</script>

<section class="grid grid-cols-[minmax(0,1fr)] gap-3" aria-label={spec.title}>
	<header class="flex flex-wrap items-baseline justify-between gap-x-4">
		<h3 class="m-0 text-base">{spec.title}</h3>
		<p class="m-0 text-xs text-ink-3">{spec.unit}</p>
	</header>
	{#if runs.length === 0}
		<p class="chart-status m-0">No samples in this dataset.</p>
	{:else}
		<div
			class="host min-h-48"
			bind:this={host}
			role="img"
			aria-label={description}
		></div>
	{/if}
	<p class="m-0 text-xs text-ink-2">{spec.caption}</p>
</section>

<style>
	/* uPlot sizes its root to min-content, which lets a long legend overflow the shell. */
	.host :global(.uplot) {
		width: 100%;
		font-family: var(--font-ui);
	}

	.host :global(.u-over) {
		touch-action: pan-y;
	}

	.host :global(.u-legend) {
		color: var(--color-ink);
		font-size: var(--text-xs);
		text-align: left;
	}

	/* The content table rules would box each legend cell; the legend is plain text. */
	.host :global(.u-legend :is(tr, th, td)) {
		border: 0;
		font-weight: 400;
		padding: 0.25rem 0.75rem 0.25rem 0;
	}

	/* Each entry wraps as one unit, so a name never splits from its marker or value. */
	.host :global(.u-legend .u-series) {
		white-space: nowrap;
	}

	/* The x value is on the axis, so its legend entry only costs a line. Only the live legend
	   starts with that row; the compact legend lists every series, so it must keep the first. */
	.host :global(.u-legend.u-live tr:first-child) {
		display: none;
	}

	/* A fixed value width keeps the row from reflowing as the cursor moves. */
	.host :global(.u-legend .u-value) {
		min-width: 5ch;
		color: var(--color-ink);
		font-weight: 500;
		text-align: right;
	}

	.host :global(.u-legend .u-marker) {
		border-radius: 999px;
	}
</style>
