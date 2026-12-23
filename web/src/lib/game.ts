// The single source for Arknights facts on the website. The home page, the
// servers page, and the footer all read this module.

import gameSizes from '../data/game-sizes.json';
import supportCodes from '../../../scripts/config/support-codes.json';

type Publisher = 'Yostar' | 'Gryphline' | 'Hypergryph';

interface Server {
	name: string;
	publisher: Publisher;
	/** The publisher-reported install size. */
	size: string;
}

/** Servers in the order the setup assistant lists them. Japan and Korea
 *  report only a small launcher/update size, so they reuse Global's. */
export const servers: readonly Server[] = [
	{ name: 'Global', publisher: 'Yostar', size: gameSizes.global },
	{ name: 'Japan', publisher: 'Yostar', size: gameSizes.global },
	{ name: 'Korea', publisher: 'Yostar', size: gameSizes.global },
	{
		name: 'Taiwan',
		publisher: 'Gryphline',
		size: gameSizes.taiwan
	},
	{
		name: 'China',
		publisher: 'Hypergryph',
		size: gameSizes.china
	},
	{
		name: 'China (Bilibili)',
		publisher: 'Hypergryph',
		size: gameSizes.chinaBilibili
	}
];

/** Each publisher's contact page, as listed in the Arknights help. */
const publisherSupportUrls: Record<Publisher, string> = {
	Yostar: 'https://account.yo-star.com/contact',
	Gryphline: 'https://www.gryphline.com/en-us/contacts',
	Hypergryph: 'https://user.hypergryph.com/support'
};

export interface PublisherSupport {
	publisher: Publisher;
	/** Server names that publisher runs, joined for display. */
	servers: string;
	url: string;
}

export const publisherSupport: readonly PublisherSupport[] = [
	...Map.groupBy(servers, (server) => server.publisher)
].map(([publisher, group]) => ({
	publisher,
	servers: group.map((server) => server.name).join(', '),
	url: publisherSupportUrls[publisher]
}));

/** The fetched per-server labels collapse to one range for the summary facts. */
function downloadRange(sizes: readonly string[]): string {
	const values = sizes
		.map((value) => Number(/[\d.]+/.exec(value)?.[0]))
		.filter((value) => Number.isFinite(value) && value > 0);
	if (!values.length) throw new Error('No download size to summarize');
	const format = (value: number) =>
		value >= 10 ? value.toFixed(0) : value.toFixed(1);
	const min = Math.min(...values);
	const max = Math.max(...values);
	return min === max
		? `About ${format(min)} GB`
		: `About ${format(min)}–${format(max)} GB`;
}

/** Japan and Korea stay out of the range: Yostar returns an update figure there. */
export const downloadSummary = downloadRange([
	gameSizes.global,
	gameSizes.taiwan,
	gameSizes.china,
	gameSizes.chinaBilibili
]);

/** Keyed by the registry's `domain`; a new domain fails the build until it is named here. */
const supportCodeAreas: Record<string, string> = {
	service: 'Game service',
	network: 'Network',
	installation: 'Game installation',
	files: 'Files and migration',
	runtime: 'Runtime',
	game: 'Game session',
	update: 'Launcher update',
	customization: 'Customization'
};

interface SupportCodePrefix {
	prefix: string;
	area: string;
}

function supportCodePrefixesFrom(
	codes: readonly { code: string; domain: string }[]
): readonly SupportCodePrefix[] {
	const prefixes = new Map<string, SupportCodePrefix>();
	for (const { code, domain } of codes) {
		const prefix = code.split('-')[0] ?? code;
		if (prefixes.has(prefix)) continue;
		const area = supportCodeAreas[domain];
		if (!area) {
			throw new Error(
				`support-codes.json domain "${domain}" (${code}) has no area name in game.ts`
			);
		}
		prefixes.set(prefix, { prefix, area });
	}
	return [...prefixes.values()];
}

export const supportCodePrefixes = supportCodePrefixesFrom(supportCodes.codes);
