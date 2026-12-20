<script lang="ts">
	import { base } from '$app/paths';
	import { absoluteSiteUrl, resolveBasePath } from '$lib/site.js';

	interface Props {
		title: string;
		description: string;
		path: string;
		robots?: string;
		ogType?: 'website' | 'article' | undefined;
		publishedTime?: string | undefined;
	}

	let {
		title,
		description,
		path,
		robots,
		ogType = 'website',
		publishedTime
	}: Props = $props();
	const configuredBasePath = resolveBasePath(base);

	const canonicalUrl = $derived(absoluteSiteUrl(path, configuredBasePath));
	const socialImageUrl = $derived(
		absoluteSiteUrl('/share-card.jpg', configuredBasePath)
	);
	const socialImageAlt =
		'Arknights Client share image: commissioned artwork of Amiya and Perlica';
	// The owner opted out of search thumbnails; og:image still serves social links.
	const robotsContent = $derived(
		[robots, 'max-image-preview:none'].filter(Boolean).join(', ')
	);
</script>

<svelte:head>
	<title>{title}</title>
	<meta name="description" content={description} />
	<meta name="robots" content={robotsContent} />
	<link rel="canonical" href={canonicalUrl} />
	<meta property="og:type" content={ogType} />
	{#if publishedTime}
		<meta property="article:published_time" content={publishedTime} />
	{/if}
	<meta property="og:site_name" content="Arknights Client" />
	<meta property="og:locale" content="en_US" />
	<meta property="og:title" content={title} />
	<meta property="og:description" content={description} />
	<meta property="og:url" content={canonicalUrl} />
	<meta property="og:image" content={socialImageUrl} />
	<meta property="og:image:width" content="1200" />
	<meta property="og:image:height" content="630" />
	<meta property="og:image:alt" content={socialImageAlt} />
	<meta name="twitter:card" content="summary_large_image" />
	<meta name="twitter:title" content={title} />
	<meta name="twitter:description" content={description} />
	<meta name="twitter:image" content={socialImageUrl} />
	<meta name="twitter:image:alt" content={socialImageAlt} />
</svelte:head>
