import svelte from '@astrojs/svelte';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'astro/config';

import { normalizeBasePath } from './src/lib/urls.ts';

export default defineConfig({
	site: 'https://lumisxh.github.io',
	// GitHub Pages serves the site under the repository path. The deploy workflow
	// sets BASE_PATH; local builds serve from the root.
	base: normalizeBasePath(process.env.BASE_PATH ?? '') || '/',
	output: 'static',
	// The Astro default ('jsx') deletes every space that falls on a line break,
	// also between text and an inline link or code span.
	compressHTML: true,
	integrations: [svelte()],
	vite: {
		plugins: [tailwindcss()]
	}
});
