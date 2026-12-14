import { getContent } from './loader/index.js';
import type { SiteRoute } from './types.js';

export interface PublicPage {
	route: SiteRoute;
	title: string;
	/** The label printed on the preview card. */
	section: string;
	/** ISO date of the last real change, when the source records one. */
	lastmod?: string;
}

const sections: Readonly<Record<string, string>> = {
	help: 'Help',
	games: 'Games',
	changelog: 'Changelog',
	blog: 'Blog',
	installation: 'Installation',
	performance: 'Performance'
};

function sectionFor(route: SiteRoute): string {
	return sections[route.split('/')[1] ?? ''] ?? 'Project';
}

/**
 * Every page that belongs in the sitemap: all content nodes (hidden ones stay
 * reachable and indexed, as on the old site), the blog index, and the
 * hand-written pages. Redirect pages and the 404 page are not content nodes,
 * so they never appear here.
 */
export function publicPages(): readonly PublicPage[] {
	const { byRoute, blog, release } = getContent();
	const dates = new Map<string, string>(
		blog.map((post) => [post.route, post.date])
	);
	if (release) dates.set('/changelog/', release.date);

	const contentPages = [...byRoute.values()].map((node): PublicPage => ({
		route: node.route,
		title: node.title,
		section: sectionFor(node.route),
		...(dates.has(node.route) ? { lastmod: dates.get(node.route) } : {})
	}));
	const handWritten: readonly PublicPage[] = [
		{ route: '/', title: 'Arknights Client', section: 'Project' },
		{ route: '/games/', title: 'Games', section: 'Games' },
		{ route: '/blog/', title: 'Blog', section: 'Blog' },
		{ route: '/privacy/', title: 'Privacy notice', section: 'Project' }
	];
	return [...handWritten, ...contentPages].sort((left, right) =>
		left.route.localeCompare(right.route)
	);
}

/** The home page keeps the static share card; every other public page gets its own. */
export function cardPages(): readonly PublicPage[] {
	return publicPages().filter((page) => page.route !== '/');
}

/** The route's card file under `/og/`, or undefined when the page has no card. */
export function cardPathFor(route: string): string | undefined {
	return cardPages().some((page) => page.route === route)
		? `/og${route.replace(/\/$/, '')}.jpg`
		: undefined;
}
