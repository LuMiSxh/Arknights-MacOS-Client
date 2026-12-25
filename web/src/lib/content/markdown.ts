import { Marked, type Token, type Tokens } from 'marked';
import {
	gfmHeadingId,
	getHeadingList,
	resetHeadings
} from 'marked-gfm-heading-id';
import { repositoryUrl } from '../site.ts';
import { escapeHtml, renderChart, renderContact } from './blocks.ts';
import type { Heading } from './types.ts';

const HTML_COMMENT = /^\s*<!--[\s\S]*?-->\s*$/;
// Raw HTML is escaped by default. Only these bare tags pass through so Markdown can
// hold collapsible developer notes. Attributes stay escaped, so no markup injection.
const DISCLOSURE_TAG = /&lt;(\/?)(details|summary)&gt;/g;
const ALERT_MARKER = /^<p>\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\](?:\r?\n)?/;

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

/**
 * `resolve` turns the target of a link or an image into the address on the
 * website, and throws when the target is unsafe or does not exist.
 */
export function renderMarkdown(
	source: string,
	input: string,
	resolve: (href: string) => string
): { html: string; headings: Heading[] } {
	const parser = new Marked({
		gfm: true,
		renderer: {
			html: ({ text }) =>
				HTML_COMMENT.test(text)
					? ''
					: escapeHtml(text).replace(DISCLOSURE_TAG, '<$1$2>'),
			blockquote({ tokens }) {
				const rendered = this.parser.parse(tokens);
				const kind = ALERT_MARKER.exec(rendered)?.[1];
				if (!kind) return `<blockquote>${rendered}</blockquote>`;
				const body = rendered
					.replace(ALERT_MARKER, '<p>')
					.replace(/^<p><\/p>\s*/, '');
				const label = `${kind[0]}${kind.slice(1).toLowerCase()}`;
				return `<aside class="markdown-alert markdown-alert-${kind.toLowerCase()}" role="note"><p class="markdown-alert-title">${label}</p>${body}</aside>`;
			},
			link({ href, tokens }) {
				const target = resolve(href);
				const isolation = /^https:|^mailto:/i.test(target)
					? ' target="_blank" rel="noopener noreferrer"'
					: '';
				return `<a href="${escapeHtml(target)}"${isolation}>${this.parser.parseInline(tokens)}</a>`;
			},
			image: ({ href, text }) =>
				`<img src="${escapeHtml(resolve(href))}" alt="${escapeHtml(text)}" loading="lazy">`,
			code({ text, lang }) {
				if (lang === 'chart') return renderChart(source, text);
				if (lang === 'contact') return renderContact(source, text);
				const block = `<pre><code>${escapeHtml(text)}\n</code></pre>`;
				return lang === 'mermaid'
					? `<div class="mermaid-shell" data-mermaid>${block}</div>`
					: block;
			}
		}
	});
	parser.use(gfmHeadingId());
	if (source === 'CHANGELOG.md')
		parser.use({ walkTokens: linkChangelogHeading });
	resetHeadings();
	const html = addHeadingLinks(parser.parse(input, { async: false }))
		.replaceAll('<table>', '<div class="table-frame"><table>')
		.replaceAll('</table>', '</table></div>');
	const headings = getHeadingList().map(({ level, raw, id }) => ({
		level,
		text: raw,
		id
	}));
	return { html, headings };
}
