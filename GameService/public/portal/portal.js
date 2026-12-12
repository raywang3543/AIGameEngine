import { focusControl, initPortalNavigation } from './portal-navigation.js';

(() => {
  const library = document.querySelector('#games');
  const cards = [...library.querySelectorAll('.game-card')];
  const search = document.querySelector('#search');
  const filters = [...document.querySelectorAll('[data-filter]')];
  const count = document.querySelector('#game-count');
  const emptyLibrary = document.querySelector('#library-empty');
  const noResults = document.querySelector('#no-results');
  const clearFilters = document.querySelector('#clear-filters');
  const portalStatus = document.querySelector('#portal-status');
  let filter = 'all';
  let statusTimer;

  function announce(message) {
    clearTimeout(statusTimer);
    portalStatus.textContent = message;
    statusTimer = setTimeout(() => { portalStatus.textContent = ''; }, 4000);
  }

  async function copyText(text) {
    if (navigator.clipboard?.writeText) {
      try {
        await navigator.clipboard.writeText(text);
        return;
      } catch {
        // Some browser settings only allow copying through the current selection.
      }
    }
    const previousFocus = document.activeElement;
    const field = document.createElement('textarea');
    field.className = 'sr-only';
    field.value = text;
    field.readOnly = true;
    document.body.append(field);
    try {
      field.focus({ preventScroll: true });
      field.select();
      if (!document.execCommand('copy')) throw new Error('Copy failed');
    } finally {
      field.remove();
      previousFocus?.focus({ preventScroll: true });
    }
  }

  for (const button of library.querySelectorAll('.remake')) {
    button.hidden = false;
    button.addEventListener('click', async () => {
      const prompt = `调用 remake-game 技能重做 ${button.dataset.gameId} 这个游戏。`;
      let message;
      try {
        await copyText(prompt);
        message = '重做提示词已复制，可粘贴到 Codex';
      } catch {
        message = '复制失败，请允许浏览器访问剪贴板后重试';
      }
      announce(message);
    });
  }

  function matchingCards() {
    const query = search.value.trim().toLocaleLowerCase();
    return cards.filter(card => (filter === 'all' || card.dataset.type === filter)
      && card.dataset.search.includes(query));
  }

  function refresh(matches = matchingCards()) {
    const isEmpty = cards.length === 0;
    const visible = new Set(matches);
    const featured = matches.length >= 4 ? matches[0] : null;
    for (const card of cards) {
      card.hidden = !visible.has(card);
      card.toggleAttribute('data-featured', card === featured);
    }
    library.dataset.count = String(matches.length);
    library.classList.toggle('is-empty', isEmpty);
    emptyLibrary.hidden = !isEmpty;
    noResults.hidden = matches.length !== 0 || isEmpty;
    for (const button of filters) button.setAttribute('aria-pressed', String(button.dataset.filter === filter));
    return matches;
  }

  function applyFilters() {
    refresh();
    library.scrollTo(0, 0);
  }

  const deleteDialog = document.querySelector('#delete-dialog');
  if (deleteDialog?.showModal) {
    const cancel = document.querySelector('#delete-cancel');
    const confirm = document.querySelector('#delete-confirm');
    const heading = document.querySelector('#delete-heading');
    const errorMessage = document.querySelector('#delete-error');
    let selected;

    for (const button of library.querySelectorAll('.delete-game')) {
      button.hidden = false;
      button.addEventListener('click', () => {
        selected = button;
        const title = button.closest('.game-card').querySelector('.card-title').textContent;
        heading.textContent = `删除「${title}」？`;
        errorMessage.hidden = true;
        deleteDialog.showModal();
      });
    }
    cancel.addEventListener('click', () => deleteDialog.close());
    deleteDialog.addEventListener('cancel', event => {
      if (confirm.disabled) event.preventDefault();
    });
    document.querySelector('#delete-form').addEventListener('submit', async event => {
      event.preventDefault();
      if (!selected || confirm.disabled) return;
      const card = selected.closest('.game-card');
      const { slug, gameId } = selected.dataset;
      confirm.disabled = cancel.disabled = true;
      confirm.textContent = '正在删除…';
      errorMessage.hidden = true;
      try {
        const response = await fetch(`/_portal/games/${encodeURIComponent(slug)}`, {
          method: 'DELETE', headers: { 'X-Game-Id': gameId },
        });
        const result = await response.json();
        if (!response.ok) throw new Error(result.error || '删除失败，请重试。');
        deleteDialog.close();
        const matchIndex = matchingCards().indexOf(card);
        cards.splice(cards.indexOf(card), 1);
        card.remove();
        count.textContent = `${cards.length}款游戏`;
        const matches = refresh();
        const nextCard = matches[matchIndex] ?? matches.at(-1);
        focusControl(nextCard?.querySelector('.launch') || search);
        announce(result.cleanupPending ? '游戏已移除，部分文件仍待清理。' : '游戏已删除。');
      } catch (error) {
        errorMessage.textContent = error.message;
        errorMessage.hidden = false;
      } finally {
        confirm.disabled = cancel.disabled = false;
        confirm.textContent = '永久删除';
        if (deleteDialog.open) cancel.focus();
      }
    });
  }

  search.addEventListener('input', applyFilters);
  for (const button of filters) {
    button.addEventListener('click', () => {
      filter = button.dataset.filter;
      applyFilters();
    });
  }
  clearFilters.addEventListener('click', () => {
    search.value = '';
    filter = 'all';
    applyFilters();
    search.focus();
  });
  library.addEventListener('click', event => {
    const card = event.target.closest('.game-card');
    if (card && !event.target.closest('a, button')) {
      focusControl(card.querySelector('.launch'));
      return;
    }
    const launch = event.target.closest('.game-card .launch');
    if (!launch || event.defaultPrevented || event.button !== 0
        || event.altKey || event.ctrlKey || event.metaKey || event.shiftKey) return;
    const portalReturn = {
      href: launch.href, query: search.value, filter, scrollTop: library.scrollTop,
    };
    history.replaceState({ ...history.state, portalReturn }, '');
  });
  window.addEventListener('pageshow', event => {
    if (!event.persisted && performance.getEntriesByType('navigation')[0]?.type !== 'back_forward') return;
    const saved = history.state?.portalReturn;
    if (!saved) return;
    search.value = saved.query || '';
    filter = saved.filter || 'all';
    const matches = refresh();
    const launched = matches.find(card => card.querySelector('.launch').href === saved.href);
    library.scrollTop = saved.scrollTop ?? 0;
    focusControl((launched ?? matches[0])?.querySelector('.launch'));
  });
  for (const image of document.querySelectorAll('.card-art')) {
    const fallback = () => {
      image.removeEventListener('error', fallback);
      image.src = '/icons/site/icon.webp';
    };
    image.addEventListener('error', fallback);
    if (image.complete && image.naturalWidth === 0) fallback();
  }
  document.querySelector('#game-tools').hidden = false;
  document.querySelector('.page-shell').classList.add('is-tv');
  const [firstCard] = refresh();
  initPortalNavigation();
  if (document.activeElement === document.body && !location.hash) focusControl(firstCard?.querySelector('.launch'));
})();
