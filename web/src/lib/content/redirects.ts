import type { SiteRoute } from './types.ts';

/** Old route to the route that replaced it. Moved pages keep their published URLs. */
export const redirects: ReadonlyMap<string, SiteRoute> = new Map([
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
