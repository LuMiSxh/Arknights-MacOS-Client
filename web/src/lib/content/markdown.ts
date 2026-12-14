import { Marked, type RendererObject, type Token, type Tokens } from 'marked';
import {
	gfmHeadingId,
	getHeadingList,
	resetHeadings
} from 'marked-gfm-heading-id';
import { repositoryUrl, resolveBasePath } from '../site.js';
import type { Heading } from './types.js';
import { escapeHtml } from './html.js';
import { parseShareChart, renderShareChart } from './share-chart.js';
import {
	parseContactCallout,
	renderContactCallout
} from './contact-callout.js';

export interface MarkdownLinkContext {
	source: string;
	resolve: (href: string, source: string) => string | undefined;
}

export interface RenderedMarkdown {
	html: string;
	headings: Heading[];
}

const SAFE_EXTERNAL_LINK = /^(?:https:|mailto:)/i;
const SAFE_EXTERNAL_IMAGE = /^https:/i;
const HTML_COMMENT = /^\s*<!--[\s\S]*?-->\s*$/;
// Raw HTML is escaped by default. Only these bare tags pass through so Markdown can
// hold collapsible developer notes. Attributes stay escaped, so no markup injection.
const DISCLOSURE_TAG = /&lt;(\/?)(details|summary)&gt;/g;
const ALERT_MARKER = /^<p>\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:\r?\n)?/;
const ALERT_LABELS = {
	NOTE: 'Note',
	TIP: 'Tip',
	IMPORTANT: 'Important',
	WARNING: 'Warning',
	CAUTION: 'Caution'
} as const;
const CHANGELOG_SOURCE = 'CHANGELOG.md';
const buildBasePath = resolveBasePath('');

function safeExternalHref(href: string, pattern: RegExp): string | undefined {
	if (pattern.test(href)) return href;
	if (href.startsWith('#')) return href;
	return undefined;
}

function isUnsupportedHref(href: string, allowedScheme: RegExp): boolean {
	return (
		href.startsWith('//') ||
		(/^[a-z][a-z\d+.-]*:/i.test(href) && !allowedScheme.test(href))
	);
}

function renderInline(
	renderer: { parser: { parseInline(tokens: Token[]): string } },
	tokens: Token[]
): string {
	return renderer.parser.parseInline(tokens);
}

function renderTable(
	this: { parser: { parseInline(tokens: Token[]): string } },
	token: Tokens.Table
): string {
	const renderCell = (cell: Tokens.TableCell): string => {
		const tag = cell.header ? 'th' : 'td';
		const align = cell.align ? ` align="${cell.align}"` : '';
		return `<${tag}${align}>${this.parser.parseInline(cell.tokens)}</${tag}>\n`;
	};
	const renderRow = (cells: Tokens.TableCell[]): string =>
		`<tr>\n${cells.map(renderCell).join('')}</tr>\n`;
	const header = renderRow(token.header);
	const rows = token.rows.map(renderRow).join('');
	const body = rows ? `<tbody>${rows}</tbody>` : '';
	return `<div class="table-frame"><table>\n<thead>\n${header}</thead>\n${body}</table>\n</div>\n`;
}

function renderLink(
	this: { parser: { parseInline(tokens: Token[]): string } },
	token: Tokens.Link,
	context: MarkdownLinkContext
): string {
	const href = isUnsupportedHref(token.href, SAFE_EXTERNAL_LINK)
		? undefined
		: (context.resolve(token.href, context.source) ??
			safeExternalHref(token.href, SAFE_EXTERNAL_LINK));
	const label = renderInline(this, token.tokens);
	if (!href) return label;

	const isExternal = SAFE_EXTERNAL_LINK.test(href);
	const attributes = [
		`href="${escapeHtml(href)}"`,
		token.title ? `title="${escapeHtml(token.title)}"` : '',
		isExternal ? 'target="_blank"' : '',
		isExternal ? 'rel="noopener noreferrer"' : ''
	]
		.filter(Boolean)
		.join(' ');
	return `<a ${attributes}>${label}</a>`;
}

function renderImage(
	token: Tokens.Image,
	context: MarkdownLinkContext
): string {
	const href = isUnsupportedHref(token.href, SAFE_EXTERNAL_IMAGE)
		? undefined
		: (context.resolve(token.href, context.source) ??
			safeExternalHref(token.href, SAFE_EXTERNAL_IMAGE));
	if (!href) return escapeHtml(token.text);
	const title = token.title ? ` title="${escapeHtml(token.title)}"` : '';
	return `<img src="${escapeHtml(href)}" alt="${escapeHtml(token.text)}"${title} loading="lazy">`;
}

/**
 * Release headings use Keep a Changelog reference syntax: `## [1.0.5] - 2026-12-08`.
 * Reference definitions are not kept for every version, so flatten the heading
 * to plain text and link each version to its GitHub tag. Heading ids come from
 * the text, so they stay the same.
 */
function linkChangelogHeading(token: Token): void {
	if (token.type !== 'heading' || !token.tokens) return;
	const tokens = token.tokens.flatMap(plainChangelogToken);
	const [first, ...rest] = tokens;
	const version =
		first?.type === 'text'
			? /^\d+\.\d+\.\d+/.exec(first.text)?.[0]
			: undefined;
	if (token.depth !== 2 || !first || !version) {
		token.tokens = tokens;
		return;
	}
	const versionText: Tokens.Text = {
		type: 'text',
		raw: version,
		text: version
	};
	const link: Tokens.Link = {
		type: 'link',
		raw: version,
		href: `${repositoryUrl}/releases/tag/v${version}`,
		title: null,
		text: version,
		tokens: [versionText]
	};
	const tail = (first as Tokens.Text).text.slice(version.length);
	token.tokens = [link, { type: 'text', raw: tail, text: tail }, ...rest];
}

function plainChangelogToken(token: Token): Token[] {
	if (token.type === 'link' && token.tokens)
		return token.tokens.flatMap(plainChangelogToken);
	if (token.type === 'text')
		return [{ ...token, text: token.text.replace(/[[\]]/g, '') }];
	return [token];
}

function addHeadingLinks(html: string): string {
	return html.replace(
		/<h([2-6]) id="([^"]+)">([\s\S]*?)<\/h\1>/g,
		(_match, level: string, id: string, content: string) =>
			`<h${level} id="${id}">${content}<a class="heading-link" href="#${id}" data-heading-link data-pagefind-ignore aria-label="Copy link to this section" title="Copy link to this section">#</a></h${level}>`
	);
}

export function renderMarkdown(
	source: string,
	input: string,
	context: MarkdownLinkContext
): RenderedMarkdown {
	const renderer: RendererObject = {
		html: ({ text }) =>
			HTML_COMMENT.test(text)
				? ''
				: escapeHtml(text).replace(DISCLOSURE_TAG, '<$1$2>'),
		table: renderTable,
		blockquote(token) {
			const rendered = this.parser.parse(token.tokens);
			const match = ALERT_MARKER.exec(rendered);
			if (!match) return `<blockquote>${rendered}</blockquote>`;

			const kind = match[1] as keyof typeof ALERT_LABELS;
			const body = rendered
				.replace(ALERT_MARKER, '<p>')
				.replace(/^<p><\/p>\s*/, '');
			return `<aside class="markdown-alert markdown-alert-${kind.toLowerCase()}" role="note"><p class="markdown-alert-title">${ALERT_LABELS[kind]}</p>${body}</aside>`;
		},
		link(token) {
			return renderLink.call(this, token, context);
		},
		image(token) {
			return renderImage(token, context);
		},
		code({ text, lang }) {
			const language = lang?.trim().toLowerCase();
			if (language === 'mermaid') {
				return `<div class="mermaid-shell" data-mermaid><pre><code>${escapeHtml(text)}</code></pre></div>`;
			}
			if (language === 'chart') {
				return `<div class="chart-shell" data-chart><p class="chart-status">Loading chart…</p><pre hidden data-pagefind-ignore><code>${escapeHtml(text)}</code></pre></div>`;
			}
			if (language === 'share-chart') {
				return renderShareChart(parseShareChart(source, text));
			}
			if (language === 'contact') {
				return renderContactCallout(parseContactCallout(source, text));
			}
			const className = language
				? ` class="language-${escapeHtml(language)}"`
				: '';
			return `<pre><code${className}>${escapeHtml(text)}\n</code></pre>`;
		}
	};

	const parser = new Marked({
		gfm: true,
		renderer
	});
	parser.use(gfmHeadingId());
	if (source === CHANGELOG_SOURCE)
		parser.use({ walkTokens: linkChangelogHeading });
	resetHeadings();
	const html = addHeadingLinks(parser.parse(input, { async: false }));
	const headings = getHeadingList().map(({ level, raw, id }) => ({
		level,
		text: raw,
		id
	}));

	return { html, headings };
}

export function siteHref(route: string): string {
	return `${buildBasePath}${route.startsWith('/') ? route : `/${route}`}`;
}

export function collectMarkdownLinks(input: string): string[] {
	const links: string[] = [];
	const tokens = new Marked({ gfm: true }).lexer(input);

	function visit(items: Token[]): void {
		for (const token of items) {
			if (token.type === 'link' || token.type === 'image')
				links.push(token.href);
			if ('tokens' in token && Array.isArray(token.tokens))
				visit(token.tokens);
			if (token.type === 'list' && token.items) {
				for (const item of token.items) visit(item.tokens);
			}
		}
	}

	visit(tokens);
	return links;
}
