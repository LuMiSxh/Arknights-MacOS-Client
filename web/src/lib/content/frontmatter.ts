import { parse as parseYaml } from 'yaml';
import type { DocumentMetadata } from './types.ts';

export class ContentError extends Error {
	constructor(source: string, message: string) {
		super(`${source}: ${message}`);
		this.name = 'ContentError';
	}
}

const FRONTMATTER = /^\uFEFF?---\r?\n([\s\S]*?)\r?\n---(?:\r?\n|$)/;
const KEYS = [
	'title',
	'description',
	'order',
	'hidden',
	'draft',
	'audience',
	'toc',
	'code',
	'domain'
];

/** Parse YAML that must be a mapping with no other keys than `keys`. */
export function parseMapping(
	source: string,
	name: string,
	text: string,
	keys: readonly string[]
): Record<string, unknown> {
	let parsed: unknown;
	try {
		parsed = parseYaml(text);
	} catch (cause) {
		throw new ContentError(source, `${name} is not valid YAML: ${cause}`);
	}
	if (parsed === null || typeof parsed !== 'object' || Array.isArray(parsed))
		throw new ContentError(source, `${name} must be a mapping`);
	for (const key of Object.keys(parsed)) {
		if (!keys.includes(key))
			throw new ContentError(source, `unknown ${name} key: ${key}`);
	}
	return { ...parsed };
}

export function requiredText(
	source: string,
	name: string,
	values: Record<string, unknown>,
	key: string
): string {
	const value = values[key];
	if (typeof value !== 'string' || value.trim() === '')
		throw new ContentError(
			source,
			`${name}.${key} must be a non-empty string`
		);
	return value.trim();
}

export function parseFrontmatter(
	source: string,
	input: string
): { metadata: DocumentMetadata; body: string } {
	const match = FRONTMATTER.exec(input);
	if (!match)
		throw new ContentError(
			source,
			'a YAML frontmatter block is required at the beginning of the file'
		);
	const values = parseMapping(source, 'frontmatter', match[1] ?? '', KEYS);
	const text = (key: string) =>
		requiredText(source, 'frontmatter', values, key);
	const flag = (key: string, fallback: boolean) => {
		const value = values[key] ?? fallback;
		if (typeof value !== 'boolean')
			throw new ContentError(
				source,
				`frontmatter.${key} must be a boolean`
			);
		return value;
	};

	const order = values.order ?? 1000;
	if (typeof order !== 'number' || !Number.isFinite(order))
		throw new ContentError(
			source,
			'frontmatter.order must be a finite number'
		);
	if (
		!['all', 'developers', 'users'].includes(
			String(values.audience ?? 'all')
		)
	)
		throw new ContentError(
			source,
			'frontmatter.audience must be all, developers, or users'
		);
	if (flag('draft', false))
		throw new ContentError(source, 'draft content cannot be published');

	const code = 'code' in values ? text('code') : undefined;
	if (code !== undefined && !/^[A-Z]{2}-[A-Z]{3}$/.test(code))
		throw new ContentError(
			source,
			'frontmatter.code must match XX-XXX with uppercase English letters'
		);
	if (code !== undefined || 'domain' in values) text('domain');

	return {
		metadata: {
			title: text('title'),
			description: text('description'),
			order,
			hidden: flag('hidden', false),
			toc: flag('toc', true),
			code
		},
		body: input.slice(match[0].length)
	};
}
