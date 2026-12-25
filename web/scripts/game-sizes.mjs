import { createDecipheriv, createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

// Refreshes src/data/game-sizes.json: for each server, the gigabytes that the
// launcher downloads. The Pages deploy runs it before the build; local builds
// use the committed values. A failed request keeps the previous value.
//
// Every size is the sum of the server's install manifest, the same file list
// that LauncherAPI and HypergryphLauncherAPI install from. The summary fields
// of the publishers do not agree with each other: Yostar's decompression_size
// is below the manifest for Japan and Korea and far above it for Global, and
// Hypergryph's total_size counts the archives and the unpacked files.
const root = resolve(import.meta.dirname, '..');
const output = resolve(root, 'src/data/game-sizes.json');
const salt = 'DE7108E9B2842FD460F4777702727869';
const launcherVersion = '1.8.1';
// The key and vector of HypergryphManifestCipher.
const manifestKey = Buffer.from(
	'C0F30E1CE763BBC21CC355A34303AC50399444BFF68C4A22AF398C0A166EE143',
	'hex'
);
const manifestVector = Buffer.from('33467861192750649501937264608400', 'hex');

const yostar = [
	{ key: 'global', host: 'api-launcher-en.yo-star.com', tag: 'Arknights_EN' },
	{ key: 'japan', host: 'api-launcher-jp.yo-star.com', tag: 'Arknights_JP' },
	{ key: 'korea', host: 'api-launcher-kr.yo-star.com', tag: 'Arknights_KR' }
];

const hypergryph = [
	{
		key: 'taiwan',
		host: 'launcher.gryphline.com',
		appcode: 'uiCaUeGDB2htwXSv',
		launcherAppcode: 'TiaytKBUIEdoEwRT',
		channel: '6'
	},
	{
		key: 'china',
		host: 'launcher.hypergryph.com',
		appcode: 'GzD1CpaWgmSq1wew',
		launcherAppcode: 'abYeZZ16BPluCFyT',
		channel: '1'
	},
	{
		key: 'chinaBilibili',
		host: 'launcher.hypergryph.com',
		appcode: 'GzD1CpaWgmSq1wew',
		launcherAppcode: '',
		channel: '2'
	}
];

function yostarAuthorization(tag) {
	const head = {
		game_tag: tag,
		time: Math.floor(Date.now() / 1000),
		version: launcherVersion
	};
	const signature = createHash('md5')
		.update(`${JSON.stringify(head)}${salt}`)
		.digest('hex');
	return JSON.stringify({ head, sign: signature });
}

async function request(url, options) {
	const response = await fetch(url, {
		...options,
		signal: AbortSignal.timeout(30_000)
	});
	if (!response.ok) throw new Error(`HTTP ${response.status}`);
	return response;
}

/** The bytes on disk after an install. Yostar can list one file twice, with and
 *  without an extra leading slash; the launcher installs it once. */
export function installedBytes(files) {
	const sizes = new Map();
	for (const file of files) {
		const path = file.path.replace(/^\/+/, '').toLowerCase();
		const size = Number(file.size);
		if (!path || !Number.isSafeInteger(size) || size < 0) {
			throw new Error('unreadable manifest entry');
		}
		if (sizes.has(path) && sizes.get(path) !== size) {
			throw new Error(`two sizes for ${path}`);
		}
		sizes.set(path, size);
	}
	const total = sizes.values().reduce((sum, size) => sum + size, 0);
	if (!total) throw new Error('empty manifest');
	return total;
}

async function yostarData(server, path) {
	const response = await request(
		`https://${server.host}/api/launcher/game/${path}`,
		{
			headers: {
				Authorization: yostarAuthorization(server.tag),
				'Content-Type': 'application/json;charset=UTF-8'
			}
		}
	);
	const payload = await response.json();
	if (payload.code !== 200) {
		throw new Error(`API code ${payload.code ?? 'unknown'}`);
	}
	return payload.data;
}

async function yostarManifest(server) {
	const configuration = await yostarData(server, 'config');
	const query = new URLSearchParams({
		version: configuration.game_latest_version,
		file_path: configuration.game_latest_file_path
	});
	const location = await yostarData(server, `config/json?${query}`);
	const manifest = await (await request(location.url)).json();
	return manifest.file;
}

async function hypergryphManifest(server) {
	const response = await request(
		`https://${server.host}/api/proxy/batch_proxy`,
		{
			method: 'POST',
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify({
				seq: '5',
				proxy_reqs: [
					{
						kind: 'get_latest_game',
						get_latest_game_req: {
							appcode: server.appcode,
							channel: server.channel,
							sub_channel: server.channel,
							version: '',
							launcher_appcode: server.launcherAppcode
						}
					}
				]
			})
		}
	);
	const payload = await response.json();
	const pkg = payload.proxy_rsps?.[0]?.get_latest_game_rsp?.pkg;
	if (!pkg?.file_path) throw new Error('no package path');
	const encrypted = await request(`${pkg.file_path}/game_files`);
	const decipher = createDecipheriv(
		'aes-256-cbc',
		manifestKey,
		manifestVector
	);
	const lines = Buffer.concat([
		decipher.update(Buffer.from(await encrypted.arrayBuffer())),
		decipher.final()
	]).toString('utf8');
	return lines
		.split(/\r?\n/)
		.filter(Boolean)
		.map((line) => JSON.parse(line));
}

async function main() {
	const sizes = JSON.parse(await readFile(output, 'utf8'));
	const failures = [];
	const refresh = async (server, readManifest) => {
		try {
			const bytes = installedBytes(await readManifest(server));
			sizes[server.key] = Number((bytes / 1_000_000_000).toFixed(1));
			console.log(`✔ ${server.key}: ${sizes[server.key]} GB`);
		} catch (error) {
			failures.push(`${server.key}: ${error.message}`);
		}
	};
	for (const server of yostar) await refresh(server, yostarManifest);
	for (const server of hypergryph) await refresh(server, hypergryphManifest);
	if (failures.length) {
		console.warn(
			`Game sizes kept from the previous run:\n  ${failures.join('\n  ')}`
		);
	}
	await writeFile(output, `${JSON.stringify(sizes, null, '\t')}\n`);
}

if (import.meta.main) await main();
