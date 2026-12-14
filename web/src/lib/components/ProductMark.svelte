<script lang="ts">
	type Props = {
		href: string;
		iconUrl: string;
	};

	let { href, iconUrl }: Props = $props();
</script>

<a class="product-mark" {href} aria-label="Arknights Client home">
	<img src={iconUrl} alt="" width="36" height="36" />
	<span>Arknights Client</span>
</a>

<style>
	.product-mark {
		display: inline-flex;
		min-height: var(--site-touch-target);
		align-items: center;
		gap: var(--site-space-3);
		color: var(--site-text-primary);
		font-family: var(--site-font-display);
		font-size: 0.9375rem;
		font-weight: 600;
		letter-spacing: -0.01em;
		line-height: 1;
		white-space: nowrap;
		text-decoration: none;
	}

	/* The icon is full bleed; the radius follows the macOS squircle at this size. */
	img {
		width: 2.25rem;
		height: 2.25rem;
		border-radius: 22.5%;
		box-shadow:
			0 0 0 1px var(--site-hairline),
			0 2px 8px rgb(0 0 0 / 0.35);
	}

	/* Phones share the bar with the Download and Menu buttons. */
	@media (max-width: 420px) {
		.product-mark {
			gap: var(--site-space-2);
			font-size: 0.875rem;
		}

		img {
			width: 2rem;
			height: 2rem;
		}
	}

	/* The link's aria-label still names the product when only the icon fits. */
	@media (max-width: 380px) {
		span {
			display: none;
		}
	}
</style>
