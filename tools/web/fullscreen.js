// Phones and tablets only; on a computer the window stays as the player left it (F11 works).
// - Browsers allow full screen only from a tap, so the page asks on each tap until it is
//   full screen, then turns to landscape, the game's layout, where the browser allows it.
// - Held upright, a screen asks to turn the phone sideways. A tap that leaves the phone
//   upright (rotation locked, or no full screen, as on iPhones) puts it away for the visit.
(function () {
	'use strict';
	if (!window.matchMedia('(pointer: coarse)').matches) {
		return;
	}
	const root = document.documentElement;
	const request = root.requestFullscreen || root.webkitRequestFullscreen;
	const portrait = window.matchMedia('(orientation: portrait)');
	let dismissed = false;

	const turn = document.createElement('div');
	turn.setAttribute('role', 'dialog');
	turn.style.cssText = 'position:fixed;inset:0;z-index:10;display:none;flex-direction:column;'
		+ 'align-items:center;justify-content:center;gap:18px;padding:24px;text-align:center;'
		+ 'background:rgba(4,6,18,0.94);color:#f2f4ff;font:600 22px/1.35 sans-serif;'
		+ 'letter-spacing:0.04em;user-select:none;-webkit-user-select:none;';
	const icon = document.createElement('div');
	icon.textContent = '↻';
	icon.style.cssText = 'font-size:64px;color:#ffd65c;line-height:1;';
	const title = document.createElement('div');
	title.textContent = 'TURN YOUR PHONE SIDEWAYS';
	const hint = document.createElement('div');
	hint.textContent = 'Tap to play full screen';
	hint.style.cssText = 'font-size:16px;font-weight:400;color:#9fd8ff;';
	turn.append(icon, title, hint);
	document.body.appendChild(turn);

	function showTurn() {
		turn.style.display = portrait.matches && !dismissed ? 'flex' : 'none';
	}
	if (portrait.addEventListener) {
		portrait.addEventListener('change', showTurn);
	} else {
		portrait.addListener(showTurn);
	}
	showTurn();

	function isFull() {
		return Boolean(document.fullscreenElement || document.webkitFullscreenElement);
	}
	function lockLandscape() {
		if (screen.orientation && screen.orientation.lock) {
			screen.orientation.lock('landscape').catch(function () {});
		}
	}
	function onTap() {
		if (request && !isFull()) {
			const done = request.call(root, { navigationUI: 'hide' });
			if (done && done.then) {
				done.then(lockLandscape, function () {});
			}
		}
		if (portrait.matches && !dismissed) {
			setTimeout(function () {
				if (portrait.matches) {
					dismissed = true;
					showTurn();
				}
			}, 900);
		}
	}
	// touchend and pointerup count as a user gesture; touchstart does not.
	window.addEventListener('touchend', onTap, { capture: true, passive: true });
	window.addEventListener('pointerup', onTap, { capture: true, passive: true });
}());
