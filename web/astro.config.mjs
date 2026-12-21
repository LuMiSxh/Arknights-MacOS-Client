import svelte from '@astrojs/svelte';
import tailwindcss from '@tailwindcss/vite';
import { defineConfig } from 'astro/config';

// GitHub Pages serves the site under the repository path. The deploy workflow
// sets BASE_PATH; local builds serve from the root.
const basePath = process.env.BASE_PATH
	? `/${process.env.BASE_PATH.replace(/^\/+|\/+$/g, '')}`
	: '/';

export default defineConfig({
	site: 'https://lumisxh.github.io',
	base: basePath,
	output: 'static',
	integrations: [svelte()],
	vite: {
		plugins: [tailwindcss()]
	}
});
