import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const source = readFileSync(new URL('../App/Resources/focus-filter.js', import.meta.url), 'utf8');

// A small selector/DOM double: mutation records are delivered explicitly, not by an engine.
function element(tag, attrs = {}, textContent = '') {
  const style = new Map();
  return {
    nodeType: 1, children: [], parentElement: null, textContent,
    get isConnected() { return this.parentElement?.isConnected ?? false; },
    getAttribute: name => attrs[name] ?? null,
    setAttribute: (name, value) => { attrs[name] = value; },
    removeAttribute: name => { delete attrs[name]; },
    matches(selectors) {
      return selectors.split(',').some(selector => {
        if (selector === 'a:not([href])') return tag === 'a' && !('href' in attrs);
        if (selector.startsWith('#')) return attrs.id === selector.slice(1);
        const [, name, attr, value] = /^(\w[\w-]*)?(?:\[([\w-]+)(?:="([^"]*)")?\])?$/.exec(selector);
        return (!name || name === tag) && (!attr || (value === undefined ? attr in attrs : attrs[attr] === value));
      });
    },
    closest(selector) { return this.matches(selector) ? this : this.parentElement?.closest(selector) ?? null; },
    querySelectorAll(selector) {
      return this.children.flatMap(child => [...(child.matches(selector) ? [child] : []), ...child.querySelectorAll(selector)]);
    },
    querySelector(selector) { return this.querySelectorAll(selector)[0] ?? null; },
    append(...nodes) {
      this.children.push(...nodes);
      for (const node of nodes) node.parentElement = this;
    },
    style: {
      getPropertyValue: name => style.get(name)?.value ?? '',
      getPropertyPriority: name => style.get(name)?.priority ?? '',
      setProperty: (name, value, priority = '') => { style.set(name, { value, priority }); },
      removeProperty: name => style.delete(name),
    },
  };
}

function setup(href, { site = '__FOCUS_SITE__', subframe = false, nodes = [] } = {}) {
  const document = { ...element('document'), nodeType: 9, isConnected: true, parentElement: null };
  const location = { href };
  Object.defineProperty(document, 'baseURI', { get: () => location.href });
  document.append(...nodes);
  const events = new Map();
  const messages = [];
  const pushState = () => {};
  const replaceState = () => {};
  const window = {
    location, history: { pushState, replaceState },
    addEventListener: (type, cb) => { events.set(type, cb); },
    webkit: { messageHandlers: { focusBlockedFeature: { postMessage: message => messages.push(message) } } },
  };
  window.top = subframe ? {} : window;
  let notify;
  class MutationObserver {
    constructor(callback) { notify = callback; }
    observe(target) { assert.equal(target, document); }
  }
  runInNewContext(source.replace('__FOCUS_SITE__', site), { window, document, MutationObserver, URL });
  return { document, window, events, notify, messages, pushState, replaceState };
}

const display = node => node.style.getPropertyValue('display');
const attr = (target, attributeName) => ({ type: 'attributes', target, attributeName });
const insert = (target, ...addedNodes) => ({ type: 'childList', target, addedNodes, removedNodes: [] });

test('requires a supported exact host, matching injected site and main frame', () => {
  for (const [url, options] of [
    ['https://youtube.com.example.invalid/'], ['https://studio.youtube.com/'],
    ['https://m.youtube.com:8443/'], ['https://evil-snapchat.com/'],
    ['https://www.snapchat.com/', { site: 'youtube' }], ['https://m.youtube.com/', { subframe: true }],
  ]) {
    assert.equal(setup(url, options).notify, undefined, url);
  }
  for (const host of ['youtube.com', 'm.youtube.com', 'www.youtube.com', 'snapchat.com', 'web.snapchat.com', 'www.snapchat.com']) {
    assert.equal(typeof setup(`https://${host}/`).notify, 'function', host);
  }
});

test('insertion and reused anchors hide and restore cards without hiding ordinary destinations', () => {
  const shelf = element('ytm-reel-shelf-renderer');
  const entry = element('button', {}, 'Shorts');
  const nav = element('nav');
  nav.append(entry);
  const ordinary = ['/watch?v=one', '/results?search_query=shorts', '/shorts-updates', 'https://example.invalid/shorts/x',
    'https://www.snapchat.com/spotlight/x'].map(href => element('a', { href }));
  const { document, notify } = setup('https://m.youtube.com/', { site: 'youtube', nodes: [shelf, nav, ...ordinary] });
  assert.equal(display(shelf), 'none');
  assert.equal(display(entry), 'none');
  assert.ok(ordinary.every(node => !display(node)));
  entry.textContent = 'Home';
  notify([{ type: 'characterData', target: { nodeType: 3, parentElement: entry } }]);
  assert.equal(display(entry), '');

  const card = element('ytm-rich-item-renderer');
  const link = element('a', { href: 'https://www.youtube.com/%73horts/clip' });
  link.style.setProperty('display', 'inline-block', 'important');
  card.append(link);
  document.append(card);
  notify([insert(document, card)]);
  assert.equal(display(card), 'none');
  assert.equal(link.style.getPropertyPriority('display'), 'important');
  assert.equal(display(link), 'none');

  card.append(ordinary[0]);
  notify([insert(card, ordinary[0])]);
  assert.equal(display(card), '');
  assert.equal(display(link), 'none');
  link.setAttribute('href', '/watch?v=reused');
  notify([attr(link, 'href')]);
  assert.equal(display(link), 'inline-block');
  assert.equal(link.style.getPropertyPriority('display'), 'important');
  link.setAttribute('href', '/shorts/reused');
  notify([attr(link, 'href')]);
  link.removeAttribute('href');
  notify([attr(link, 'href')]);
  assert.equal(display(link), 'inline-block');
});

test('Spotlight clicks and entered SPA routes are guarded without replacing History methods', () => {
  const spotlight = element('a', { href: 'https://www.snapchat.com/spotlight/clip' });
  const chat = element('a', { href: '/chat' });
  const shelf = element('section', { 'data-testid': 'spotlight-shelf' });
  const entry = element('button', { 'data-testid': 'spotlight-tab' });
  const mixed = element('section');
  mixed.append(element('h2', {}, 'Spotlight'), spotlight, chat);
  const { window, events, notify, messages, pushState, replaceState } = setup('https://web.snapchat.com/',
    { site: 'snapchat', nodes: [mixed, shelf, entry] });
  assert.equal(display(spotlight), 'none');
  assert.equal(display(shelf), 'none');
  assert.equal(display(entry), 'none');
  assert.equal(display(chat), '');
  assert.equal(display(mixed), '');
  for (const [link, expected] of [[spotlight, true], [chat, false]]) {
    let prevented = false;
    let stopped = false;
    events.get('click')({ composedPath: () => [link], preventDefault: () => { prevented = true; },
      stopImmediatePropagation: () => { stopped = true; } });
    assert.equal(prevented, expected);
    assert.equal(stopped, expected);
  }
  assert.equal(window.history.pushState, pushState);
  assert.equal(window.history.replaceState, replaceState);
  window.location.href = 'https://web.snapchat.com/chat?q=spotlight';
  events.get('popstate')();
  assert.deepEqual(messages, []);
  window.location.href = 'https://web.snapchat.com/spotlight/clip';
  notify([]);
  events.get('hashchange')();
  assert.deepEqual(messages, [null]);
});
