(() => {
  let timer;
  let previous;
  let previousPath = location.pathname;
  let waitingSince = 0;
  let lastHeartbeat = 0;
  let sending = false;
  function send(state, path = location.pathname) {
    return chrome.runtime.sendMessage({ type: 'notch-state', state, path }).catch(() => ({ ok: false }));
  }
  function inspect() {
    const now = Date.now();
    if (location.pathname !== previousPath) {
      if (previous === 'attention') send('resolved', previousPath);
      previousPath = location.pathname;
      previous = undefined;
      waitingSince = 0;
    }
    const state = NotchAIDetector.detect(document);
    if (state === 'attention') {
      waitingSince ||= now;
      if (now - waitingSince < 1200) return; // Suppress transient panels answered immediately.
    } else waitingSince = 0;
    if (state !== previous && !sending) {
      sending = true;
      const path = location.pathname;
      send(state).then(response => {
        if (response?.ok && path === location.pathname) previous = state;
      }).finally(() => { sending = false; });
    }
    if (now - lastHeartbeat > 60000) { send('heartbeat'); lastHeartbeat = now; }
  }
  const observer = new MutationObserver(() => {
    clearTimeout(timer);
    timer = setTimeout(inspect, 350);
  });
  observer.observe(document.documentElement, { childList: true, subtree: true, attributes: true,
    attributeFilter: ['hidden', 'aria-hidden', 'aria-disabled', 'disabled', 'open'] });
  setInterval(inspect, 2000);
  inspect();
})();
