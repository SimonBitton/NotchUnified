document.getElementById('test').addEventListener('click', async () => {
  const status = document.getElementById('status');
  try {
    const response = await chrome.runtime.sendMessage({ type: 'notch-test' });
    status.textContent = response?.ok ? 'Connecté. Une alerte de test a été envoyée dans Notch.' : 'Connexion indisponible. Clique sur « Connecter Chrome » dans Notch, puis recharge l’extension.';
  } catch { status.textContent = 'Recharge cette extension puis réessaie.'; }
});
