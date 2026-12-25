// Renders fenced `mermaid` blocks. A diagram opens in a dialog for a readable zoom.
// The source text stays in place when Mermaid cannot render it.

import mermaid from 'mermaid';

mermaid.initialize({
	startOnLoad: false,
	securityLevel: 'strict',
	theme: 'base',
	themeVariables: {
		background: '#16161e',
		primaryColor: '#1c1c26',
		primaryTextColor: '#f2f3f5',
		primaryBorderColor: '#475dcc',
		secondaryColor: '#1c1c26',
		tertiaryColor: '#0c0c12',
		lineColor: '#a1a6ae',
		edgeLabelBackground: '#16161e',
		clusterBkg: '#16161e',
		clusterBorder: '#2b2b38'
	}
});

function connectDialog(block: HTMLElement): void {
	const button = block.querySelector('.diagram-rendered');
	const dialog = block.querySelector('dialog');
	const content = block.querySelector('.diagram-dialog-content');
	const svg = block.querySelector('svg');
	if (!button || !dialog || !content || !svg) return;
	button.addEventListener('click', () => {
		content.append(svg);
		dialog.showModal();
	});
	dialog.addEventListener('close', () => button.prepend(svg));
	dialog.addEventListener('click', (event) => {
		if (
			event.target === dialog ||
			(event.target instanceof Element && event.target.closest('button'))
		)
			dialog.close();
	});
}

for (const [index, block] of document
	.querySelectorAll<HTMLElement>('[data-mermaid]')
	.entries()) {
	try {
		const { svg } = await mermaid.render(
			`diagram-${index}`,
			block.textContent ?? ''
		);
		block.innerHTML = `<button class="diagram-rendered" type="button" aria-haspopup="dialog" aria-label="Expand diagram">${svg}<span class="diagram-hint" aria-hidden="true">Expand</span></button><dialog class="diagram-dialog" aria-label="Expanded diagram"><button class="capsule sticky left-0" type="button" autofocus>Close diagram</button><div class="diagram-dialog-content"></div></dialog>`;
		connectDialog(block);
	} catch (error) {
		console.error(error);
	}
}
