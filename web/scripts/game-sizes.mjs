import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';

// Refreshes the vendor-reported Arknights sizes in src/data/game-sizes.json.
// The Pages deploy runs it before the build; local builds use the committed
// values. The two publisher families expose different APIs; this mirrors the
// client's LauncherAPI and HypergryphLauncherAPI calls. A failed request keeps
// the previous value. Japan and Korea are not fetched: Yostar reports only an
// update size there, so the site reuses Global's.
const root = resolve(import.meta.dirname, '..');
const output = resolve(root, 'src/data/game-sizes.json');
const salt = 'DE7108E9B2842FD460F4777702727869';
const launcherVersion = '1.8.1';

const yostar = [
	{ key: 'global', host: 'api-launcher-en.yo-star.com', tag: 'Arknights_EN' }
];

const hypergryph = [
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
	},
	{
		key: 'taiwan',
		host: 'launcher.gryphline.com',
		appcode: 'uiCaUeGDB2htwXSv',
		launcherAppcode: 'TiaytKBUIEdoEwRT',
		channel: '6'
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

function labelFromBytes(bytes) {
	const value = Number(bytes);
	if (!Number.isFinite(value) || value <= 0) return undefined;
	const gigabytes = value / 1_000_000_000;
	const rounded =
		gigabytes >= 10 ? gigabytes.toFixed(0) : gigabytes.toFixed(1);
	return `About ${rounded} GB`;
}

function labelFromVendorString(value) {
	if (typeof value !== 'string') return undefined;
	const match = value.trim().match(/^(\d+(?:\.\d+)?)\s*(GB|MB)$/i);
	if (!match) return undefined;
	const amount = Number(match[1]);
	if (!Number.isFinite(amount) || amount <= 0) return undefined;
	if (match[2].toUpperCase() === 'MB') {
		return `About ${(amount / 1000).toFixed(1)} GB`;
	}
	const rounded = amount >= 10 ? amount.toFixed(0) : amount.toFixed(1);
	return `About ${rounded} GB`;
}

async function requestJSON(url, options) {
	const response = await fetch(url, {
		...options,
		signal: AbortSignal.timeout(15_000)
	});
	if (!response.ok) throw new Error(`HTTP ${response.status}`);
	return response.json();
}

async function readYostar(server) {
	const payload = await requestJSON(
		`https://${server.host}/api/launcher/game/config`,
		{
			headers: {
				Authorization: yostarAuthorization(server.tag),
				'Content-Type': 'application/json;charset=UTF-8'
			}
		}
	);
	if (payload.code !== 200) {
		throw new Error(`API code ${payload.code ?? 'unknown'}`);
	}
	const label = labelFromVendorString(payload.data?.decompression_size);
	if (!label) throw new Error('no decompression_size');
	return label;
}

async function readHypergryph(server) {
	const body = {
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
	};
	const payload = await requestJSON(
		`https://${server.host}/api/proxy/batch_proxy`,
		{
			method: 'POST',
			headers: { 'Content-Type': 'application/json' },
			body: JSON.stringify(body)
		}
	);
	const pkg = payload.proxy_rsps?.[0]?.get_latest_game_rsp?.pkg;
	const bytes = pkg?.total_size;
	const label = labelFromBytes(bytes);
	if (!label) throw new Error('no package size');
	return label;
}

async function main() {
	const previous = JSON.parse(await readFile(output, 'utf8'));
	const next = { ...previous };
	const failures = [];

	for (const server of yostar) {
		try {
			next[server.key] = await readYostar(server);
			console.log(`✔ ${server.key}: ${next[server.key]}`);
		} catch (error) {
			failures.push(`${server.key}: ${error.message}`);
		}
	}
	for (const server of hypergryph) {
		try {
			next[server.key] = await readHypergryph(server);
			console.log(`✔ ${server.key}: ${next[server.key]}`);
		} catch (error) {
			failures.push(`${server.key}: ${error.message}`);
		}
	}
	if (failures.length) {
		console.warn(
			`Game sizes kept from the previous run:\n  ${failures.join('\n  ')}`
		);
	}
	await writeFile(output, `${JSON.stringify(next, null, '\t')}\n`);
}

await main();
