import { execFileSync } from 'node:child_process';

import { repositoryRoot } from './paths.js';

const cache = new Map<string, string | undefined>();

/**
 * The date (`YYYY-MM-DD`) of the last commit that touched a repository file, or
 * undefined when git history is unavailable, such as in a shallow clone.
 */
export function lastCommitDate(file: string): string | undefined {
	if (cache.has(file)) return cache.get(file);
	let date: string | undefined;
	try {
		date =
			execFileSync('git', ['log', '-1', '--format=%cs', '--', file], {
				cwd: repositoryRoot,
				encoding: 'utf8',
				stdio: ['ignore', 'pipe', 'ignore']
			}).trim() || undefined;
	} catch {
		// Without git or history the sitemap omits <lastmod> for the page.
		date = undefined;
	}
	cache.set(file, date);
	return date;
}
