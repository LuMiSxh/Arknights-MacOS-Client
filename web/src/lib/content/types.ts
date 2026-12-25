export type SiteRoute = `/${string}`;

export interface DocumentMetadata {
	title: string;
	description: string;
	order: number;
	hidden: boolean;
	toc: boolean;
	code?: string;
}

/** A published Markdown file. */
export interface SourceDocument {
	/** Repository path, such as `docs/help/faq.md`. */
	source: string;
	route: SiteRoute;
	metadata: DocumentMetadata;
	body: string;
}

export interface Heading {
	level: number;
	text: string;
	id: string;
}

export interface ContentNode extends DocumentMetadata {
	source: string;
	route: SiteRoute;
	html: string;
	headings: Heading[];
	/** The pages directly below this route, in reading order. */
	children: ContentNode[];
}

export interface InlineSegment {
	text: string;
	strong: boolean;
}

export interface ReleaseNote {
	version: string;
	date: string;
	/** The first change of the release. */
	highlight: InlineSegment[];
}
