// Copies the invite link. Browsers (Safari above all) only allow it inside the tap itself, and
// the game hears of a tap one frame later. So the game leaves the text here when the button
// goes down, and the finger or mouse coming up copies it. Works without HTTPS too.
// state: "" nothing to do, "wait" for the finger, "ok" copied, "no" refused.
(() => {
	const copy = { text: '', state: '', arm, now };

	function arm(text) {
		copy.text = text;
		copy.state = 'wait';
	}

	function now() {
		if (copy.state !== 'wait') return;
		copy.state = by_event() || by_field() ? 'ok' : 'no';
		if (copy.state === 'no' && navigator.clipboard) {
			navigator.clipboard.writeText(copy.text).then(() => { copy.state = 'ok'; }, () => {});
		}
	}

	// Leaves the focus in the game.
	function by_event() {
		let done = false;
		const fill = (e) => {
			e.clipboardData.setData('text/plain', copy.text);
			e.preventDefault();
			done = true;
		};
		document.addEventListener('copy', fill);
		try { done = document.execCommand('copy') && done; } catch (e) { done = false; }
		document.removeEventListener('copy', fill);
		return done;
	}

	// For browsers that copy only what is selected.
	function by_field() {
		const back = document.activeElement;
		const field = document.createElement('textarea');
		field.value = copy.text;
		field.readOnly = true; // no keyboard on a phone
		field.style.cssText = 'position:fixed;left:0;top:0;opacity:0;font-size:16px';
		document.body.appendChild(field);
		field.select();
		field.setSelectionRange(0, copy.text.length);
		let done = false;
		try { done = document.execCommand('copy'); } catch (e) { /* refused */ }
		field.remove();
		if (back && back.focus) back.focus({ preventScroll: true });
		return done;
	}

	for (const up of ['pointerup', 'mouseup', 'touchend', 'click']) addEventListener(up, now, true);
	window.hopernovaCopy = copy;
})();
