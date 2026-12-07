<script lang="ts">
	import PageMetadata from '$lib/components/PageMetadata.svelte';
	import { contactFormUrl, repositoryUrl } from '$lib/site.js';
</script>

<PageMetadata
	title="Privacy notice · Arknights Client"
	description="What data this website and the Arknights Client app process, and where it goes."
	path="/privacy/"
/>

<article class="privacy-page">
	<p class="eyebrow">Last updated 2026-11-27</p>
	<h1>Privacy notice</h1>
	<p>
		This notice covers the Arknights Client website and the Arknights Client
		app. The author publishes both as an unofficial community project.
	</p>

	<h2>Controller</h2>
	<p>
		LuMiSxh, a private individual, is responsible for this website and the
		app. Contact the author through the
		<a href={contactFormUrl}>contact form</a> or the
		<a href={`${repositoryUrl}/issues`}>GitHub issue tracker</a>.
	</p>

	<h2>Website</h2>
	<p>
		The website is a static site hosted on GitHub Pages. It does not set
		cookies. It does not use local storage, analytics, or trackers. It loads
		no external fonts, scripts, or content delivery networks.
	</p>
	<p>
		GitHub processes visitor IP addresses and request data in its server
		logs. GitHub may transfer this data to the United States. Read the
		<a
			href="https://docs.github.com/en/site-policy/privacy-policies/github-privacy-statement"
			>GitHub Privacy Statement</a
		>.
	</p>

	<h2>App</h2>
	<p>
		The app has no analytics and no telemetry. The author runs no server
		that receives app data. Settings, logs, and game files stay on your Mac.
	</p>
	<p>
		Discord presence is off by default. When you turn it on, the app sends
		your Discord client the game name, your server, the session start time,
		and the launcher process ID. This data goes to the local Discord app,
		not to a server run by the author. The app does not read your Discord
		account and sends no account, operator, or playtime data. The card uses
		the project icon and links to the project website. Both are public
		project addresses. Discord controls what your profile shows.
	</p>
	<p>
		The daily reset reminder is off by default. When you turn it on, the app
		asks macOS to show local notifications at set times. macOS schedules and
		shows them on your Mac. The app sends no data to any server for this
		feature.
	</p>
	<p>
		The screenshot shortcut is off by default. When you use it, the app asks
		macOS for Screen Recording permission and saves a picture of the game
		window to a folder on your Mac. The app sends the picture nowhere. The
		banner after saving is a local macOS notification.
	</p>
	<p>
		The app connects to the hosts below when you use the matching feature.
		Each host receives your IP address and request data under its own
		privacy policy.
	</p>
	<ul>
		<li>
			<code>api-launcher-en.yo-star.com</code>,
			<code>api-launcher-jp.yo-star.com</code>,
			<code>api-launcher-kr.yo-star.com</code>: game metadata for Global,
			Japan, and Korea.
		</li>
		<li>
			<code>launcher-pkg-ark-*.yo-star.com</code>: game package downloads
			for Yostar regions.
		</li>
		<li>
			<code>*.hycdn.cn</code>: game package downloads for China and China
			(Bilibili).
		</li>
		<li>
			<code>launcher.gryphline.com</code>,
			<code>launcher.hg-cdn.com</code>,
			<code>ak-tw.hg-cdn.com</code>,
			<code>gl-utils-public.hg-cdn.com</code>: game metadata and package
			downloads for Taiwan.
		</li>
		<li>
			<code>launcher.hypergryph.com</code>: game metadata for China and
			China (Bilibili).
		</li>
		<li>
			<code>webusstatic.yo-star.com</code>: launcher logos and artwork.
		</li>
		<li>
			<code>zh.wikifur.com</code>: community wiki logo for China, China
			(Bilibili), and Taiwan.
		</li>
		<li>
			<code>www.arknights.global</code>: wallpaper gallery for artwork
			presets.
		</li>
		<li>
			<code>cdn.jsdelivr.net</code>: character data and avatar images for
			artwork presets.
		</li>
		<li>
			<code>raw.githubusercontent.com</code>: fallback character data,
			fallback avatar images, and the wallpaper tag list for artwork
			presets.
		</li>
		<li><code>api.github.com</code>: launcher announcements.</li>
		<li>
			<code>github.com</code>: launcher update downloads and the pinned
			runtime download for the runtime that you choose.
		</li>
		<li><code>lumisxh.github.io</code>: launcher update checks.</li>
		<li>
			<code>www.youtube.com</code>: background music in the embedded
			player. Google's privacy policy applies to YouTube.
		</li>
	</ul>
	<p>
		Links that you open, such as publisher support pages and the donation
		page, open in your browser. Those sites apply their own policies.
	</p>

	<h2>Issue reports</h2>
	<p>
		The Report a Problem… command opens a prefilled GitHub issue in your
		browser. It includes the app version, macOS version, chip, memory, and,
		where known, the region, operation name, and a support code. Log files
		are not included. You decide whether to submit the issue.
	</p>
	<p>
		Save Diagnostics… in the Help menu writes a zip file to your Downloads
		folder. The file holds the launcher log and the game logs from the last
		three game sessions, the game crash reporter logs, and macOS crash
		reports from the last seven days for the app, Wine, and the game. It
		also lists your app, system, display, game, and runtime settings, your
		time zone, and your five most recent launcher failures with their
		support codes. It never holds save data. The app redacts your home
		folder, your user name, URL queries, and the values of account, device,
		and credential keys such as IDs, tokens, and nicknames from the text
		files. It cannot find every secret, so review the file before you share
		it. The app does not upload the file. The file leaves your Mac only when
		you send it yourself, for example as an attachment to an issue or a
		message.
	</p>
	<p>
		On this website, the Report an issue footer link opens the public GitHub
		issue list. It does not prefill an issue.
	</p>

	<h2>Contact form</h2>
	<p>
		The contact form runs on Tally Forms, which is based in Belgium in the
		European Union. The website links to the form. The form does not load
		when you visit a page. Tally processes the data that you submit.
	</p>
	<p>The form asks for:</p>
	<ul>
		<li>A topic and your message.</li>
		<li>
			Optional test device details: server, chip, Mac type, macOS version,
			when you are available, and whether you used Canary before.
		</li>
		<li>A contact handle: your Discord name or your email address.</li>
		<li>Your consent, as the form asks for it.</li>
	</ul>
	<p>
		The author uses this data to reply to you and to coordinate testing.
		Only the author reads it. The author deletes each submission and reply
		when the conversation ends, and at the latest after 90 days.
	</p>
	<p>
		To request deletion, send a message through the
		<a href={contactFormUrl}>contact form</a>, or use the contact you gave.
	</p>

	<h2>Your rights</h2>
	<ul>
		<li>
			You can request access to, correction of, or deletion of your
			personal data. You can object to its processing.
		</li>
		<li>You can complain to a data protection supervisory authority.</li>
		<li>
			Apart from contact form submissions, the author holds no personal
			data about app users. For data held by GitHub, YouTube, or a
			publisher, contact that party.
		</li>
	</ul>
</article>

<style>
	.privacy-page {
		max-width: 42rem;
		margin: clamp(4rem, 12vw, 8rem) auto;
		padding-inline: var(--site-space-4);
	}

	.privacy-page h2 {
		margin-top: var(--site-space-6);
	}

	.privacy-page ul {
		padding-left: var(--site-space-5);
		list-style: disc;
	}

	.privacy-page li {
		margin-block: var(--site-space-2);
	}
</style>
