<script lang="ts">
	import { onMount } from 'svelte';

	let { route }: { route: string } = $props();

	// Mermaid is large, so the import stays inside the island: only pages
	// with `data-mermaid` blocks load it.
	onMount(() => {
		let cancelled = false;
		const sources = new Map<HTMLElement, string>();
		const cleanups: Array<() => void> = [];

		function closeDialog(event: Event): void {
			if (!(event.target instanceof HTMLDialogElement)) return;
			const shell = event.target.closest('.mermaid-shell');
			const button =
				shell?.querySelector<HTMLButtonElement>('.diagram-rendered');
			const svg = event.target.querySelector('svg');
			if (button && svg) button.insertBefore(svg, button.firstChild);
			button?.setAttribute('aria-expanded', 'false');
			button?.setAttribute('aria-label', 'Expand diagram');
			button?.focus();
		}

		function toggle(event: MouseEvent): void {
			if (!(event.target instanceof Element)) return;
			const close = event.target.closest<HTMLButtonElement>(
				'.diagram-dialog-close'
			);
			if (close) {
				close.closest<HTMLDialogElement>('.diagram-dialog')?.close();
				return;
			}
			const dialogTarget =
				event.target.closest<HTMLDialogElement>('.diagram-dialog');
			if (dialogTarget) {
				if (event.target === dialogTarget) dialogTarget.close();
				return;
			}
			const button =
				event.target.closest<HTMLButtonElement>('.diagram-rendered');
			const shell = button?.closest<HTMLElement>('.mermaid-shell');
			const dialog =
				shell?.querySelector<HTMLDialogElement>('.diagram-dialog');
			const content = dialog?.querySelector<HTMLElement>(
				'.diagram-dialog-content'
			);
			const svg = button?.querySelector('svg');
			if (!button || !dialog || !content || !svg) return;
			content.append(svg);
			button.setAttribute('aria-expanded', 'true');
			button.setAttribute('aria-label', 'Close diagram');
			dialog.showModal();
		}

		async function render(): Promise<void> {
			const blocks = [
				...document.querySelectorAll<HTMLElement>(
					'.mermaid-shell[data-mermaid]'
				)
			];
			if (!blocks.length) return;

			const { default: mermaid } = await import('mermaid');
			if (cancelled) return;
			const accent =
				getComputedStyle(document.documentElement)
					.getPropertyValue('--accent-context')
					.trim() || '#9aa0a8';
			mermaid.initialize({
				startOnLoad: false,
				securityLevel: 'strict',
				theme: 'base',
				themeVariables: {
					background: '#15161a',
					primaryColor: '#1b1c20',
					primaryTextColor: '#f2f3f5',
					primaryBorderColor: accent,
					secondaryColor: '#1b1c20',
					tertiaryColor: '#0b0c0e',
					lineColor: '#a1a6ae',
					edgeLabelBackground: '#15161a',
					clusterBkg: '#15161a',
					clusterBorder: '#2a2c31'
				}
			});

			for (const [index, block] of blocks.entries()) {
				const source = block.querySelector('code')?.textContent?.trim();
				if (!source) continue;
				sources.set(block, block.innerHTML);
				try {
					const id = `diagram-${index}-${route.replace(/[^a-z0-9]/gi, '-')}`;
					const result = await mermaid.render(id, source);
					if (cancelled) return;
					block.innerHTML = `<button class="diagram-rendered" type="button" aria-expanded="false" aria-label="Expand diagram">${result.svg}<span class="diagram-hint" aria-hidden="true">Expand</span></button><dialog class="diagram-dialog" aria-label="Expanded diagram"><button class="diagram-dialog-close" type="button" autofocus>Close diagram</button><div class="diagram-dialog-content"></div></dialog>`;
					const dialog =
						block.querySelector<HTMLDialogElement>(
							'.diagram-dialog'
						);
					if (dialog) {
						dialog.addEventListener('close', closeDialog);
						cleanups.push(() =>
							dialog.removeEventListener('close', closeDialog)
						);
					}
					result.bindFunctions?.(block);
				} catch {
					const fallback = sources.get(block);
					if (fallback) block.innerHTML = fallback;
					block.dataset.diagramError = 'true';
				}
			}
		}

		document.addEventListener('click', toggle);
		void render();
		return () => {
			cancelled = true;
			document.removeEventListener('click', toggle);
			for (const cleanup of cleanups) cleanup();
		};
	});
</script>
