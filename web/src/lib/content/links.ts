import { posix } from 'node:path';

import { repositoryUrl } from '../site.ts';
import { withBase } from '../urls.ts';
import { ContentError } from './frontmatter.ts';
import type { SiteRoute } from './types.ts';

/**
 * The website address for every link target in `source`. `routes` maps the
 * repository path of a published file to its route. A link to another repository
 * file opens on GitHub. `postbuild.mjs` checks the routes and the heading anchors
 * in the built pages.
 */
export function linkResolver(
	source: string,
	routes: ReadonlyMap<string, SiteRoute>
): (href: string) => string {
	return (href) => {
		if (/^(?:https|mailto):/i.test(href)) return href;
		if (/^(?:\/\/|[a-z][a-z\d+.-]*:)/i.test(href))
			throw new ContentError(source, `link must use https: ${href}`);

		const [path = '', anchor] = href.split('#', 2);
		const fragment = anchor ? `#${anchor}` : '';
		if (!path) return fragment;
		if (path.startsWith('/')) return `${withBase(path)}${fragment}`;

		const target = posix.join(
			posix.dirname(source),
			decodeURIComponent(path)
		);
		const route = routes.get(target);
		if (route) return `${withBase(route)}${fragment}`;
		if (
			target.startsWith('../') ||
			(target.startsWith('docs/') && target.endsWith('.md'))
		)
			throw new ContentError(
				source,
				`link target does not exist: ${href}`
			);
		return `${repositoryUrl}/blob/main/${target}${fragment}`;
	};
}
