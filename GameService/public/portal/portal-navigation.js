const directions = {
  ArrowUp: 'up',
  ArrowDown: 'down',
  ArrowLeft: 'left',
  ArrowRight: 'right',
};
const portraitDirections = { up: 'right', right: 'down', down: 'left', left: 'up' };
const portraitViewport = window.matchMedia('(orientation: portrait)');
const cardActions = '.remake, .delete-game';
const controlSelector = '[data-filter], #search, .game-card .launch, .game-card .remake, .game-card .delete-game, #clear-filters, .page-controls button';
const selectedFilter = '[data-filter][aria-pressed="true"]';
const repeatDelay = 300;
const repeatInterval = 120;

export function focusControl(control) {
  if (!control) return;
  control.focus({ preventScroll: true });
  (control.closest('.game-card') || control).scrollIntoView({ block: 'nearest', inline: 'nearest' });
}

function bounds(control) {
  return (control.closest('.game-card') || control).getBoundingClientRect();
}

function directionScore(origin, target, direction) {
  const horizontal = direction === 'left' || direction === 'right';
  const forward = direction === 'down' || direction === 'right';
  const [start, end, crossStart, crossEnd] = horizontal
    ? ['left', 'right', 'top', 'bottom']
    : ['top', 'bottom', 'left', 'right'];
  const distance = forward ? target[start] - origin[end] : origin[start] - target[end];
  if (distance < -1) return Infinity;

  // Prefer overlapping rows or columns, then the closest target within that lane.
  const crossGap = Math.max(0, origin[crossStart] - target[crossEnd], target[crossStart] - origin[crossEnd]);
  const crossOffset = Math.abs(origin[crossStart] + origin[crossEnd] - target[crossStart] - target[crossEnd]) / 2;
  return Math.max(0, distance) + crossGap * 4 + crossOffset * 0.25;
}

function visibleControls() {
  return [...document.querySelectorAll(controlSelector)]
    .filter(control => !control.matches(':disabled') && control.getClientRects().length > 0);
}

function focusFirstControl(controls = visibleControls()) {
  focusControl(controls.find(control => control.closest('.game-card'))
    || controls.find(control => control.matches(selectedFilter)));
}

function closestControl(active, controls, direction, getBounds) {
  const origin = getBounds(active);
  let closest;
  let bestScore = Infinity;
  for (const control of controls) {
    if (control === active) continue;
    const score = directionScore(origin, getBounds(control), direction);
    if (score < bestScore) {
      closest = control;
      bestScore = score;
    }
  }
  return closest;
}

function moveFocus(direction) {
  const active = document.activeElement;
  if (active?.matches('#search:not([readonly])')) return;
  const dialog = document.querySelector('#delete-dialog[open]');
  if (dialog) {
    const buttons = [...dialog.querySelectorAll('button:enabled')];
    focusControl(closestControl(active, buttons, direction, control => control.getBoundingClientRect()));
    return;
  }
  // The portrait viewport turns the whole interface clockwise, including its focus rectangles.
  const viewportDirection = portraitViewport.matches ? portraitDirections[direction] : direction;

  const controls = visibleControls();
  if (!active || active === document.body || active.id === 'games') {
    focusFirstControl(controls);
    return;
  }

  const card = active.closest('.game-card');
  if (card) {
    // Use button positions within the card, including when the actions wrap.
    const actions = controls.filter(control => card.contains(control));
    const action = closestControl(active, actions, viewportDirection, control => control.getBoundingClientRect());
    if (action) {
      focusControl(action);
      return;
    }
  }

  // Enter another card through its launch link, using the card for spatial navigation.
  const destinations = controls.filter(control => !card?.contains(control) && !control.matches(cardActions));
  const destination = closestControl(active, destinations, viewportDirection, bounds);
  if (destination?.id === 'search') destination.readOnly = true;
  focusControl(destination);
}

function backFromFocus() {
  const dialog = document.querySelector('#delete-dialog[open]');
  if (dialog) {
    dialog.querySelector('#delete-cancel:enabled')?.click();
    return;
  }
  const active = document.activeElement;
  if (active?.matches('#search:not([readonly])')) {
    active.readOnly = true;
    return;
  }
  focusControl(document.querySelector(selectedFilter));
}

function confirmFocus() {
  const active = document.activeElement;
  if (active?.id === 'search') {
    active.readOnly = false;
  } else if (active?.matches(`${controlSelector}, #delete-dialog[open] button:enabled`)) {
    active.click();
  } else if (active === document.body || active?.id === 'games') {
    focusFirstControl();
  }
}

function gamepadDirection(gamepad) {
  // The standard layout has four independent D-pad buttons.
  const buttonDirections = ['up', 'down', 'left', 'right'];
  const index = buttonDirections.findIndex((_, offset) => gamepad.buttons[12 + offset]?.pressed);
  if (index >= 0) return buttonDirections[index];

  const [x = 0, y = 0] = gamepad.axes;
  if (Math.max(Math.abs(x), Math.abs(y)) < 0.55) return null;
  if (Math.abs(x) > Math.abs(y)) return x < 0 ? 'left' : 'right';
  return y < 0 ? 'up' : 'down';
}

function startGamepadNavigation() {
  if (typeof navigator.getGamepads !== 'function') return;

  let frame = null;
  let gamepadIndex;
  let previous;
  let repeatAt = 0;

  function stopPolling() {
    if (frame !== null) cancelAnimationFrame(frame);
    frame = null;
    gamepadIndex = undefined;
    previous = undefined;
  }

  function poll(time) {
    frame = null;
    let gamepads;
    try {
      gamepads = navigator.getGamepads();
    } catch {
      stopPolling();
      return;
    }
    const supported = Array.from(gamepads).filter(gamepad => gamepad?.mapping === 'standard');
    const gamepad = supported.find(device => device.index === gamepadIndex) || supported[0];
    if (!gamepad) {
      stopPolling();
      return;
    }
    if (gamepad.index !== gamepadIndex) {
      gamepadIndex = gamepad.index;
      previous = undefined;
    }
    frame = requestAnimationFrame(poll);

    const direction = gamepadDirection(gamepad);
    const confirm = Boolean(gamepad.buttons[0]?.pressed);
    const back = Boolean(gamepad.buttons[1]?.pressed);
    // Wait for release on connect or resume so a held button cannot start a game.
    if (!previous && (direction || confirm || back)) return;
    const last = previous;
    previous = { direction, confirm, back };
    if (back && !last?.back) {
      backFromFocus();
    } else if (confirm && !last?.confirm) {
      confirmFocus();
    } else if (direction && (direction !== last?.direction || time >= repeatAt)) {
      repeatAt = time + (direction === last?.direction ? repeatInterval : repeatDelay);
      moveFocus(direction);
    }
  }

  function resumePolling() {
    if (frame === null && !document.hidden && document.hasFocus()) frame = requestAnimationFrame(poll);
  }

  window.addEventListener('gamepadconnected', resumePolling);
  window.addEventListener('gamepaddisconnected', event => {
    if (event.gamepad.index === gamepadIndex) stopPolling();
    resumePolling();
  });
  window.addEventListener('focus', resumePolling);
  window.addEventListener('blur', stopPolling);
  window.addEventListener('pageshow', resumePolling);
  window.addEventListener('pagehide', stopPolling);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) stopPolling();
    else resumePolling();
  });
  resumePolling();
}

export function initPortalNavigation() {
  const search = document.querySelector('#search');
  // Tab and pointer input keep the native editing behavior.
  search.addEventListener('blur', () => { search.readOnly = false; });
  search.addEventListener('pointerdown', () => { search.readOnly = false; });

  document.addEventListener('keydown', event => {
    if (event.defaultPrevented || event.isComposing || event.keyCode === 229
        || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;

    if (event.key === 'Escape') {
      event.preventDefault();
      if (!event.repeat) backFromFocus();
      return;
    }
    if (event.target === search) {
      if (!search.readOnly) return;
      if (event.key === 'Enter') {
        event.preventDefault();
        confirmFocus();
        return;
      }
    } else if (event.target.closest('input, textarea, select, [contenteditable]:not([contenteditable="false"])')) return;
    const direction = directions[event.key];
    if (!direction) return;
    event.preventDefault();
    moveFocus(direction);
  });
  startGamepadNavigation();
}
