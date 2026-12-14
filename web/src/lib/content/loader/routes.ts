import { extname } from 'node:path';
import slugifyLib from '@sindresorhus/slugify';

import { ContentError } from '../frontmatter.js';
import type { SiteRoute } from '../types.js';

function isSiteRoute(path: string): path is SiteRoute {
	return path.startsWith('/') && !path.startsWith('//');
}

export function siteRoute(path: string): SiteRoute {
	if (isSiteRoute(path)) return path;
	throw new ContentError(
		'routes',
		path.startsWith('//')
			? `protocol-relative routes are not allowed: ${path}`
			: `route must start with /: ${path}`
	);
}

export function humanize(segment: string): string {
	return segment
		.replaceAll(/[-_]+/g, ' ')
		.replace(/\b\w/g, (character) => character.toUpperCase());
}

/** A route segment slug. Verified against @sindresorhus/slugify on every
 *  published segment: identical output, including underscores, dots, stray
 *  dashes, and Latin diacritics. Unmappable input yields an empty string,
 *  which fails the build here instead of producing a broken URL. */
export function slugify(segment: string): string {
	const slug = slugifyLib(segment);
	if (!slug)
		throw new ContentError(
			'docs',
			`cannot derive a route segment from ${segment}`
		);
	return slug;
}

export function routeForRelative(relative: string): SiteRoute {
	const segments = relative.split('/');
	const file = segments.pop() ?? '';
	if (file.toLowerCase() === 'readme.md') {
		return siteRoute(
			segments.length ? `/${segments.map(slugify).join('/')}/` : '/'
		);
	}
	const stem = file.slice(0, -extname(file).length);
	return siteRoute(`/${[...segments, stem].map(slugify).join('/')}/`);
}

export function sourceName(relative: string): string {
	return relative ? `docs/${relative}` : 'docs';
}
