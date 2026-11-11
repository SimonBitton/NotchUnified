/* Shared by the content script and the DOM fixture tests. No chat text is sent. */
(function (scope) {
  const explicit = /^(allow(?: once| always| this time)?|approve(?: once)?|autoriser(?: une fois| toujours)?|approuver|submit answers?|envoyer (?:les|mes) r[ée]ponses|r[ée]pondre aux questions|grant permission)$/i;
  const confirmation = /^(confirm|confirmer|continue|continuer|yes|oui)$/i;
  function visible(element) {
    if (!element || element.hidden || element.getAttribute('aria-hidden') === 'true') return false;
    const style = getComputedStyle(element);
    return style.display !== 'none' && style.visibility !== 'hidden' && element.getClientRects().length > 0;
  }
  function detect(document) {
    // Scope searches to UI panels, never infer action from an assistant's prose/code examples.
    const panels = document.querySelectorAll('dialog[open], [role="dialog"], [role="alertdialog"], [data-testid*="approval"], [data-testid*="permission"], [data-testid*="user-input"], [data-testid*="request-user-input"]');
    for (const panel of panels) {
      if (!visible(panel) || panel.closest('pre, code, [data-message-author-role="assistant"] pre')) continue;
      const buttons = Array.from(panel.querySelectorAll('button, [role="button"], input[type="submit"]'));
      for (const button of buttons) {
        if (!visible(button) || button.disabled || button.getAttribute('aria-disabled') === 'true') continue;
        const label = (button.getAttribute('aria-label') || button.textContent || button.value || '').trim();
        if (explicit.test(label)) return 'attention';
        // Generic confirmation buttons count only inside an explicit permission/question component.
        const marker = panel.getAttribute('data-testid') || '';
        if (/approval|permission|user-input|request-user-input/.test(marker) && confirmation.test(label)) return 'attention';
      }
    }
    return 'resolved';
  }
  scope.NotchAIDetector = { detect };
})(globalThis);
