import { base } from '$app/paths';
import { getContent } from '$lib/content/loader/index.js';
import { redirects } from '$lib/content/loader/redirects.js';
import { absoluteSiteUrl, resolveBasePath } from '$lib/site.js';

export const prerender = true;

// Routes outside the documentation tree that the static build prerenders itself.
const staticRoutes = ['/', '/blog/', '/privacy/'] as const;

export function GET() {
	const content = getContent();
	const drafts = new Set(
		content.blog.filter((post) => post.draft).map((post) => post.route)
	);
	const routes = new Set<string>(staticRoutes);
	for (const node of content.byRoute.values()) {
		if (!node.hidden && !drafts.has(node.route)) routes.add(node.route);
	}
	for (const route of redirects.keys()) routes.delete(route);

	const basePath = resolveBasePath(base);
	const locations = [...routes]
		.sort()
		.map(
			(route) =>
				`  <url><loc>${absoluteSiteUrl(route, basePath)}</loc></url>`
		)
		.join('\n');
	return new Response(
		`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${locations}\n</urlset>\n`,
		{ headers: { 'content-type': 'application/xml; charset=utf-8' } }
	);
}
