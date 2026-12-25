import { ContentError } from './frontmatter.ts';
import { linkResolver } from './links.ts';
import { renderMarkdown } from './markdown.ts';
import { redirects } from './redirects.ts';
import { readLatestRelease } from './release.ts';
import { readSources } from './sources.ts';
import type {
	ContentNode,
	ReleaseNote,
	SiteRoute,
	SourceDocument
} from './types.ts';

interface ContentIndex {
	byRoute: ReadonlyMap<string, ContentNode>;
	release: ReleaseNote | undefined;
}

function parentRoute(route: string): string {
	return route.replace(/[^/]+\/$/, '');
}

/** Render every document and hang it below the README of its directory. */
export function buildNodes(
	documents: readonly SourceDocument[]
): Map<string, ContentNode> {
	const routes = new Map<string, SiteRoute>([['README.md', '/']]);
	for (const { source, route } of documents) routes.set(source, route);

	const byRoute = new Map<string, ContentNode>();
	for (const { source, route, metadata, body } of documents) {
		if (byRoute.has(route))
			throw new ContentError(source, `duplicate route ${route}`);
		// The page heading comes from the metadata, so drop a repeated first heading.
		const [heading = '', title] = /^\s*# (.+)\r?\n/.exec(body) ?? [];
		const content =
			title?.trim() === metadata.title
				? body.slice(heading.length)
				: body;
		byRoute.set(route, {
			...metadata,
			...renderMarkdown(source, content, linkResolver(source, routes)),
			source,
			route,
			children: []
		});
	}

	const ordered = [...byRoute.values()].sort(
		(left, right) =>
			left.order - right.order ||
			left.title.localeCompare(right.title, 'en', { sensitivity: 'base' })
	);
	for (const node of ordered) {
		const parent = parentRoute(node.route);
		if (parent === '/') continue;
		const directory = byRoute.get(parent);
		if (!directory)
			throw new ContentError(
				node.source,
				'its directory needs a README.md'
			);
		directory.children.push(node);
	}
	return byRoute;
}

function loadIndex(): ContentIndex {
	const documents = readSources();
	const byRoute = buildNodes(documents);
	for (const [from, to] of redirects) {
		if (byRoute.has(from) || !byRoute.has(to))
			throw new ContentError('redirects', `${from} cannot move to ${to}`);
	}
	const changelog = documents.find(({ source }) => source === 'CHANGELOG.md');
	return { byRoute, release: readLatestRelease(changelog?.body ?? '') };
}

let cached: ContentIndex | undefined;

export function getContent(): ContentIndex {
	if (import.meta.env.DEV) return loadIndex();
	return (cached ??= loadIndex());
}

/** The pages from the top level down to `route`. */
export function breadcrumbTrail(route: string): ContentNode[] {
	const { byRoute } = getContent();
	const trail: ContentNode[] = [];
	for (
		let node = byRoute.get(route);
		node;
		node = byRoute.get(parentRoute(node.route))
	)
		trail.unshift(node);
	return trail;
}

/** The pages before and after `route` in its section. Top-level pages have no order. */
export function contentNeighbors(route: string): {
	previous?: ContentNode;
	next?: ContentNode;
} {
	const siblings = (
		getContent().byRoute.get(parentRoute(route))?.children ?? []
	).filter((child) => !child.hidden);
	const index = siblings.findIndex((child) => child.route === route);
	return index < 0
		? {}
		: { previous: siblings[index - 1], next: siblings[index + 1] };
}
