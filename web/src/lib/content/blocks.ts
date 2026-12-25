import { contactFormUrl } from '../site.ts';
import { CHART_METRICS, type ChartSpec } from './chart.ts';
import { ContentError, parseMapping, requiredText } from './frontmatter.ts';

export function escapeHtml(value: string): string {
	return value
		.replaceAll('&', '&amp;')
		.replaceAll('<', '&lt;')
		.replaceAll('>', '&gt;')
		.replaceAll('"', '&quot;')
		.replaceAll("'", '&#39;');
}

/** A fenced `contact` block: a short text and the button to the contact form. */
export function renderContact(source: string, text: string): string {
	const values = parseMapping(source, 'contact', text, ['title', 'text']);
	const field = (key: string) =>
		escapeHtml(requiredText(source, 'contact', values, key));
	return `<aside><p class="font-medium">${field('title')}</p><p>${field('text')}</p><a class="capsule capsule-accent" href="${contactFormUrl}" target="_blank" rel="noopener noreferrer">Contact me</a></aside>`;
}

/** A fenced `chart` block: a placeholder that `enhancers/charts.ts` turns into a chart. */
export function renderChart(source: string, text: string): string {
	const keys = ['src', 'metric', 'title', 'unit', 'caption'];
	const values = parseMapping(source, 'chart', text, keys);
	const field = (key: string) => requiredText(source, 'chart', values, key);
	const metric = CHART_METRICS.find((name) => name === values.metric);
	if (!metric)
		throw new ContentError(
			source,
			`chart.metric must be one of: ${CHART_METRICS.join(', ')}`
		);
	const src = field('src');
	if (!/^\/(?!\/)/.test(src))
		throw new ContentError(source, 'chart.src must be a site path');
	const spec: ChartSpec = {
		src,
		metric,
		title: field('title'),
		unit: field('unit'),
		caption: field('caption')
	};
	return `<div class="chart-shell" data-chart="${escapeHtml(JSON.stringify(spec))}"><p class="chart-status"><noscript>Turn on JavaScript to see this chart.</noscript></p></div>`;
}
