(() => {
  let cancel;
  window.khayaalCancel = () => cancel?.();
  window.khayaalListen = () => new Promise((resolve, reject) => {
    const Speech = window.SpeechRecognition || window.webkitSpeechRecognition;
    if (!Speech || cancel) return reject(new Error('Unavailable'));
    const mic = new Speech();
    mic.lang = navigator.language || 'en-IN';
    mic.interimResults = false;
    mic.continuous = false;
    let done = false;
    const finish = (value, failed = false) => {
      if (done) return;
      done = true;
      clearTimeout(timer);
      cancel = undefined;
      mic.onresult = mic.onerror = mic.onend = null;
      try { mic.abort(); } catch {}
      if (failed) reject(new Error('Recognition failed'));
      else resolve(value);
    };
    const timer = setTimeout(() => finish('', true), 20000);
    cancel = () => finish('');
    mic.onresult = e => {
      const text = e.results[0][0].transcript.trim();
      finish(text, !text);
    };
    mic.onerror = () => finish('', true);
    mic.onend = () => finish('', true);
    try { mic.start(); } catch { finish('', true); }
  });
})();
