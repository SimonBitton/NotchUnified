const providers = { 'chatgpt.com': 'chatgpt', 'chat.openai.com': 'chatgpt', 'claude.ai': 'claude', 'gemini.google.com': 'gemini' };
async function relay(message) {
  try {
    const response = await chrome.runtime.sendNativeMessage('local.simon.notch_ai', message);
    await chrome.action.setBadgeText({ text: '' });
    await chrome.action.setTitle({ title: 'Notch · connecté sur ce Mac' });
    return response;
  } catch (error) {
    await chrome.action.setBadgeText({ text: '!' });
    await chrome.action.setBadgeBackgroundColor({ color: '#f5a524' });
    await chrome.action.setTitle({ title: 'Notch · relais à connecter dans l’onglet IA' });
    return { ok: false, error: String(error.message || error) };
  }
}
chrome.runtime.onMessage.addListener((message, sender, reply) => {
  if (message.type === 'notch-test' && !sender.tab && sender.id === chrome.runtime.id) {
    relay({ provider: 'chatgpt', session: 'browser-connection-test', state: 'attention', url: 'https://chatgpt.com/' }).then(reply);
    return true;
  }
  if (message.type !== 'notch-state' || !sender.tab || sender.frameId !== 0 || !['attention', 'resolved', 'heartbeat'].includes(message.state)) return;
  let url;
  try { url = new URL(sender.url); } catch { return; }
  const provider = providers[url.hostname];
  if (!provider || url.protocol !== 'https:' || typeof message.path !== 'string' || !message.path.startsWith('/') || message.path.length > 1024) return;
  const target = new URL(message.path, url.origin);
  if (target.origin !== url.origin) return;
  target.search = ''; target.hash = '';
  const event = { provider, session: `tab-${sender.tab.id}:${target.pathname}`, state: message.state, url: target.href };
  const key = `tab-${sender.tab.id}`;
  (async () => {
    if (message.state === 'attention') await chrome.storage.session.set({ [key]: event });
    if (message.state === 'resolved') await chrome.storage.session.remove(key);
    reply(await relay(event));
  })();
  return true;
});
chrome.tabs.onRemoved.addListener(async tabId => {
  const key = `tab-${tabId}`;
  const event = (await chrome.storage.session.get(key))[key];
  if (event) { await relay({ ...event, state: 'resolved' }); await chrome.storage.session.remove(key); }
});
