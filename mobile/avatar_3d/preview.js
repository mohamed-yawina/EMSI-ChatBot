import { createAvatarScene } from './avatar_scene.js';

const viewport = document.getElementById('viewport');
const status = document.getElementById('status');
const buttons = [...document.querySelectorAll('[data-phase]')];
const pause = document.getElementById('pause');
const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
let phase = 'idle', active = true, session;

function failure() {
  status.textContent = 'Rendu 3D indisponible. Dans Flutter, le portrait V4.5 reste disponible.';
  for (const button of [...buttons, pause]) button.disabled = true;
}
function update() {
  session?.update({ phase, active, reducedMotion: motion.matches });
}
try {
  session = createAvatarScene(viewport, { onFailure: failure });
  status.textContent = 'Prêt — aperçu local, sans microphone ni lecture audio.';
  for (const button of buttons) button.addEventListener('click', () => {
    phase = button.dataset.phase;
    for (const item of buttons) item.setAttribute('aria-pressed', String(item === button));
    update();
  });
  pause.addEventListener('click', () => {
    active = !active;
    pause.textContent = active ? 'Pause' : 'Reprendre';
    pause.setAttribute('aria-pressed', String(!active));
    update();
  });
  motion.addEventListener('change', update);
  window.addEventListener('pagehide', () => {
    motion.removeEventListener('change', update);
    session?.dispose();
  }, { once: true });
  update();
} catch {
  failure();
}

