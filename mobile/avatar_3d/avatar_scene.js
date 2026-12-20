import * as THREE from 'three';
import { GLTFLoader } from 'three/addons/loaders/GLTFLoader.js';
import { createHumanoid, PHASES, poseHumanoid } from './humanoid.js';

const MAX_GLB_BYTES = 20 * 1024 * 1024;

// A future replacement must be a self-contained, authorized GLB supplied by
// the host. No arbitrary URLs or external texture/buffer requests are allowed.
export function validateLocalGlb(buffer) {
  if (!(buffer instanceof ArrayBuffer) || buffer.byteLength < 20 || buffer.byteLength > MAX_GLB_BYTES) {
    throw new Error('Unsupported GLB size or type');
  }
  const view = new DataView(buffer);
  const jsonLength = view.getUint32(12, true);
  if (view.getUint32(0, true) !== 0x46546c67 || view.getUint32(4, true) !== 2 ||
      view.getUint32(8, true) !== buffer.byteLength || view.getUint32(16, true) !== 0x4e4f534a ||
      jsonLength === 0 || jsonLength % 4 !== 0 || jsonLength > buffer.byteLength - 20) {
    throw new Error('Invalid GLB header');
  }
  const document = JSON.parse(new TextDecoder().decode(new Uint8Array(buffer, 20, jsonLength)));
  if (document.asset?.version !== '2.0' || [...(document.buffers ?? []), ...(document.images ?? [])].some(entry => entry.uri !== undefined)) {
    throw new Error('GLB must contain embedded buffers and images');
  }
  return document;
}

function disposeRoots(roots) {
  const geometries = new Set(), materials = new Set(), textures = new Set(), bitmaps = new Set(), skeletons = new Set();
  for (const root of roots) root.traverse(node => {
    if (node.geometry) geometries.add(node.geometry);
    if (node.isSkinnedMesh && node.skeleton) skeletons.add(node.skeleton);
    for (const material of (Array.isArray(node.material) ? node.material : [node.material])) {
      if (!material) continue;
      materials.add(material);
      for (const value of Object.values(material)) if (value?.isTexture) textures.add(value);
    }
  });
  for (const texture of textures) {
    if (typeof texture.image?.close === 'function') bitmaps.add(texture.image);
    texture.dispose();
  }
  for (const bitmap of bitmaps) bitmap.close();
  for (const material of materials) material.dispose();
  for (const geometry of geometries) geometry.dispose();
  for (const skeleton of skeletons) skeleton.dispose();
}

export function createAvatarScene(container, { onFailure = () => {} } = {}) {
  const scene = new THREE.Scene();
  const procedural = createHumanoid();
  scene.add(procedural.root);
  const camera = new THREE.PerspectiveCamera(34, 1, 0.1, 30);
  camera.position.set(0, 1.25, 4.5);
  camera.lookAt(0, 1.05, 0);
  scene.add(new THREE.HemisphereLight(0xf7fffc, 0x243e3a, 2.1));
  const key = new THREE.DirectionalLight(0xfff5df, 2.4);
  key.position.set(-3, 4, 4);
  scene.add(key);
  const rim = new THREE.DirectionalLight(0x68e6b3, 1.7);
  rim.position.set(3, 2.5, -2);
  scene.add(rim);
  const platform = new THREE.Mesh(new THREE.CylinderGeometry(0.69, 0.72, 0.055, 48), new THREE.MeshStandardMaterial({ color: 0x164f40, roughness: 0.8 }));
  platform.position.y = -0.035;
  scene.add(platform);

  let renderer;
  try {
    renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true, powerPreference: 'low-power', failIfMajorPerformanceCaveat: true });
  } catch (error) {
    disposeRoots([scene]);
    throw error;
  }
  renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1;
  renderer.domElement.setAttribute('aria-hidden', 'true');
  Object.assign(renderer.domElement.style, { display: 'block', width: '100%', height: '100%', pointerEvents: 'none' });
  container.appendChild(renderer.domElement);

  let disposed = false, frame = null, previousTime = null, elapsed = 0;
  let state = { phase: 'idle', active: false, reducedMotion: false, camera: { yaw: 0, pitch: 0, zoom: 1 } };
  let replacement = null, loadGeneration = 0, observer = null;
  const shouldAnimate = () => !disposed && state.active && !state.reducedMotion && !document.hidden;

  function positionCamera() {
    const { yaw, pitch, zoom } = state.camera;
    const distance = Math.max(4.5, 3.0 / camera.aspect) / zoom;
    camera.position.set(Math.sin(yaw) * Math.cos(pitch) * distance,
      1.05 + Math.sin(pitch) * distance, Math.cos(yaw) * Math.cos(pitch) * distance);
    camera.lookAt(0, 1.05, 0);
  }

  function resize() {
    if (disposed) return;
    const width = Math.max(1, container.clientWidth), height = Math.max(1, container.clientHeight);
    renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 1.5, Math.sqrt(1500000 / (width * height))));
    // Fit the entire humanoid in both wide and narrow portrait viewports.
    camera.aspect = width / height;
    positionCamera();
    camera.updateProjectionMatrix();
    renderer.setSize(width, height, false);
    renderOnce();
  }

  function chooseClip() {
    if (!replacement || replacement.phase === state.phase) return;
    const next = replacement.actions[state.phase];
    const prior = replacement.phase && replacement.actions[replacement.phase];
    if (prior === next) {
      replacement.phase = state.phase;
      return;
    }
    if (prior) {
      if (state.reducedMotion) prior.stop();
      else prior.fadeOut(0.18);
    }
    next.reset().setEffectiveWeight(1).play();
    if (prior && !state.reducedMotion) next.fadeIn(0.18);
    replacement.phase = state.phase;
    replacement.mixer.update(0);
  }

  function renderOnce(delta = 0) {
    if (disposed || document.hidden) return;
    if (replacement) {
      chooseClip();
      if (!state.reducedMotion) replacement.mixer.update(delta);
    } else {
      poseHumanoid(procedural, state.phase, elapsed, state.reducedMotion, delta > 0 ? Math.min(1, delta * 12) : 1);
    }
    renderer.render(scene, camera);
  }

  function cancelFrame() {
    if (frame !== null) cancelAnimationFrame(frame);
    frame = null;
    previousTime = null;
  }

  function tick(now) {
    frame = null;
    if (!shouldAnimate()) return;
    const delta = previousTime === null ? 0 : Math.min((now - previousTime) / 1000, 0.05);
    previousTime = now;
    elapsed += delta;
    try {
      renderOnce(delta);
      if (shouldAnimate()) frame = requestAnimationFrame(tick);
    } catch {
      fail();
    }
  }

  function syncLoop() {
    if (disposed) return;
    if (shouldAnimate()) {
      if (frame === null) frame = requestAnimationFrame(tick);
    } else {
      cancelFrame();
      renderOnce();
    }
  }

  function update(next) {
    if (disposed) return;
    if (!PHASES.includes(next.phase) || typeof next.active !== 'boolean' || typeof next.reducedMotion !== 'boolean') {
      throw new Error('Invalid avatar animation state');
    }
    const requested = next.camera ?? { yaw: 0, pitch: 0, zoom: 1 };
    if (![requested.yaw, requested.pitch, requested.zoom].every(Number.isFinite)) throw new Error('Invalid camera state');
    state = { phase: next.phase, active: next.active, reducedMotion: next.reducedMotion, camera: {
      yaw: THREE.MathUtils.clamp(requested.yaw, -0.8, 0.8),
      pitch: THREE.MathUtils.clamp(requested.pitch, -0.35, 0.35),
      zoom: THREE.MathUtils.clamp(requested.zoom, 0.75, 1.4),
    } };
    positionCamera();
    try {
      syncLoop();
    } catch {
      fail();
    }
  }

  function visibility() {
    try { syncLoop(); } catch { fail(); }
  }
  function contextLost(event) {
    event.preventDefault();
    fail();
  }
  function fail() {
    if (disposed) return;
    try { dispose(); } finally { onFailure(); }
  }

  function releaseReplacement() {
    if (!replacement) return;
    replacement.mixer.stopAllAction();
    replacement.mixer.uncacheRoot(replacement.root);
    scene.remove(replacement.holder);
    disposeRoots(replacement.roots);
    replacement = null;
  }

  async function replaceModel(bytes, clipNames) {
    if (disposed) return false;
    const generation = ++loadGeneration;
    let gltf;
    try {
      validateLocalGlb(bytes);
      const manager = new THREE.LoadingManager();
      manager.setURLModifier(url => {
        if (!url.startsWith('blob:') && !url.startsWith('data:')) throw new Error('External GLB resource denied');
        return url;
      });
      gltf = await new GLTFLoader(manager).parseAsync(bytes, '');
      const clips = Object.fromEntries(PHASES.map(phase => [phase, THREE.AnimationClip.findByName(gltf.animations, clipNames?.[phase])]));
      if (disposed || generation !== loadGeneration || !PHASES.every(phase => clips[phase])) {
        disposeRoots(gltf.scenes);
        return false;
      }
      const mixer = new THREE.AnimationMixer(gltf.scene);
      const actions = Object.fromEntries(PHASES.map(phase => [phase, mixer.clipAction(clips[phase])]));
      const bounds = new THREE.Box3().setFromObject(gltf.scene);
      const size = bounds.getSize(new THREE.Vector3());
      if (!Number.isFinite(size.y) || size.y <= 0.001) {
        disposeRoots(gltf.scenes);
        return false;
      }
      const center = bounds.getCenter(new THREE.Vector3());
      const scale = 2 / size.y;
      const holder = new THREE.Group();
      holder.scale.setScalar(scale);
      holder.position.set(-center.x * scale, -bounds.min.y * scale, -center.z * scale);
      holder.add(gltf.scene);
      releaseReplacement();
      procedural.root.visible = false;
      replacement = { root: gltf.scene, holder, roots: gltf.scenes, mixer, actions, phase: null };
      scene.add(holder);
      syncLoop();
      return true;
    } catch {
      if (gltf && replacement?.root === gltf.scene) {
        releaseReplacement();
        procedural.root.visible = true;
        try { syncLoop(); } catch { fail(); }
      } else if (gltf) {
        disposeRoots(gltf.scenes);
      }
      return false;
    }
  }

  function dispose() {
    if (disposed) return;
    disposed = true;
    loadGeneration++;
    cancelFrame();
    observer?.disconnect();
    document.removeEventListener('visibilitychange', visibility);
    renderer.domElement.removeEventListener('webglcontextlost', contextLost);
    releaseReplacement();
    disposeRoots([scene]);
    renderer.dispose();
    renderer.forceContextLoss();
    renderer.domElement.remove();
  }

  try {
    renderer.domElement.addEventListener('webglcontextlost', contextLost);
    document.addEventListener('visibilitychange', visibility);
    observer = new ResizeObserver(() => { try { resize(); } catch { fail(); } });
    observer.observe(container);
    resize();
  } catch (error) {
    dispose();
    throw error;
  }
  return { update, replaceModel, dispose };
}
