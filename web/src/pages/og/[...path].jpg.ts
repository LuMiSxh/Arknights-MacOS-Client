import type { APIRoute, InferGetStaticPropsType } from 'astro';

import { cardPages } from '$lib/content/public-pages.ts';
import { renderSocialCard } from '$lib/social-card.ts';

export function getStaticPaths() {
	return cardPages().map((page) => ({
		params: { path: page.route.replace(/^\/|\/$/g, '') },
		props: { page }
	}));
}

export const GET: APIRoute<
	InferGetStaticPropsType<typeof getStaticPaths>
> = async ({ props }) =>
	new Response(new Uint8Array(await renderSocialCard(props.page)), {
		headers: { 'Content-Type': 'image/jpeg' }
	});
