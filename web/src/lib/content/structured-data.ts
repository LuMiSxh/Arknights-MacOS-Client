import type { Breadcrumb } from './breadcrumbs.js';

type JsonLd = Readonly<Record<string, unknown>>;

const ENTITIES: Readonly<Record<string, string>> = {
	'&amp;': '&',
	'&lt;': '<',
	'&gt;': '>',
	'&quot;': '"',
	'&#39;': "'"
};

function plainText(html: string): string {
	return html
		.replace(/<[^>]*>/g, ' ')
		.replace(
			/&(?:amp|lt|gt|quot|#39);/g,
			(entity) => ENTITIES[entity] ?? entity
		)
		.replace(/\s+/g, ' ')
		.trim();
}

export function breadcrumbList(
	trail: readonly Breadcrumb[],
	absolute: (route: string) => string
): JsonLd {
	return {
		'@context': 'https://schema.org',
		'@type': 'BreadcrumbList',
		itemListElement: [{ title: 'Home', route: '/' }, ...trail].map(
			(crumb, index) => ({
				'@type': 'ListItem',
				position: index + 1,
				name: crumb.title,
				item: absolute(crumb.route)
			})
		)
	};
}

export function blogPosting(post: {
	title: string;
	description: string;
	date: string;
	url: string;
	image: string;
}): JsonLd {
	return {
		'@context': 'https://schema.org',
		'@type': 'BlogPosting',
		headline: post.title,
		description: post.description,
		datePublished: post.date,
		mainEntityOfPage: post.url,
		image: post.image,
		author: { '@type': 'Person', name: 'LuMiSxh' }
	};
}

/**
 * A page of `## Question?` sections qualifies as an FAQ. Returns undefined
 * when any section heading is not a question, so prose pages never emit it.
 */
export function faqPage(html: string): JsonLd | undefined {
	const sections = [
		...html.matchAll(/<h2\b[^>]*>([\s\S]*?)<\/h2>([\s\S]*?)(?=<h2\b|$)/g)
	].map(([, heading = '', body = '']) => ({
		question: plainText(heading).replace(/\s*#$/, ''),
		answer: plainText(body)
	}));
	if (
		sections.length === 0 ||
		!sections.every(
			({ question, answer }) => question.endsWith('?') && answer
		)
	)
		return undefined;
	return {
		'@context': 'https://schema.org',
		'@type': 'FAQPage',
		mainEntity: sections.map(({ question, answer }) => ({
			'@type': 'Question',
			name: question,
			acceptedAnswer: { '@type': 'Answer', text: answer }
		}))
	};
}

/** Serialize for an inline `<script type="application/ld+json">`; `<` cannot close the tag. */
export function jsonLdScript(data: JsonLd): string {
	return JSON.stringify(data).replaceAll('<', '\\u003c');
}
