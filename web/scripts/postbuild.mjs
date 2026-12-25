import assert from 'node:assert/strict';
import { existsSync, globSync, readFileSync, statSync } from 'node:fs';
import { resolve } from 'node:path';
import sharp from 'sharp';
import { readSources } from '../src/lib/content/sources.ts';
import { normalizeBasePath } from '../src/lib/urls.ts';

const root = resolve(import.meta.dirname, '..');
const dist = resolve(root, 'dist');
const origin = 'https://lumisxh.github.io';
const siteUrl = `${origin}${normalizeBasePath(process.env.BASE_PATH ?? '')}`;
const card = { width: 1200, height: 630, maxKib: 300 };

/** The attributes of every `tag` element in `html`. */
function elements(html, tag) {
	return [...html.matchAll(new RegExp(`<${tag}\\b([^>]*)>`, 'g'))].map(
		([, attributes]) =>
			Object.fromEntries(
				[...attributes.matchAll(/([\w:-]+)="([^"]*)"/g)].map(
					([, name, value]) => [name, value]
				)
			)
	);
}

/** The built file that serves an address below the site, or undefined for other addresses. */
function builtFile(address) {
	if (!address.startsWith(`${siteUrl}/`)) return undefined;
	const path = address.slice(siteUrl.length + 1).replace(/[?#].*$/, '');
	return path === '' || path.endsWith('/') ? `${path}index.html` : path;
}

/** Every built page by its file below `dist`. */
const pages = new Map(
	globSync('**/*.html', { cwd: dist, exclude: ['pagefind/**'] }).map(
		(file) => {
			const html = readFileSync(resolve(dist, file), 'utf8');
			const route = file.replace(/index\.html$/, '');
			const meta = Object.fromEntries(
				elements(html, 'meta').map((element) => [
					element.name ?? element.property ?? element['http-equiv'],
					element.content
				])
			);
			return [
				file,
				{
					html,
					meta,
					url: `${siteUrl}/${route}`,
					ids: new Set(
						[...html.matchAll(/\sid="([^"]+)"/g)].map(
							([, id]) => id
						)
					),
					links: elements(html, 'a'),
					canonicals: elements(html, 'link')
						.filter(({ rel }) => rel === 'canonical')
						.map(({ href }) => href),
					// Only redirect pages have a refresh.
					movedTo: /url=(\S+)/.exec(meta.refresh ?? '')?.[1]
				}
			];
		}
	)
);

function checkRedirect(file, { url, meta, canonicals, movedTo }) {
	const target = new URL(movedTo, url).href;
	assert.ok(
		pages.has(builtFile(target)),
		`${file}: ${target} is not a built page`
	);
	assert.deepEqual(canonicals, [target], `${file}: canonical`);
	assert.equal(
		meta.robots,
		'noindex, max-image-preview:none',
		`${file}: robots`
	);
}

function checkMetadata(file, { html, url, meta, canonicals }) {
	assert.equal(html.match(/<title>[^<]+</g)?.length, 1, `${file}: title`);
	assert.equal(html.match(/<h1\b/g)?.length, 1, `${file}: one h1`);
	assert.deepEqual(canonicals, [url], `${file}: canonical`);
	const staticCard = file === 'index.html' || file === '404.html';
	const image = staticCard
		? `${siteUrl}/share-card.jpg`
		: `${siteUrl}/og/${file.replace(/\/index\.html$/, '')}.jpg`;
	const expected = {
		'og:url': url,
		'og:image': image,
		'og:image:width': String(card.width),
		'og:image:height': String(card.height),
		'twitter:card': 'summary_large_image',
		'twitter:image': image
	};
	for (const [name, value] of Object.entries(expected))
		assert.equal(meta[name], value, `${file}: ${name}`);
	for (const name of [
		'description',
		'og:title',
		'og:description',
		'og:image:alt',
		'twitter:title',
		'twitter:description',
		'twitter:image:alt'
	])
		assert.ok(meta[name], `${file}: ${name} is empty`);
	assert.match(
		meta.robots,
		/max-image-preview:none/,
		`${file}: robots lost max-image-preview:none`
	);
	for (const [, json] of html.matchAll(
		/<script type="application\/ld\+json">([\s\S]*?)<\/script>/g
	))
		assert.doesNotThrow(() => JSON.parse(json), `${file}: JSON-LD`);
}

function checkLinks(file, { url, links }) {
	for (const link of links) {
		if (link.target === '_blank')
			assert.equal(link.rel, 'noopener noreferrer', `${file}: rel`);
		const target = new URL(link.href, url);
		if (target.origin !== origin) continue;
		const built = builtFile(target.href);
		assert.ok(
			built && existsSync(resolve(dist, built)),
			`${file}: ${link.href} is not built`
		);
		const anchor = decodeURIComponent(target.hash.slice(1));
		if (anchor)
			assert.ok(
				pages.get(built)?.ids.has(anchor),
				`${file}: ${link.href} has no such heading`
			);
	}
}

/** The site and rail navigation mark the current page "page" and only its ancestors "location". */
function checkCurrentLinks(file, { html, url }) {
	for (const [navigation] of html.matchAll(
		/<nav\b[^>]*aria-label="(?:Site|Site menu|Documentation sections)"[\s\S]*?<\/nav>/g
	)) {
		for (const link of elements(navigation, 'a')) {
			const target = new URL(link.href, url).href;
			const expected =
				target === url
					? 'page'
					: url.startsWith(target)
						? 'location'
						: undefined;
			assert.equal(
				link['aria-current'],
				expected,
				`${file}: aria-current of ${link.href}`
			);
		}
	}
}

function checkDiscovery(contentUrls) {
	assert.equal(
		readFileSync(resolve(dist, 'robots.txt'), 'utf8'),
		`User-agent: *\nAllow: /\nSitemap: ${siteUrl}/sitemap.xml\n`,
		'robots.txt'
	);
	const listed = [
		...readFileSync(resolve(dist, 'sitemap.xml'), 'utf8').matchAll(
			/<loc>([^<]+)<\/loc>/g
		)
	].map(([, url]) => url);
	assert.equal(new Set(listed).size, listed.length, 'sitemap repeats a page');
	for (const url of listed)
		assert.ok(contentUrls.includes(url), `sitemap lists ${url}`);
	// Hidden pages are built but stay out of the sitemap.
	for (const { route, metadata } of readSources())
		assert.ok(
			!metadata.hidden || !listed.includes(`${siteUrl}${route}`),
			`sitemap lists the hidden page ${route}`
		);
	for (const route of ['/', '/servers/', '/installation/'])
		assert.ok(
			listed.includes(`${siteUrl}${route}`),
			`sitemap misses ${route}`
		);
	assert.ok(existsSync(resolve(dist, 'pagefind/pagefind.js')), 'Pagefind');
}

async function checkImage(name, { width, height, maxKib }) {
	const path = resolve(dist, name);
	assert.ok(
		statSync(path).size <= maxKib * 1024,
		`${name}: over ${maxKib} KiB`
	);
	if (!width) return;
	const metadata = await sharp(path).metadata();
	assert.deepEqual(
		[metadata.width, metadata.height],
		[width, height],
		`${name}: size`
	);
}

/** WCAG relative luminance of a `#rrggbb` color. */
function luminance(hex) {
	const [red, green, blue] = [1, 3, 5].map((offset) => {
		const channel = parseInt(hex.slice(offset, offset + 2), 16) / 255;
		return channel <= 0.03928
			? channel / 12.92
			: ((channel + 0.055) / 1.055) ** 2.4;
	});
	return 0.2126 * red + 0.7152 * green + 0.0722 * blue;
}

function checkAccentContrast() {
	const theme = readFileSync(resolve(root, 'src/styles/theme.css'), 'utf8');
	const [background, ink] = ['bg', 'accent-ink'].map((name) => {
		const color = new RegExp(`--color-${name}:\\s*(#[0-9a-f]{6});`).exec(
			theme
		);
		assert.ok(color, `theme token --color-${name} must be a hex color`);
		return luminance(color[1]);
	});
	const ratio = (ink + 0.05) / (background + 0.05);
	assert.ok(ratio >= 4.5, `accent-ink contrast is ${ratio.toFixed(2)}:1`);
}

// The home page and the 404 page share a card that shows the hero artwork alone.
await sharp(resolve(dist, 'artwork/amiya-and-perlica-2400.webp'))
	.resize(card.width, card.height, { fit: 'cover' })
	.jpeg({ quality: 82, mozjpeg: true })
	.toFile(resolve(dist, 'share-card.jpg'));

const contentUrls = [];
for (const [file, page] of pages) {
	if (page.movedTo) {
		checkRedirect(file, page);
		continue;
	}
	checkMetadata(file, page);
	checkLinks(file, page);
	checkCurrentLinks(file, page);
	await checkImage(builtFile(page.meta['og:image']), card);
	if (file !== '404.html') contentUrls.push(page.url);
}
checkDiscovery(contentUrls);
await checkImage('AppIcon-128.png', { maxKib: 32 });
await checkImage('favicon.ico', { maxKib: 32 });
checkAccentContrast();
console.log(`post-build checks passed for ${pages.size} pages`);
