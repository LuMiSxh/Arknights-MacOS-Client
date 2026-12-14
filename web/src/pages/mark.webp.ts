import type { APIRoute } from 'astro';
import { resolve } from 'node:path';
import sharp from 'sharp';

/** The top-bar mark renders at 28 CSS px; serve it at 2x instead of the 128 px app icon. */
export const GET: APIRoute = async () => {
	const image = await sharp(resolve(process.cwd(), 'public/AppIcon-128.png'))
		.resize(56, 56)
		.webp({ quality: 90 })
		.toBuffer();
	return new Response(new Uint8Array(image), {
		headers: { 'Content-Type': 'image/webp' }
	});
};
