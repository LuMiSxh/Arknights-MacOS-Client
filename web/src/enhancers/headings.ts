// Marks the section in view in the table of contents, and copies heading links.
// The page works without this script: every link already points at its heading.

const list = document.querySelector<HTMLElement>('[data-toc]');
const sections = [
	...(list?.querySelectorAll<HTMLAnchorElement>('a') ?? [])
].flatMap((link) => {
	const heading = document.getElementById(
		decodeURIComponent(link.hash.slice(1))
	);
	return heading ? [{ link, heading }] : [];
});

// The entry that was followed stays marked while the page rests where its link leads. Near
// the end of the page, its heading cannot come up far enough to be found by position.
let followed:
	{ section: (typeof sections)[number]; closest: number } | undefined;

/** How far the page is from the place that a link to `heading` leads to. */
function distanceTo(heading: HTMLElement): number {
	const page = document.documentElement;
	const start =
		window.scrollY +
		heading.getBoundingClientRect().top -
		parseFloat(getComputedStyle(page).scrollPaddingTop);
	const end = page.scrollHeight - window.innerHeight;
	return Math.abs(Math.max(0, Math.min(start, end)) - window.scrollY);
}

/** The followed entry once the page is there. Any scroll away from it ends the mark. */
function followedSection(): (typeof sections)[number] | undefined {
	if (!followed) return undefined;
	const distance = distanceTo(followed.section.heading);
	if (distance > followed.closest + 1) {
		followed = undefined;
		return undefined;
	}
	followed.closest = Math.min(followed.closest, distance);
	return distance <= 1 ? followed.section : undefined;
}

/** How far below the top of the window a heading starts to count as the current one. */
function markerOffset(): number {
	const start = window.innerHeight * 0.2;
	const last = sections.at(-1);
	if (!last) return start;
	const end = document.documentElement.scrollHeight - window.innerHeight;
	const rest = end - window.scrollY;
	// The page can end before the last heading comes this far up. The line then sinks
	// over the last part of the way and meets that heading at the end of the page.
	const sink = last.heading.getBoundingClientRect().top + rest - start;
	const way = Math.min(end, window.innerHeight);
	if (sink <= 0 || rest >= way) return start;
	return start + (sink + 1) * (1 - rest / way);
}

function markActiveSection(): void {
	const offset = markerOffset();
	const active =
		followedSection() ??
		sections.findLast(
			({ heading }) => heading.getBoundingClientRect().top <= offset
		) ??
		sections[0];
	if (!list || !active) return;
	for (const { link } of sections) {
		if (link === active.link) link.setAttribute('aria-current', 'location');
		else link.removeAttribute('aria-current');
	}
	// Keep the link inside the list's own scroll area. scrollIntoView would also move the page.
	const { offsetTop: top, offsetHeight: height } = active.link;
	if (top < list.scrollTop) list.scrollTop = top;
	else if (top + height > list.scrollTop + list.clientHeight)
		list.scrollTop = top + height - list.clientHeight;
}

if (sections.length > 0) {
	let frame: number | undefined;
	const schedule = () => {
		frame ??= requestAnimationFrame(() => {
			frame = undefined;
			markActiveSection();
		});
	};
	window.addEventListener('scroll', schedule, { passive: true });
	window.addEventListener('resize', schedule);
	list?.addEventListener('click', ({ target }) => {
		const section = sections.find(({ link }) => link === target);
		followed = section && { section, closest: Infinity };
		schedule();
	});
	schedule();
}

const announcer = document.querySelector<HTMLElement>('[data-copy-status]');
let reset: number | undefined;

async function copyLink(link: HTMLAnchorElement): Promise<void> {
	let message = 'Section link copied';
	try {
		await navigator.clipboard.writeText(link.href);
		link.dataset.copied = 'true';
	} catch {
		// The browser refuses clipboard access: follow the link instead.
		window.location.hash = link.hash;
		message = 'Unable to copy the section link';
	}
	if (announcer) announcer.textContent = message;
	window.clearTimeout(reset);
	reset = window.setTimeout(() => {
		for (const copied of document.querySelectorAll('[data-copied]'))
			copied.removeAttribute('data-copied');
		if (announcer) announcer.textContent = '';
	}, 1500);
}

document.addEventListener('click', (event) => {
	if (!(event.target instanceof Element)) return;
	const link = event.target.closest<HTMLAnchorElement>(
		'a[data-heading-link]'
	);
	if (!link) return;
	event.preventDefault();
	void copyLink(link);
});
