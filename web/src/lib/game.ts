// The single source for Arknights facts on the website. The home page and the
// servers page read this module.

import gameSizes from '../data/game-sizes.json';

interface Server {
	name: string;
	/** Gigabytes that the launcher downloads, from the publisher's file list. */
	download: number;
	/** Gigabytes that the game downloads itself after the first start. No publisher
	 *  lists them. Global and China (Bilibili) are measured: the files of an install
	 *  on 2026-12-24 that are not in the publisher's list. Japan and Korea take the
	 *  value of Global, and China the value of China (Bilibili), because their lists
	 *  are nearly the same. Taiwan takes the share of China (Bilibili). */
	inGameDownload: number;
	/** Before the first start, the launcher asks the player to confirm the risk. */
	usesAceAntiCheat?: true;
}

interface Publisher {
	name: string;
	/** The contact page, as listed in the Arknights help. */
	supportUrl: string;
	servers: readonly Server[];
}

/** Publishers and servers in the order the setup assistant lists them. */
export const publishers: readonly Publisher[] = [
	{
		name: 'Yostar',
		supportUrl: 'https://account.yo-star.com/contact',
		servers: [
			{
				name: 'Global',
				download: gameSizes.global,
				inGameDownload: 23.3
			},
			{
				name: 'Japan',
				download: gameSizes.japan,
				inGameDownload: 23.3
			},
			{
				name: 'Korea',
				download: gameSizes.korea,
				inGameDownload: 23.3
			}
		]
	},
	{
		name: 'Gryphline',
		supportUrl: 'https://www.gryphline.com/en-us/contacts',
		servers: [
			{
				name: 'Taiwan',
				download: gameSizes.taiwan,
				inGameDownload: 2.1,
				usesAceAntiCheat: true
			}
		]
	},
	{
		name: 'Hypergryph',
		supportUrl: 'https://user.hypergryph.com/support',
		servers: [
			{
				name: 'China',
				download: gameSizes.china,
				inGameDownload: 2.4,
				usesAceAntiCheat: true
			},
			{
				name: 'China (Bilibili)',
				download: gameSizes.chinaBilibili,
				inGameDownload: 2.4,
				usesAceAntiCheat: true
			}
		]
	}
];

/** The disk space of the installed game in gigabytes. */
export function totalOnDisk(server: Server): number {
	return server.download + server.inGameDownload;
}

export function formatGigabytes(value: number): string {
	return `${value.toFixed(value < 10 ? 1 : 0)} GB`;
}

const totals = publishers.flatMap((publisher) =>
	publisher.servers.map(totalOnDisk)
);

/** The totals as one range for the requirements on the home page. */
export const diskSpaceSummary = `About ${Math.min(...totals).toFixed(0)}–${formatGigabytes(Math.max(...totals))}`;
