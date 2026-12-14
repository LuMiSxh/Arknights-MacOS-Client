import { basename, resolve } from 'node:path';

// The content loaders run from either the repository root or the website
// package, so resolve the repository from whichever directory is current.
const websiteFolder = basename(process.cwd());
const repositoryRoot =
	websiteFolder === 'web' || websiteFolder === 'web-new'
		? resolve(process.cwd(), '..')
		: process.cwd();
export const docsRoot = resolve(repositoryRoot, 'docs');
export const blogRoot = resolve(docsRoot, 'blog');
export const changelogPath = resolve(repositoryRoot, 'CHANGELOG.md');
export const supportCodeRegistryPath = resolve(
	docsRoot,
	'help/errors/registry.json'
);
