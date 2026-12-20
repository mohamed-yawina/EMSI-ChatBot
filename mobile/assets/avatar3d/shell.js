(() => {
  let session;
  let disposed = false;
  const signal = message => window.AvatarEvents?.postMessage(message);
  function dispose() {
    if (disposed) return;
    disposed = true;
    session?.dispose();
    session = null;
  }
  window.EMSIAndroidAvatar = Object.freeze({
    update: state => { if (!disposed) session?.update(state); },
    dispose,
  });
  try {
    session = window.EMSIAvatar.createAvatarScene(document.getElementById('avatar-surface'), {
      onFailure: () => { dispose(); signal('failed'); },
    });
    signal('ready');
  } catch {
    dispose();
    signal('failed');
  }
  window.addEventListener('pagehide', dispose, { once: true });
})();
