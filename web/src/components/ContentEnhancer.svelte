<script lang="ts">
	import { onMount } from 'svelte';

	// Progressive enhancement for documentation pages. The markup stays
	// usable without this island: heading anchors navigate, and the TOC links
	// already point at the headings. The island only adds the active-section
	// marker and the copy-link affordance.
	onMount(() => {
		const toc = document.querySelector<HTMLElement>('.content-toc');
		const tocNav = toc?.querySelector<HTMLElement>('nav') ?? null;
		const indicator = toc?.querySelector<HTMLElement>('.toc-indicator');
		const links = tocNav
			? [...tocNav.querySelectorAll<HTMLAnchorElement>('a[href^="#"]')]
			: [];
		const copyStatus = document.querySelector<HTMLElement>('.copy-status');
		let scanFrame: number | undefined;
		let statusTimer: number | undefined;
		let copiedLink: HTMLAnchorElement | undefined;

		function headingId(link: HTMLAnchorElement): string {
			return decodeURIComponent(link.hash.slice(1));
		}

		function setIndicator(link: HTMLAnchorElement | undefined) {
			if (!indicator || !tocNav || !link) {
				if (indicator) indicator.classList.remove('visible');
				return;
			}
			const navBox = tocNav.getBoundingClientRect();
			const linkBox = link.getBoundingClientRect();
			indicator.style.transform = `translateY(${linkBox.top - navBox.top + tocNav.scrollTop}px)`;
			indicator.style.height = `${linkBox.height}px`;
			indicator.classList.add('visible');
		}

		function syncActiveHeading() {
			scanFrame = undefined;
			if (!links.length) return;
			const offset = window.innerHeight * 0.2;
			let active = links[0];
			for (const link of links) {
				const element = document.getElementById(headingId(link));
				if (element && element.getBoundingClientRect().top <= offset) {
					active = link;
				}
			}
			for (const link of links) {
				if (link === active)
					link.setAttribute('aria-current', 'location');
				else link.removeAttribute('aria-current');
			}
			setIndicator(active);

			// Keep the active link inside the TOC's own scroll area, without
			// scrolling the window when the list is in the page flow.
			const activeBox = active.getBoundingClientRect();
			const navBox = tocNav?.getBoundingClientRect();
			if (tocNav && navBox && tocNav.scrollHeight > tocNav.clientHeight) {
				if (activeBox.top < navBox.top) {
					tocNav.scrollTop += activeBox.top - navBox.top;
				} else if (activeBox.bottom > navBox.bottom) {
					tocNav.scrollTop += activeBox.bottom - navBox.bottom;
				}
			}
		}

		function scheduleSync() {
			if (scanFrame !== undefined) return;
			scanFrame = requestAnimationFrame(syncActiveHeading);
		}

		async function copyHeadingLink(event: MouseEvent) {
			if (!(event.target instanceof Element)) return;
			const link = event.target.closest<HTMLAnchorElement>(
				'a[data-heading-link]'
			);
			if (!link) return;
			event.preventDefault();
			const url = new URL(link.href, window.location.href);
			try {
				await navigator.clipboard.writeText(url.href);
				history.replaceState(history.state, '', url);
				if (copiedLink && copiedLink !== link)
					delete copiedLink.dataset.copied;
				copiedLink = link;
				link.dataset.copied = 'true';
				if (copyStatus) copyStatus.textContent = 'Section link copied';
			} catch {
				window.location.hash = link.hash;
				if (copyStatus)
					copyStatus.textContent = 'Unable to copy the section link';
			}
			window.clearTimeout(statusTimer);
			statusTimer = window.setTimeout(() => {
				delete link.dataset.copied;
				copiedLink = undefined;
				if (copyStatus) copyStatus.textContent = '';
			}, 1500);
		}

		window.addEventListener('scroll', scheduleSync, { passive: true });
		window.addEventListener('resize', scheduleSync);
		document.addEventListener('click', copyHeadingLink);
		scheduleSync();

		return () => {
			window.removeEventListener('scroll', scheduleSync);
			window.removeEventListener('resize', scheduleSync);
			document.removeEventListener('click', copyHeadingLink);
			window.clearTimeout(statusTimer);
			if (scanFrame !== undefined) cancelAnimationFrame(scanFrame);
		};
	});
</script>
