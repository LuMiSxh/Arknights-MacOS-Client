/** Resolve a site route against the configured base path. */
export function withBase(path: string): string {
	const base = import.meta.env.BASE_URL ?? '/';
	if (base === '/' || base === '') return path;
	return `${base.replace(/\/+$/, '')}${path}`;
}
