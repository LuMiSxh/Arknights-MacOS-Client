import assert from 'node:assert/strict';
import { existsSync, globSync, readFileSync, statSync } from 'node:fs';
import { relative, resolve } from 'node:path';
import sharp from 'sharp';

const root = resolve(import.meta.dirname, '..');
const dist = resolve(root, 'dist');
const basePath = normalizeBasePath(process.env.BASE_PATH ?? '');
const siteUrl = `https://lumisxh.github.io${basePath}`;
const shareCard = `${siteUrl}/share-card.jpg`;

function normalizeBasePath(value) {
	if (!value || value === '/') return '';
	return `/${value.replace(/^\/+|\/+$/g, '')}`;
}

/** The route a built HTML file serves, without the base path. */
function routeFor(path) {
	const name = relative(dist, path);
	if (name === 'index.html') return '/';
	if (name.endsWith('/index.html')) return `/${name.slice(0, -10)}`;
	return `/${name}`;
}

function elements(html, tag) {
	return [...html.matchAll(new RegExp(`<${tag}\\b[^>]*>`, 'gi'))].map(
		([match]) => match
	);
}

function attribute(element, key) {
	return new RegExp(`\\b${key}=["']([^"']+)["']`, 'i').exec(element)?.[1];
}

function pageFiles() {
	return globSync('**/*.html', { cwd: dist })
		.filter((name) => !name.startsWith('pagefind/'))
		.map((name) => resolve(dist, name));
}

// Redirect pages are the only pages with a refresh meta tag. They stay out of
// the sitemap and the content checks.
function refreshTarget(html) {
	const refresh = elements(html, 'meta').find(
		(element) => attribute(element, 'http-equiv') === 'refresh'
	);
	return /url=(\S+)/.exec(attribute(refresh ?? '', 'content') ?? '')?.[1];
}

/** Resolve an href found on `route` to a path below the base path, or undefined when it leaves the site. */
function internalPath(href, route) {
	if (!href || href.startsWith('#') || href.startsWith('//'))
		return undefined;
	if (/^(?:[a-z][a-z0-9+.-]*:)/i.test(href)) return undefined;
	const { pathname } = new URL(
		href,
		`https://build.invalid${basePath}${route}`
	);
	return basePath && pathname.startsWith(`${basePath}/`)
		? pathname.slice(basePath.length)
		: pathname;
}

function builtFileFor(pathname) {
	const direct = resolve(dist, pathname.slice(1));
	return pathname.endsWith('/') ? resolve(direct, 'index.html') : direct;
}

function assertRedirectPage(path) {
	const page = relative(dist, path);
	const html = readFileSync(path, 'utf8');
	const target = refreshTarget(html);
	assert.ok(target, `${page}: refresh target is missing`);
	const targetPath = internalPath(target, routeFor(path));
	assert.ok(targetPath, `${page}: refresh target leaves the site`);
	const canonicals = elements(html, 'link').filter(
		(element) => attribute(element, 'rel') === 'canonical'
	);
	assert.equal(canonicals.length, 1, `${page}: one canonical link`);
	assert.equal(
		attribute(canonicals[0], 'href'),
		`${siteUrl}${targetPath}`,
		`${page}: canonical must name the refresh target`
	);
	assert.ok(
		existsSync(builtFileFor(targetPath)),
		`${page}: refresh target is not a built page`
	);
	const robots = elements(html, 'meta').filter(
		(element) => attribute(element, 'name') === 'robots'
	);
	assert.equal(robots.length, 1, `${page}: one robots meta`);
	assert.equal(
		attribute(robots[0], 'content'),
		'noindex, max-image-preview:none',
		`${page}: redirect must be noindex`
	);
}

/** Exactly one element of `tag` with `key=value`; returns it. */
function uniqueElement(html, page, tag, key, value) {
	const matches = elements(html, tag).filter(
		(element) => attribute(element, key) === value
	);
	assert.equal(matches.length, 1, `${page}: expected one ${key}=${value}`);
	return matches[0];
}

function assertMetadata(page, html, route) {
	const canonical = `${siteUrl}${page === '404.html' ? '/404.html' : route}`;
	const content = (key, value) =>
		attribute(uniqueElement(html, page, 'meta', key, value), 'content');
	assert.equal(
		attribute(
			uniqueElement(html, page, 'link', 'rel', 'canonical'),
			'href'
		),
		canonical,
		`${page}: canonical`
	);
	assert.equal(content('property', 'og:url'), canonical, `${page}: og:url`);
	for (const key of [
		'name=description',
		'name=twitter:title',
		'name=twitter:description',
		'property=og:title',
		'property=og:description',
		'property=og:image:alt',
		'name=twitter:image:alt'
	]) {
		const [kind, value] = key.split('=');
		assert.ok(content(kind, value), `${page}: ${value} is empty`);
	}
	assert.equal(
		content('name', 'twitter:card'),
		'summary_large_image',
		`${page}: twitter:card`
	);
	assert.equal(
		content('property', 'og:image:width'),
		'1200',
		`${page}: og:image:width`
	);
	assert.equal(
		content('property', 'og:image:height'),
		'630',
		`${page}: og:image:height`
	);
	const image = content('property', 'og:image');
	assert.equal(
		content('name', 'twitter:image'),
		image,
		`${page}: twitter:image differs from og:image`
	);
	const imagePath = internalPath(
		image.replace('https://lumisxh.github.io', ''),
		'/'
	);
	assert.ok(
		imagePath && existsSync(builtFileFor(imagePath)),
		`${page}: social image ${image} is not built`
	);
	if (page === 'index.html' || page === '404.html')
		assert.equal(image, shareCard, `${page}: keeps the static share card`);
	else
		assert.match(
			image,
			new RegExp(`^${siteUrl}/og/.+\\.jpg$`),
			`${page}: needs its own preview card`
		);
	assert.equal(
		elements(html, 'link').filter(
			(element) => attribute(element, 'rel') === 'icon'
		).length,
		1,
		`${page}: favicon is missing or duplicated`
	);
	const robots = attribute(
		uniqueElement(html, page, 'meta', 'name', 'robots'),
		'content'
	);
	assert.ok(
		robots.includes('max-image-preview:none'),
		`${page}: robots lost max-image-preview:none`
	);
}

function assertStructure(page, html) {
	assert.equal(
		html.match(/<title>[^<]+<\/title>/gi)?.length,
		1,
		`${page}: expected one non-empty title`
	);
	assert.equal(html.match(/<h1\b/gi)?.length, 1, `${page}: expected one h1`);
	const toc = html.indexOf('<aside class="content-toc');
	if (toc !== -1)
		assert.ok(
			html.indexOf('<article class="content-copy') > toc,
			`${page}: table of contents must precede article in DOM order`
		);
	for (const [, json] of html.matchAll(
		/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g
	))
		assert.doesNotThrow(() => JSON.parse(json), `${page}: invalid JSON-LD`);
}

function assertLinks(page, html, route) {
	for (const anchor of elements(html, 'a')) {
		if (attribute(anchor, 'target') === '_blank')
			assert.match(
				attribute(anchor, 'rel') ?? '',
				/\bnoopener\b[^"']*\bnoreferrer\b|\bnoreferrer\b[^"']*\bnoopener\b/i,
				`${page}: blank target lacks opener isolation`
			);
		const href = attribute(anchor, 'href');
		const target = href && internalPath(href.replace(/#.*$/, ''), route);
		if (target)
			assert.ok(
				existsSync(builtFileFor(target)),
				`${page}: missing internal route ${href}`
			);
	}
}

// The site and docs-rail navigation mark the exact route aria-current="page"
// and only its ancestors "location".
function assertCurrentLinks(page, html, route) {
	const navigation = [
		...html.matchAll(
			/<nav\b[^>]*aria-label="(?:Site|Documentation sections)"[^>]*>[\s\S]*?<\/nav>/gi
		)
	]
		.map(([markup]) => markup)
		.join('\n');
	for (const anchor of elements(navigation, 'a')) {
		const target = internalPath(attribute(anchor, 'href'), route);
		const current = attribute(anchor, 'aria-current');
		if (current === 'page')
			assert.equal(
				target,
				route,
				`${page}: aria-current=page must identify the exact current route`
			);
		if (target === route)
			assert.equal(
				current,
				'page',
				`${page}: exact navigation target must be marked aria-current=page`
			);
	}
}

function assertContentPage(path) {
	const page = relative(dist, path);
	const html = readFileSync(path, 'utf8');
	const route = routeFor(path);
	assertStructure(page, html);
	assertMetadata(page, html, route);
	assertLinks(page, html, route);
	assertCurrentLinks(page, html, route);
}

function contrastRatio(first, second) {
	const luminance = (hex) => {
		const channels = [0, 2, 4].map(
			(offset) => parseInt(hex.slice(offset, offset + 2), 16) / 255
		);
		return [0.2126, 0.7152, 0.0722].reduce((sum, weight, index) => {
			const channel =
				channels[index] <= 0.03928
					? channels[index] / 12.92
					: ((channels[index] + 0.055) / 1.055) ** 2.4;
			return sum + weight * channel;
		}, 0);
	};
	const values = [luminance(first.slice(1)), luminance(second.slice(1))];
	return (Math.max(...values) + 0.05) / (Math.min(...values) + 0.05);
}

function assertSignalContrast() {
	const theme = readFileSync(resolve(root, 'src/styles/theme.css'), 'utf8');
	const token = (name) =>
		new RegExp(`--color-${name}:\\s*(#[0-9a-f]{6})`, 'i').exec(theme)?.[1];
	const background = token('bg');
	assert.ok(background, 'theme token --color-bg is missing');
	const ink = token('accent-ink');
	assert.ok(ink, 'theme token --color-accent-ink is missing');
	const ratio = contrastRatio(background, ink);
	assert.ok(
		ratio >= 4.5,
		`accent-ink contrast is below WCAG AA: ${ratio.toFixed(3)}:1`
	);
}

async function assertImage(name, { width, height, maxBytes }) {
	const path = resolve(dist, name);
	assert.ok(existsSync(path), `${name} is missing`);
	assert.ok(
		statSync(path).size <= maxBytes,
		`${name} exceeds ${maxBytes / 1024} KiB`
	);
	if (width === undefined) return;
	const metadata = await sharp(path).metadata();
	assert.deepEqual(
		[metadata.width, metadata.height],
		[width, height],
		`${name} is not ${width}x${height}`
	);
}

function assertDiscoveryFiles(contentPaths) {
	assert.equal(
		readFileSync(resolve(dist, 'robots.txt'), 'utf8'),
		`User-agent: *\nAllow: /\nSitemap: ${siteUrl}/sitemap.xml\n`,
		'robots.txt content'
	);
	const sitemap = readFileSync(resolve(dist, 'sitemap.xml'), 'utf8');
	const entries = [
		...sitemap.matchAll(
			/<url><loc>([^<]+)<\/loc>(?:<lastmod>(\d{4}-\d{2}-\d{2})<\/lastmod>)?<\/url>/g
		)
	];
	assert.equal(
		entries.length,
		sitemap.match(/<url>/g)?.length,
		'sitemap has a malformed entry'
	);
	const listed = entries.map(([, loc]) => loc).sort();
	assert.equal(
		new Set(listed).size,
		listed.length,
		'sitemap lists a URL twice'
	);
	const built = contentPaths
		.map((path) => `${siteUrl}${routeFor(path)}`)
		.sort();
	// Hidden pages (the error-code pages) are built but stay out of the sitemap.
	assert.ok(
		listed.every((url) => built.includes(url)),
		'sitemap must list only built content pages (no redirects, no 404)'
	);
	for (const route of ['/help/errors/virga/', '/help/display/', '/blog/']) {
		assert.ok(
			!listed.includes(`${siteUrl}${route}`),
			`sitemap must not list ${route}`
		);
	}
	assert.ok(
		listed.includes(`${siteUrl}/`) &&
			listed.includes(`${siteUrl}/servers/`) &&
			listed.includes(`${siteUrl}/installation/`),
		'sitemap misses the home or servers page'
	);
}

async function assertCards(contentPaths) {
	for (const path of contentPaths) {
		const route = routeFor(path);
		if (route === '/') continue;
		await assertImage(`og${route.replace(/\/$/, '')}.jpg`, {
			width: 1200,
			height: 630,
			maxBytes: 300 * 1024
		});
	}
}

async function assertBuildOutput() {
	const all = pageFiles();
	const redirects = all.filter((path) =>
		refreshTarget(readFileSync(path, 'utf8'))
	);
	for (const path of redirects) assertRedirectPage(path);
	const contentPaths = all.filter(
		(path) => !redirects.includes(path) && !path.endsWith('/404.html')
	);
	for (const path of [...contentPaths, resolve(dist, '404.html')])
		assertContentPage(path);

	assertDiscoveryFiles(contentPaths);
	assert.ok(
		existsSync(resolve(dist, 'pagefind/pagefind.js')),
		'Pagefind index is missing'
	);
	await assertImage('AppIcon-128.png', { maxBytes: 32 * 1024 });
	await assertImage('favicon.ico', { maxBytes: 32 * 1024 });
	await assertImage('share-card.jpg', {
		width: 1200,
		height: 630,
		maxBytes: 300 * 1024
	});
	await assertCards(contentPaths);
	assertSignalContrast();
}

// The static card is generated from the bundled hero wallpaper at build time
// and is never committed as artwork. The home page and 404 use it.
await sharp(resolve(dist, 'artwork/amiya-and-perlica-2400.webp'))
	.resize(1200, 630, { fit: 'cover', position: 'centre' })
	.jpeg({ quality: 82, mozjpeg: true })
	.toFile(resolve(dist, 'share-card.jpg'));
await assertBuildOutput();
console.log('post-build assertions passed');
