/** The leading slash is required and a trailing one is dropped, so routes can follow directly. */
export function normalizeBasePath(value: string): string {
	const path = value.replace(/^\/+|\/+$/g, '');
	return path && `/${path}`;
}

// Vite sets BASE_URL. The content tests import this module without Vite.
const basePath = normalizeBasePath(import.meta.env?.BASE_URL ?? '');

/** Resolve a site route against the configured base path. */
export function withBase(path: string): string {
	return `${basePath}${path}`;
}

/** The aria-current value of a navigation link to `route` on the page `path`. */
export function currentValue(
	path: string,
	route: string
): 'page' | 'location' | undefined {
	if (path === route) return 'page';
	return path.startsWith(route) ? 'location' : undefined;
}
