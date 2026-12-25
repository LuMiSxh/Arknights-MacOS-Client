import assert from 'node:assert/strict';
import test from 'node:test';

import { parseFrontmatter } from '../src/lib/content/frontmatter.ts';
import { buildNodes } from '../src/lib/content/index.ts';
import { linkResolver } from '../src/lib/content/links.ts';
import { renderMarkdown } from '../src/lib/content/markdown.ts';
import { readLatestRelease } from '../src/lib/content/release.ts';
import { normalizeBasePath } from '../src/lib/urls.ts';
import { installedBytes } from './game-sizes.mjs';

const routes = new Map([['docs/help/faq.md', '/help/faq/']]);

function markdown(body) {
	const source = 'docs/help/README.md';
	return renderMarkdown(source, body, linkResolver(source, routes)).html;
}

test('frontmatter rejects unknown keys and an empty domain', () => {
	const parse = (line) =>
		parseFrontmatter(
			'fixture.md',
			`---\ntitle: Fixture\ndescription: Test fixture\n${line}\n---\n`
		);
	assert.throws(() => parse('unknown: value'), {
		name: 'ContentError',
		message: 'fixture.md: unknown frontmatter key: unknown'
	});
	assert.throws(() => parse('domain: 42'), {
		name: 'ContentError',
		message: 'fixture.md: frontmatter.domain must be a non-empty string'
	});
});

test('the base path starts with one slash and never ends with one', () => {
	assert.equal(
		normalizeBasePath('/Arknights-MacOS-Client/'),
		'/Arknights-MacOS-Client'
	);
	assert.equal(normalizeBasePath('/'), '');
});

test('a game size counts a file once when the manifest repeats its path', () => {
	const library = { path: '/data/main.bin', size: '700' };
	assert.equal(
		installedBytes([
			{ path: '/Arknights.exe', size: '300' },
			{ path: '//Arknights.exe', size: '300' },
			library
		]),
		1000
	);
	assert.throws(
		() => installedBytes([library, { ...library, size: '701' }]),
		/two sizes for data\/main\.bin/
	);
});

test('raw HTML is escaped, except disclosure tags without attributes', () => {
	assert.equal(
		markdown('<script>alert(1)</script>'),
		'&lt;script&gt;alert(1)&lt;/script&gt;'
	);
	const html = markdown(
		'<details open onclick="x()">\n<summary>Notes</summary>\n\nBody\n\n</details>'
	);
	assert.match(html, /&lt;details open onclick=&quot;x\(\)&quot;&gt;/);
	assert.match(html, /<summary>Notes<\/summary>/);
});

test('links resolve to routes, headings, and repository files', () => {
	assert.match(
		markdown('[faq](faq.md#updates)'),
		/<a href="\/help\/faq\/#updates">/
	);
	assert.match(markdown('[below](#below)'), /<a href="#below">/);
	assert.match(
		markdown('[license](../../LICENSE)'),
		/<a href="https:\/\/github\.com\/LuMiSxh\/Arknights-MacOS-Client\/blob\/main\/LICENSE" target="_blank" rel="noopener noreferrer">/
	);
	assert.match(
		markdown('[safe](https://example.com)'),
		/<a href="https:\/\/example\.com" target="_blank" rel="noopener noreferrer">safe<\/a>/
	);
});

test('the build fails on an unsafe or missing link target', () => {
	for (const target of [
		'http://example.com',
		'ftp://example.com',
		'javascript:alert(1)',
		'//example.com'
	]) {
		const message = /docs\/help\/README\.md: link must use https: /;
		assert.throws(() => markdown(`[link](${target})`), message);
		assert.throws(() => markdown(`![image](${target})`), message);
	}
	assert.throws(
		() => markdown('[gone](gone.md)'),
		/link target does not exist: gone\.md/
	);
});

test('contact blocks escape every field and reject unknown keys', () => {
	const html = markdown(
		'```contact\ntitle: <b>Fixture</b>\ntext: A & B\n```'
	);
	assert.match(html, /&lt;b&gt;Fixture&lt;\/b&gt;/);
	assert.match(html, /A &amp; B/);
	assert.throws(
		() => markdown('```contact\ntitle: A\ntext: B\ntopic: C\n```'),
		/unknown contact key: topic/
	);
});

test('chart blocks reject an unknown metric and escape the rest', () => {
	const chart = (metric) =>
		markdown(
			`\`\`\`chart\nsrc: /benchmarks/example.json\nmetric: ${metric}\ntitle: <b>CPU</b>\nunit: '%'\ncaption: Fixture\n\`\`\``
		);
	assert.throws(() => chart('unknown'), /chart\.metric must be one of/);
	const html = chart('cpu_percent');
	assert.match(html, /&quot;metric&quot;:&quot;cpu_percent&quot;/);
	assert.match(html, /&lt;b&gt;CPU&lt;\/b&gt;/);
});

test('tables scroll inside a frame', () => {
	assert.match(
		markdown('| Name | Value |\n| --- | --- |\n| prefix | portable |'),
		/<div class="table-frame"><table>[\s\S]*<\/table><\/div>/
	);
});

test('pages hang below the README of their directory in reading order', () => {
	const page = (source, route, order) => ({
		source,
		route,
		metadata: { title: route, description: route, order },
		body: 'Text'
	});
	const readme = page('docs/help/README.md', '/help/', 1);
	const faq = page('docs/help/faq.md', '/help/faq/', 2);
	const storage = page('docs/help/storage.md', '/help/storage/', 1);
	const nodes = buildNodes([faq, readme, storage]);
	assert.deepEqual(
		nodes.get('/help/').children.map(({ route }) => route),
		['/help/storage/', '/help/faq/']
	);
	assert.throws(() => buildNodes([faq]), {
		message: 'docs/help/faq.md: its directory needs a README.md'
	});
});

test('the latest release skips Unreleased and reads its first change', () => {
	const unreleased = '## [Unreleased]\n\n### Added\n- Pending item\n';
	assert.equal(readLatestRelease(unreleased), undefined);
	assert.deepEqual(
		readLatestRelease(
			`${unreleased}\n## [1.0.0-rc1] - 2026-11-01\n\n### Fixed\n- A fix\n\n### Changed\n- **New \`name\`** for a\n  [page](docs/a.md)\n- Later\n\n## [0.9.0] - 2026-10-01\n\n### Added\n- Older\n`
		),
		{
			version: '1.0.0-rc1',
			date: '2026-11-01',
			highlight: [
				{ text: 'New name', strong: true },
				{ text: ' for a page', strong: false }
			]
		}
	);
	assert.deepEqual(readLatestRelease('## [0.6.0] - 2026-10-01\n\nText.\n'), {
		version: '0.6.0',
		date: '2026-10-01',
		highlight: []
	});
});
