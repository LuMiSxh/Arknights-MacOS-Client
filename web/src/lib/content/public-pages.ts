import { getContent } from './index.ts';

export interface PublicPage {
	route: string;
	title: string;
	/** Repository path of the file behind the page. */
	source: string;
	/** Hidden pages stay reachable and get a card, but the sitemap omits them. */
	hidden: boolean;
}

/** Every public page. Redirect pages and the 404 page never appear here. */
export function publicPages(): PublicPage[] {
	return [
		{
			route: '/',
			title: 'Arknights Client',
			source: 'web/src/pages/index.astro',
			hidden: false
		},
		{
			route: '/servers/',
			title: 'Servers',
			source: 'web/src/pages/servers.astro',
			hidden: false
		},
		...getContent().byRoute.values()
	].sort((left, right) => left.route.localeCompare(right.route));
}

/** The home page keeps the static share card; every other public page gets its own. */
export function cardPages(): PublicPage[] {
	return publicPages().filter((page) => page.route !== '/');
}

/** The route's card file under `/og/`, or undefined when the page has no card. */
export function cardPathFor(route: string): string | undefined {
	return cardPages().some((page) => page.route === route)
		? `/og${route.replace(/\/$/, '')}.jpg`
		: undefined;
}
