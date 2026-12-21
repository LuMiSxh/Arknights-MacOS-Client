import type { APIRoute } from 'astro';

import { publicPages } from '$lib/content/public-pages.js';
import { withBase } from '$lib/urls.js';

export const GET: APIRoute = ({ site }) => {
	const urls = publicPages()
		.filter((page) => !page.hidden)
		.map((page) => {
			const loc = new URL(withBase(page.route), site).href;
			const lastmod = page.lastmod
				? `<lastmod>${page.lastmod}</lastmod>`
				: '';
			return `  <url><loc>${loc}</loc>${lastmod}</url>`;
		});
	return new Response(
		`<?xml version="1.0" encoding="UTF-8"?>\n<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n${urls.join('\n')}\n</urlset>\n`,
		{ headers: { 'Content-Type': 'application/xml; charset=utf-8' } }
	);
};
