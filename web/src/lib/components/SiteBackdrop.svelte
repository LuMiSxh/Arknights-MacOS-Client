<script lang="ts">
	import { asset } from '$app/paths';
	import { prefersReducedMotion } from 'svelte/motion';

	type Props = {
		/** Documentation pages draw the artwork's tones as CSS gradients and load no image. */
		blurred?: boolean;
	};

	let { blurred = false }: Props = $props();
	let scrollY = $state(0);
	// Slow parallax: the artwork drifts up at a fraction of the scroll speed.
	const drift = $derived(prefersReducedMotion.current ? 0 : scrollY * -0.12);

	// Commissioned artwork; the repository bundles only this and the launcher fallback (see CLAUDE.md).
	const widths = [960, 1600, 2400];
	const file = (width: number, format: string) =>
		asset(`/artwork/amiya-and-perlica-${width}.${format}`);
	const srcset = (format: string) =>
		widths.map((width) => `${file(width, format)} ${width}w`).join(', ');
	// The sharp copy always spans the full window width and is never cropped at the sides.
	const sizes = '100vw';
</script>

<svelte:window bind:scrollY />

<div class="site-backdrop" class:blurred aria-hidden="true">
	{#if !blurred}
		<img class="backdrop-fill" src={file(960, 'webp')} alt="" />
		<picture>
			<source type="image/avif" srcset={srcset('avif')} {sizes} />
			<source type="image/webp" srcset={srcset('webp')} {sizes} />
			<img
				class="backdrop-art"
				src={file(1600, 'webp')}
				alt=""
				width="1600"
				height="900"
				fetchpriority="high"
				style:translate={`0 ${drift}px`}
			/>
		</picture>
	{/if}
</div>

<style>
	.site-backdrop {
		position: fixed;
		inset: 0;
		z-index: -1;
		overflow: hidden;
		background: var(--site-bg);
		pointer-events: none;
	}

	/* Blurred copy fills whatever the uncropped artwork leaves uncovered. */
	.backdrop-fill {
		position: absolute;
		inset: -5%;
		width: 110%;
		height: 110%;
		object-fit: cover;
		filter: blur(48px) brightness(0.45) saturate(1.2);
	}

	/* Runs under the glass top bar, as the client artwork runs under the title bar. */
	.backdrop-art {
		position: absolute;
		top: 0;
		left: 0;
		width: 100%;
		height: auto;
		mask-image: linear-gradient(
			to bottom,
			#000 calc(100% - 9rem),
			transparent
		);
	}

	/* Narrow screens show a short strip; the top bar would hide the faces. Matches the home
	   page's narrow hero breakpoint. */
	@media (max-width: 760px) {
		.backdrop-art {
			top: var(--top-bar-height);
		}
	}

	/* Docs pages skip the image: accent and chart tones over the page background. */
	.blurred {
		background:
			radial-gradient(
				60% 50% at 18% 12%,
				color-mix(in srgb, var(--site-accent-fill) 20%, transparent),
				transparent 70%
			),
			radial-gradient(
				55% 60% at 88% 88%,
				color-mix(in srgb, var(--site-chart-3) 14%, transparent),
				transparent 72%
			),
			var(--site-bg);
	}

	@media (prefers-reduced-transparency: reduce) {
		.backdrop-fill {
			display: none;
		}
	}

	@media (forced-colors: active) {
		.site-backdrop {
			display: none;
		}
	}
</style>
