// The single source for game facts on the website. Home, /games/, and the
// support sections all read this module. A new fact is one row in one file.
//
// Gating: an entry with `enabled: false` renders nothing, so the site can
// ship before a game is reachable. The public site never documents a
// feature players cannot use. Endfield is enabled in this draft; flip it
// if the redesign deploys before Endfield canary opens.

import gameSizes from '../data/game-sizes.json';
import supportCodes from '../../../scripts/config/support-codes.json';

/** The fetched per-server labels collapse to one range for the summary facts. */
function downloadRange(sizes: Record<string, string>): string {
	const values = Object.values(sizes)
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

// Yostar's Japan and Korea configs return a partial/update figure rather than
// the full install size, so they stay unreported instead of widening the range.
const arknightsDownload = downloadRange({
	global: gameSizes.arknights.global,
	taiwan: gameSizes.arknights.taiwan,
	china: gameSizes.arknights.china,
	chinaBilibili: gameSizes.arknights.chinaBilibili
});

const endfieldDownload = downloadRange(gameSizes.endfield);

type GameStatus = 'stable' | 'canary';

type Publisher = 'Yostar' | 'Gryphline' | 'Hypergryph';

interface GameServer {
	name: string;
	publisher: Publisher;
	/** The publisher-reported install or download size, when known. */
	size?: string;
}

interface GameLink {
	label: string;
	href: string;
}

interface GameCallout {
	title: string;
	text: string;
}

interface GameData {
	slug: 'arknights' | 'endfield';
	name: string;
	/** The name once the full one has appeared on the page. */
	shortName: string;
	status: GameStatus;
	statusNote?: string;
	enabled: boolean;
	/** The game's help index. Rendered only when the page exists. */
	helpHref?: string;
	about: string;
	callout?: GameCallout;
	servers: readonly GameServer[];
	/** Intro of the publisher support section. */
	supportIntro: string;
	macos: string;
	macosNote?: string;
	minMac: string;
	minMacNote?: string;
	memory: string;
	download: string;
	downloadNote?: string;
	sizeFootnotes?: readonly string[];
	settings: string;
	links: readonly GameLink[];
}

const statusLabels: Record<GameStatus, string> = {
	stable: 'Stable',
	canary: 'Canary'
};

/** The status word shown to players. */
export function statusLabel(game: GameData): string {
	return statusLabels[game.status];
}

/** Each publisher's contact page, as listed in the Arknights help. */
export const publisherSupportUrls: Record<Publisher, string> = {
	Yostar: 'https://account.yo-star.com/contact',
	Gryphline: 'https://www.gryphline.com/en-us/contacts',
	Hypergryph: 'https://user.hypergryph.com/support'
};

const games: readonly GameData[] = [
	{
		slug: 'arknights',
		name: 'Arknights',
		shortName: 'Arknights',
		status: 'stable',
		enabled: true,
		helpHref: '/help/ak/',
		about: 'Arknights runs the official PC client. Each server has its own publisher, game files, and settings, and each server’s install is kept separate.',
		supportIntro:
			'The publisher of your server handles accounts, payments, game servers, and in-game data.',
		servers: [
			{
				name: 'Global',
				publisher: 'Yostar',
				size: gameSizes.arknights.global
			},
			// Japan and Korea report only a small launcher/update size, so reuse Global's size.
			{
				name: 'Japan',
				publisher: 'Yostar',
				size: gameSizes.arknights.global
			},
			{
				name: 'Korea',
				publisher: 'Yostar',
				size: gameSizes.arknights.global
			},
			{
				name: 'Taiwan',
				publisher: 'Gryphline',
				size: gameSizes.arknights.taiwan
			},
			{
				name: 'China',
				publisher: 'Hypergryph',
				size: gameSizes.arknights.china
			},
			{
				name: 'China (Bilibili)',
				publisher: 'Hypergryph',
				size: gameSizes.arknights.chinaBilibili
			}
		],
		macos: '15 or later',
		macosNote: 'Runtime depends on the macOS version',
		minMac: 'M1 or later',
		minMacNote: 'or MacBook Neo (A18 Pro)',
		memory: '8 GB or more',
		download: arknightsDownload,
		downloadNote: 'base game (+1–15 GB in-game resources)',
		sizeFootnotes: [
			'Base game sizes reported by the publisher (Japan and Korea reuse Global’s size).',
			'In-game additional resources add around 1–15 GB.'
		],
		settings:
			'Display, Battery Saver, daily reset reminder, artwork presets',
		links: [
			{ label: 'Install and set up', href: '/help/ak/installation/' },
			{ label: 'Display and performance', href: '/help/ak/display/' },
			{
				label: 'Daily reset reminder',
				href: '/help/ak/daily-reset-reminder/'
			},
			{ label: 'Troubleshooting', href: '/help/ak/troubleshooting/' }
		]
	},
	{
		slug: 'endfield',
		name: 'Arknights: Endfield',
		shortName: 'Endfield',
		status: 'canary',
		statusNote: 'Stable planned after 1.1.0',
		enabled: true,
		helpHref: '/help/ef/',
		about: 'Endfield runs on the ARM64 runtime. Its files and settings are stored separately from Arknights.',
		callout: {
			title: 'Canary only',
			text: 'Endfield requires the Canary update channel and the ARM64 runtime, so macOS 26.5 or later. Choose the channel under Settings → Updates.'
		},
		supportIntro:
			'The publisher of your server handles accounts, payments, game servers, and in-game data.',
		servers: [
			{
				name: 'Global',
				publisher: 'Gryphline',
				size: gameSizes.endfield.global
			},
			{
				name: 'China',
				publisher: 'Hypergryph',
				size: gameSizes.endfield.china
			},
			{
				name: 'China (Bilibili)',
				publisher: 'Hypergryph',
				size: gameSizes.endfield.chinaBilibili
			}
		],
		macos: '26.5 or later',
		macosNote: 'ARM64 runtime only',
		minMac: 'M1 or later',
		memory: '16 GB or more',
		download: endfieldDownload,
		downloadNote: 'base game (+5–25 GB in-game resources)',
		sizeFootnotes: [
			'Base game sizes reported by the publisher.',
			'In-game additional resources add around 5–25 GB.'
		],
		settings:
			'Background video on the home screen, import of an existing install',
		links: [
			{ label: 'Install and set up', href: '/help/ef/installation/' },
			{ label: 'Display and performance', href: '/help/ef/display/' },
			{
				label: 'Daily reset reminder',
				href: '/help/ef/daily-reset-reminder/'
			},
			{ label: 'Troubleshooting', href: '/help/ef/troubleshooting/' }
		]
	}
];

export function enabledGames(): readonly GameData[] {
	return games.filter((game) => game.enabled);
}

/** Support code prefixes and the area each one names. The games column says
 *  which game can produce the code. */
interface SupportCodePrefix {
	prefix: string;
	area: string;
	games: string;
}

/** Keyed by the registry's `domain`; a new domain fails the build until it is named here. */
const supportCodeAreas: Record<
	string,
	Pick<SupportCodePrefix, 'area' | 'games'>
> = {
	service: { area: 'Game service', games: 'Both' },
	network: { area: 'Network', games: 'Both' },
	installation: { area: 'Game installation', games: 'Arknights' },
	files: { area: 'Files and migration', games: 'Both' },
	runtime: { area: 'Runtime', games: 'Both' },
	game: { area: 'Game session', games: 'Arknights' },
	update: { area: 'Launcher update', games: 'Both' },
	customization: { area: 'Customization', games: 'Both' }
};

function supportCodePrefixesFrom(
	codes: readonly { code: string; domain: string }[]
): readonly SupportCodePrefix[] {
	const prefixes = new Map<string, SupportCodePrefix>();
	for (const { code, domain } of codes) {
		const prefix = code.split('-')[0] ?? code;
		if (prefixes.has(prefix)) continue;
		const named = supportCodeAreas[domain];
		if (!named) {
			throw new Error(
				`support-codes.json domain "${domain}" (${code}) has no area name in games.ts`
			);
		}
		prefixes.set(prefix, { prefix, ...named });
	}
	return [...prefixes.values()];
}

export const supportCodePrefixes = supportCodePrefixesFrom(supportCodes.codes);
