(() => {
  'use strict';

  const requestedSite = '__FOCUS_SITE__';
  const sites = {
    youtube: {
      hosts: ['youtube.com', 'www.youtube.com', 'm.youtube.com'],
      route: 'shorts',
      label: 'Shorts',
      feature: [
        'ytd-reel-shelf-renderer', 'ytm-reel-shelf-renderer',
        'ytd-reel-item-renderer', 'ytm-reel-item-renderer',
        'yt-shorts-lockup-view-model', 'ytm-shorts-lockup-view-model',
        'yt-shorts-lockup-view-model-v2', 'ytm-shorts-lockup-view-model-v2',
      ].join(','),
      cards: 'ytd-rich-item-renderer,ytm-rich-item-renderer,ytd-video-renderer,ytm-video-with-context-renderer,yt-lockup-view-model',
      shelves: 'ytd-rich-shelf-renderer,ytm-rich-shelf-renderer,ytd-shelf-renderer,ytm-shelf-renderer',
      titles: 'h2,h3,[role="heading"],#title,#title-text',
      navigation: 'nav,[role="navigation"],ytm-pivot-bar-renderer,ytd-guide-renderer,ytd-mini-guide-renderer',
      entries: 'ytm-pivot-bar-item-renderer,ytd-guide-entry-renderer,ytd-mini-guide-entry-renderer',
    },
    snapchat: {
      hosts: ['snapchat.com', 'www.snapchat.com', 'web.snapchat.com'],
      route: 'spotlight',
      label: 'Spotlight',
      feature: '[data-testid="spotlight-shelf"],[data-testid="spotlight-card"]',
      cards: '[data-testid="content-card"],article',
      shelves: 'section,[role="region"]',
      titles: 'h2,h3,[role="heading"]',
      navigation: 'nav,[role="navigation"],[role="tablist"]',
      entries: '[data-testid="spotlight-tab"],[data-testid="spotlight-nav-item"]',
    },
  };

  const owns = (site, url) => (url.protocol === 'https:' || url.protocol === 'http:') &&
    url.port === '' && site.hosts.includes(url.hostname);
  if (window.top !== window) return;
  const page = new URL(window.location.href);
  const siteName = Object.keys(sites).find(name => owns(sites[name], page));
  if (!siteName || (requestedSite !== '__FOCUS_' + 'SITE__' && requestedSite !== siteName)) return;
  const installed = Symbol.for('focus-browser.filter.installed');
  if (window[installed]) return;
  window[installed] = true;
  const site = sites[siteName];

  function routeSegments(raw) {
    let path = raw;
    for (let i = 0; i < 3; i++) {
      try {
        const decoded = decodeURIComponent(path);
        if (decoded === path) break;
        path = decoded;
      } catch { break; }
    }
    const segments = [];
    for (const part of path.toLowerCase().replaceAll('\\', '/').split('/')) {
      if (part === '..') segments.pop();
      else if (part && part !== '.') segments.push(part);
    }
    return segments;
  }

  function matchesRoute(raw) {
    const segments = routeSegments(raw);
    const [first, second, third] = segments;
    if (siteName === 'youtube') {
      return first === site.route || (first === 'feed' && second === site.route) ||
        (first?.startsWith('@') && second === site.route && segments.length === 2) ||
        (['channel', 'c', 'user'].includes(first) && third === site.route && segments.length === 3);
    }
    if (/^[a-z]{2}(?:[-_][a-z]{2,4}){0,2}$/.test(first)) segments.shift();
    return segments[0] === site.route || (segments[0] === 'discover' && segments[1] === site.route);
  }

  function featureURL(url) {
    if (!owns(site, url)) return false;
    const fragment = url.hash.slice(1);
    return matchesRoute(url.pathname) ||
      (/^!?\//.test(fragment) && matchesRoute(fragment.replace(/^!/, '').split('?')[0]));
  }

  function resolve(value) {
    try {
      return new URL(value, document.baseURI);
    } catch {
      return null;
    }
  }

  function isFeatureLink(node) {
    const href = node.getAttribute('href');
    const url = href && resolve(href);
    return !!url && featureURL(url);
  }

  const control = 'button,[role="button"],[role="tab"],a:not([href])';
  const candidates = [site.feature, site.cards, site.shelves, site.entries, control, 'a'].join(',');
  const savedDisplay = new WeakMap();
  const label = node => (node.getAttribute('aria-label') || node.getAttribute('title') || node.textContent).trim();

  function shouldHide(node) {
    if (node.matches(site.feature) || (node.matches('a[href]') && isFeatureLink(node))) return true;
    if (node.matches(site.entries)) {
      const links = [...node.querySelectorAll('a[href]')];
      return links.length ? links.every(isFeatureLink) : label(node) === site.label || siteName === 'snapchat';
    }
    if (node.matches(control) && node.closest(site.navigation) && !node.closest('a[href]') &&
      label(node) === site.label && [...node.querySelectorAll('a[href]')].every(isFeatureLink)) return true;

    // Do not hide a generic wrapper that contains an ordinary linked destination.
    if (node.matches(site.cards)) {
      const links = [...node.querySelectorAll('a[href]')];
      return links.length > 0 && links.every(isFeatureLink);
    }
    if (node.matches(site.shelves)) {
      const ownTitle = [...node.querySelectorAll(site.titles)].find(title =>
        title.closest(site.shelves) === node && !title.closest(site.cards));
      const links = [...node.querySelectorAll('a[href]')];
      return !!ownTitle && label(ownTitle) === site.label &&
        (siteName === 'youtube' || links.length > 0) && links.every(isFeatureLink);
    }
    return false;
  }

  function update(node) {
    const previous = savedDisplay.get(node);
    const value = node.style.getPropertyValue('display');
    const priority = node.style.getPropertyPriority('display');
    if (shouldHide(node)) {
      if (value !== 'none' || priority !== 'important' || !previous) {
        savedDisplay.set(node, { value, priority });
        // CSSOM changes do not require a page CSP to allow an injected stylesheet.
        node.style.setProperty('display', 'none', 'important');
      }
    } else if (previous) {
      savedDisplay.delete(node);
      if (value === 'none' && priority === 'important') {
        if (previous.value) node.style.setProperty('display', previous.value, previous.priority);
        else node.style.removeProperty('display');
      }
    }
  }

  function scan(root) {
    for (const node of root.querySelectorAll(candidates)) update(node);
  }
  let lastURL = page.href;
  function syncLocation() {
    const href = window.location.href;
    if (href === lastURL) return false;
    lastURL = href;
    if (featureURL(new URL(href))) {
      window.webkit?.messageHandlers?.focusBlockedFeature?.postMessage(null);
      return false;
    }
    return true; // Relative links can resolve differently after a history change.
  }
  function onLocationChange() {
    if (syncLocation()) scan(document);
  }

  const observer = new MutationObserver(records => {
    const nodes = new Set();
    const branches = new Set();
    let baseChanged = syncLocation();
    for (const { type, target, addedNodes, removedNodes, attributeName } of records) {
      if (attributeName === 'style') {
        if (savedDisplay.has(target)) nodes.add(target);
        continue;
      }
      if (type === 'attributes') {
        if (attributeName === 'href' && target.matches('base')) baseChanged = true;
        if (attributeName === 'role') branches.add(target); // Navigation scope can change.
      }
      for (let node = target.nodeType === 1 ? target : target.parentElement; node; node = node.parentElement) {
        if (node.matches(candidates) || savedDisplay.has(node)) nodes.add(node);
      }
      if (type === 'childList') {
        for (const node of [...addedNodes, ...removedNodes]) {
          if (node.nodeType !== 1) continue;
          if (node.matches('base') || node.querySelector('base')) baseChanged = true;
        }
        for (const node of addedNodes) if (node.nodeType === 1) branches.add(node);
      }
    }
    for (const node of nodes) if (node.isConnected) update(node);
    for (const root of branches) {
      if (!root.isConnected) continue;
      if (root.matches(candidates) || savedDisplay.has(root)) update(root);
      if (!baseChanged) scan(root);
    }
    if (baseChanged) scan(document);
  });
  observer.observe(document, {
    subtree: true, childList: true, characterData: true, attributes: true,
    attributeFilter: ['href', 'aria-label', 'title', 'id', 'role', 'data-testid', 'style'],
  });
  scan(document);

  for (const type of ['click', 'auxclick']) {
    window.addEventListener(type, event => {
      const link = event.composedPath().find(node => node.matches?.('a[href]'));
      if (link && isFeatureLink(link)) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    }, true);
  }

  // Swift owns navigation and recovery. No History API methods are replaced.
  window.addEventListener('popstate', onLocationChange, true);
  window.addEventListener('hashchange', onLocationChange, true);
  window.navigation?.addEventListener('currententrychange', onLocationChange);
})();
