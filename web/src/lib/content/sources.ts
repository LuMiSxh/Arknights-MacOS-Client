import { globSync, readFileSync } from 'node:fs';
import { resolve } from 'node:path';

import { ContentError, parseFrontmatter } from './frontmatter.ts';
import type { SiteRoute, SourceDocument } from './types.ts';

// Astro and the package scripts run in `web/`.
export const repositoryRoot = resolve(process.cwd(), '..');

/** `docs/help/faq.md` is `/help/faq/`, and a README is the page of its directory. */
function routeFor(source: string): SiteRoute {
	if (source === 'CHANGELOG.md') return '/changelog/';
	const path = source.replace(/^docs\//, '').replace(/(?:README)?\.md$/, '');
	const route: SiteRoute = `/${path}${path.endsWith('/') ? '' : '/'}`;
	if (!/^(?:\/[a-z0-9]+(?:-[a-z0-9]+)*)+\/$/.test(route))
		throw new ContentError(
			source,
			'file and directory names need lowercase letters, digits, and single hyphens'
		);
	return route;
}

export function readSources(): SourceDocument[] {
	const docs = globSync('docs/**/*.md', {
		cwd: repositoryRoot,
		// Local planning notes, not published.
		exclude: ['docs/superpowers/**']
	}).sort();
	return [...docs, 'CHANGELOG.md'].map((source) => ({
		source,
		route: routeFor(source),
		...parseFrontmatter(
			source,
			readFileSync(resolve(repositoryRoot, source), 'utf8')
		)
	}));
}
