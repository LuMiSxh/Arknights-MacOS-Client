import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

import sharp from 'sharp';
import satori from 'satori';

import type { PublicPage } from './content/public-pages.js';
import { enabledGames } from './games.js';
import { gameForRoute, type GameSlug } from './site.js';

// Build-time only. The site itself stays on the system font stack; CI has no
// system fonts, so the card bundles one OFL font through @fontsource/inter.
const root = process.cwd();
const width = 1200;
const height = 630;
const fontFile = (weight: 400 | 700) =>
	readFileSync(
		resolve(
			root,
			`node_modules/@fontsource/inter/files/inter-latin-${weight}-normal.woff`
		)
	);

const theme = readFileSync(resolve(root, 'src/styles/theme.css'), 'utf8');
function accentToken(name: string): string {
	const value = new RegExp(`--color-${name}:\\s*(#[0-9a-f]{6})`, 'i').exec(
		theme
	)?.[1];
	if (!value) throw new Error(`theme token --color-${name} is missing`);
	return value;
}
const accents: Record<GameSlug, string> = {
	arknights: accentToken('ak-ink'),
	endfield: accentToken('ef-ink')
};
const ink = 'rgba(255, 255, 255, 0.92)';
const ink2 = 'rgba(255, 255, 255, 0.62)';

const fonts = [
	{ name: 'Inter', data: fontFile(400), weight: 400, style: 'normal' },
	{ name: 'Inter', data: fontFile(700), weight: 700, style: 'normal' }
] as const;

const icon = `data:image/png;base64,${readFileSync(resolve(root, 'public/AppIcon-128.png')).toString('base64')}`;

let backdrop: Promise<Buffer> | undefined;
function darkenedArtwork(): Promise<Buffer> {
	return (backdrop ??= sharp(
		resolve(root, 'public/artwork/dissociative-recombination-1600.webp')
	)
		.resize(width, height, { fit: 'cover', position: 'centre' })
		.modulate({ brightness: 0.5 })
		.jpeg()
		.toBuffer());
}

function element(
	type: string,
	style: Record<string, string | number>,
	children?: unknown,
	props: Record<string, unknown> = {}
) {
	return { type, props: { ...props, style, children } };
}

function overlay(page: PublicPage) {
	const game = gameForRoute(page.route);
	const gameName = enabledGames().find((entry) => entry.slug === game)?.name;
	const label = gameName ? `${page.section} · ${gameName}` : page.section;
	const accent = game ? accents[game] : ink2;
	return element(
		'div',
		{
			display: 'flex',
			width,
			height,
			background:
				'linear-gradient(90deg, rgba(11, 12, 14, 0.94) 0%, rgba(11, 12, 14, 0.7) 60%, rgba(11, 12, 14, 0.2) 100%)',
			fontFamily: 'Inter'
		},
		[
			element('div', {
				width: 14,
				height,
				background: game ? accent : 'transparent'
			}),
			element(
				'div',
				{
					display: 'flex',
					flexDirection: 'column',
					flex: 1,
					padding: '56px 72px 56px 58px'
				},
				[
					element('div', { display: 'flex', alignItems: 'center' }, [
						element(
							'img',
							{ width: 64, height: 64, borderRadius: 14 },
							undefined,
							{ src: icon, width: 64, height: 64 }
						),
						element(
							'div',
							{
								marginLeft: 20,
								fontSize: 32,
								fontWeight: 700,
								color: ink
							},
							'Arknights Client'
						)
					]),
					element(
						'div',
						{
							display: 'flex',
							flexDirection: 'column',
							flex: 1,
							justifyContent: 'center',
							maxWidth: 940
						},
						[
							element(
								'div',
								{
									fontSize: 30,
									fontWeight: 700,
									color: accent,
									letterSpacing: 2,
									textTransform: 'uppercase',
									marginBottom: 20
								},
								label
							),
							element(
								'div',
								{
									fontSize: page.title.length > 36 ? 60 : 80,
									fontWeight: 700,
									lineHeight: 1.08,
									color: ink
								},
								page.title
							)
						]
					),
					element(
						'div',
						{ fontSize: 26, color: ink2 },
						'Unofficial community launcher for macOS'
					)
				]
			)
		]
	);
}

/** Render the 1200x630 preview card for one public page as JPEG bytes. */
export async function renderSocialCard(page: PublicPage): Promise<Buffer> {
	const svg = await satori(overlay(page), {
		width,
		height,
		fonts: [...fonts]
	});
	return sharp(await darkenedArtwork())
		.composite([{ input: Buffer.from(svg) }])
		.jpeg({ quality: 82, mozjpeg: true })
		.toBuffer();
}
