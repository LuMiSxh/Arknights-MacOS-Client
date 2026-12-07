<script lang="ts">
	import { resolve } from '$app/paths';
	import PageMetadata from './PageMetadata.svelte';
	import type { SiteRoute } from '$lib/content/types.js';

	let { target }: { target: SiteRoute } = $props();
	const href = $derived(resolve(target));
</script>

<!-- postbuild.mjs recognizes redirect pages by the refresh meta tag. -->
<PageMetadata
	title="Page moved · Arknights Client"
	description="This page moved to a new address."
	path={target}
	robots="noindex"
/>
<svelte:head>
	<meta http-equiv="refresh" content={`0; url=${href}`} />
</svelte:head>

<article class="content-copy">
	<h1>This page moved</h1>
	<p><a {href}>Continue to the new page.</a></p>
</article>
