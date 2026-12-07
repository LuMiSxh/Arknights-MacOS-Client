<script lang="ts">
	import type { PageProps } from './$types';
	import ContentView from '$lib/components/ContentView.svelte';
	import RedirectNotice from '$lib/components/RedirectNotice.svelte';

	let { data }: PageProps = $props();
</script>

{#if 'redirect' in data}
	<RedirectNotice target={data.redirect} />
{:else}
	<ContentView
		content={data.content}
		neighbors={data.neighbors}
		breadcrumbs={data.breadcrumbs}
	/>
{/if}
