/** The metrics that `scripts/benchmark.py export` writes for every sample. */
export const CHART_METRICS = [
	'cpu_percent',
	'system_cpu_percent',
	'background_cpu_percent',
	'background_process_count',
	'resident_mib',
	'gpu_device_percent',
	'gpu_renderer_percent',
	'gpu_tiler_percent',
	'free_mib',
	'wired_mib',
	'compressed_mib'
] as const;

export type ChartMetric = (typeof CHART_METRICS)[number];

export interface ChartSpec {
	/** Site path of the dataset below `public/`. */
	src: string;
	metric: ChartMetric;
	title: string;
	unit: string;
	caption: string;
}

export interface BenchmarkRun {
	label: string;
	/** Palette slot from the export, so a run keeps its color when a chart shows a subset. */
	slot: number;
	samples: Partial<Record<ChartMetric, number | null>>[];
}
