(function (homeUrl, gamePath) {
  const home = new URL(homeUrl);
  const isGamePage = () =>
    location.origin === home.origin && location.pathname.startsWith(gamePath);
  if (!isGamePage() || window.__sakuraReturnHomeInstalled) return;
  window.__sakuraReturnHomeInstalled = true;

  const holdTime = 800;
  const startButton = 9;
  const heldStarts = new Map();
  let escapeTimer = null;
  let gamepadFrame = null;
  let firstSample = true;
  let returning = false;

  const isActive = () =>
    !returning && !document.hidden && document.hasFocus() && isGamePage();

  function cancelEscape() {
    clearTimeout(escapeTimer);
    escapeTimer = null;
  }

  function reset() {
    cancelEscape();
    if (gamepadFrame !== null) cancelAnimationFrame(gamepadFrame);
    gamepadFrame = null;
    heldStarts.clear();
    firstSample = true;
  }

  function returnHome() {
    if (!isActive()) return;
    returning = true;
    reset();
    location.assign(home.href);
  }

  function startIsPressed(gamepad) {
    return gamepad?.connected &&
      gamepad.mapping === 'standard' &&
      gamepad.buttons[startButton]?.pressed;
  }

  function pollGamepads(time) {
    gamepadFrame = null;
    if (!isActive()) {
      reset();
      return;
    }

    let gamepads;
    try {
      gamepads = navigator.getGamepads();
    } catch {
      return;
    }

    for (const index of heldStarts.keys()) {
      if (!startIsPressed(gamepads[index])) heldStarts.delete(index);
    }
    for (const gamepad of gamepads) {
      if (!startIsPressed(gamepad)) continue;
      // A button already held on entry or refocus has to be released first.
      const pressedAt =
        heldStarts.get(gamepad.index) ?? (firstSample ? Infinity : time);
      heldStarts.set(gamepad.index, pressedAt);
      if (time - pressedAt >= holdTime) {
        returnHome();
        return;
      }
    }

    firstSample = false;
    gamepadFrame = requestAnimationFrame(pollGamepads);
  }

  function resume() {
    if (gamepadFrame === null &&
        isActive() &&
        typeof navigator.getGamepads === 'function') {
      gamepadFrame = requestAnimationFrame(pollGamepads);
    }
  }

  window.addEventListener('keydown', event => {
    if (!event.isTrusted || event.isComposing || event.key !== 'Escape' ||
        event.altKey || event.ctrlKey || event.metaKey || event.shiftKey ||
        event.repeat || escapeTimer !== null || !isActive()) return;
    escapeTimer = setTimeout(returnHome, holdTime);
  }, true);
  window.addEventListener('keyup', event => {
    if (event.isTrusted && event.key === 'Escape') cancelEscape();
  }, true);
  window.addEventListener('gamepadconnected', resume);
  window.addEventListener('gamepaddisconnected', event => {
    heldStarts.delete(event.gamepad.index);
  });
  window.addEventListener('focus', resume);
  window.addEventListener('blur', reset);
  window.addEventListener('pagehide', reset);
  window.addEventListener('pageshow', () => {
    returning = false;
    resume();
  });
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) reset();
    else resume();
  });
  resume();
})
