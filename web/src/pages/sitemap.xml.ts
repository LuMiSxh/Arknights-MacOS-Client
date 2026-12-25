import { execFileSync } from 'node:child_process';

import type { APIRoute } from 'astro';

import { getContent } from '$lib/content/index.ts';
import { publicPages, type PublicPage } from '$lib/content/public-pages.ts';
import { repositoryRoot } from '$lib/content/sources.ts';
import { withBase } from '$lib/urls.ts';

/** The date of the last commit that touched the page, or '' without that history. */
function lastModified({ route, source }: PublicPage): string {
	if (route === '/changelog/') return getContent().release?.date ?? '';
	return execFileSync('git', ['log', '-1', '--format=%cs', '--', source], {
		cwd: repositoryRoot,
		encoding: 'utf8'
	}).trim();
}

export const GET: APIRoute = ({ site }) => {
	const urls = publicPages()
		.filter((page) => !page.hidden)
		.map((page) => {
			const date = lastModified(page);
			const lastmod = date && `<lastmod>${date}</lastmod>`;
			const loc = new URL(withBase(page.route), site).href;
			return `  <url><loc>${loc}</loc>${lastmod}</url>`;
		});
	return new Response(
		`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`,
		{ headers: { 'Content-Type': 'application/xml; charset=utf-8' } }
	);
};
