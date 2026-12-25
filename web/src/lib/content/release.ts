import type { InlineSegment, ReleaseNote } from './types.ts';

const RELEASE_SECTION =
	/^## \[(\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?)\] - (\d{4}-\d{2}-\d{2})[ \t]*$([\s\S]*?)(?=^## |(?![\s\S]))/m;

/**
 * Reads the newest released section, or returns undefined before the first
 * release. **Unreleased** does not match the heading pattern.
 */
export function readLatestRelease(markdown: string): ReleaseNote | undefined {
	const [, version, date, body = ''] = RELEASE_SECTION.exec(markdown) ?? [];
	if (!version || !date) return undefined;
	const [first = ''] = ['Added', 'Changed', 'Fixed'].flatMap(
		(category) => firstItem(body, category) ?? []
	);
	return { version, date, highlight: inlineSegments(first) };
}

/** The first bullet below `### category`, with its wrapped lines joined. */
function firstItem(body: string, category: string): string | undefined {
	const [, section = ''] = body.split(
		new RegExp(`^### ${category}[ \\t]*$`, 'm')
	);
	const [items = ''] = section.split(/^##/m);
	return /^- (.*(?:\n[ \t]+\S.*)*)/m.exec(items)?.[1]?.replace(/\s+/g, ' ');
}

/** Splits **bold** runs from plain text. Links keep their label; code keeps its text. */
function inlineSegments(markdown: string): InlineSegment[] {
	return markdown
		.replace(/\[([^\]]+)\]\([^)]+\)/g, '$1')
		.replace(/`([^`]+)`/g, '$1')
		.split('**')
		.map((text, index) => ({ text, strong: index % 2 === 1 }))
		.filter((segment) => segment.text !== '');
}
