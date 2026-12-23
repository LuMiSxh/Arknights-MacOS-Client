import { ContentError } from '../frontmatter.js';
import type { ContentNode, SiteRoute } from '../types.js';

/** Old route to the route that replaced it. Moved pages keep their published URLs. */
export const redirects: ReadonlyMap<SiteRoute, SiteRoute> = new Map([
	['/help/display/', '/help/ak/display/'],
	['/help/daily-reset-reminder/', '/help/ak/daily-reset-reminder/'],
	['/help/screenshots/', '/help/integration/'],
	['/help/discord-presence/', '/help/integration/'],
	[
		'/development/wallpaper-tagging/',
		'/development/architecture/communication-and-boundaries/'
	],
	['/blog/', '/changelog/'],
	['/blog/survey-results/', '/changelog/']
]);

export function validateRedirects(byRoute: ReadonlyMap<string, ContentNode>) {
	for (const [from, to] of redirects) {
		if (byRoute.has(from))
			throw new ContentError('redirects', `${from} is also a page`);
		if (!byRoute.has(to))
			throw new ContentError(
				'redirects',
				`${from} targets missing ${to}`
			);
	}
}
