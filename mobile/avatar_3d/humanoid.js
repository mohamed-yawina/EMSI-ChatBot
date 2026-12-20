import * as THREE from 'three';

export const PHASES = Object.freeze(['idle', 'listening', 'thinking', 'speaking', 'error']);

export function createHumanoid() {
  const root = new THREE.Group();
  root.name = 'EMSI humanoid';
  const material = (color, roughness = 0.7) => new THREE.MeshStandardMaterial({ color, roughness });
  const suit = material(0x192c3c), lapel = material(0x243b4b), shirt = material(0xf5f7f8);
  const emerald = material(0x00865c), skin = material(0xc99171), hair = material(0x292321);
  const white = material(0xffffff), iris = material(0x392b24), mouthColor = material(0x753d39);
  const shoe = material(0x151c24), gold = material(0xd8bf80, 0.45);

  const group = (parent, name, x = 0, y = 0, z = 0) => {
    const node = new THREE.Group();
    node.name = name;
    node.position.set(x, y, z);
    parent.add(node);
    return node;
  };
  const mesh = (parent, name, geometry, mat, x, y, z) => {
    const node = new THREE.Mesh(geometry, mat);
    node.name = name;
    node.position.set(x, y, z);
    parent.add(node);
    return node;
  };
  const ellipsoid = (parent, name, mat, x, y, z, sx, sy, sz) => {
    const node = mesh(parent, name, new THREE.SphereGeometry(1, 24, 16), mat, x, y, z);
    node.scale.set(sx, sy, sz);
    return node;
  };
  const cylinder = (parent, name, mat, x, y, z, top, bottom, height, depth = 1) => {
    const node = mesh(parent, name, new THREE.CylinderGeometry(top, bottom, height, 24), mat, x, y, z);
    node.scale.z = depth;
    return node;
  };
  const panel = (parent, name, mat, points, z) => {
    const shape = new THREE.Shape();
    points.forEach(([x, y], i) => i === 0 ? shape.moveTo(x, y) : shape.lineTo(x, y));
    shape.closePath();
    return mesh(parent, name, new THREE.ShapeGeometry(shape), mat, 0, 0, z);
  };

  const hips = group(root, 'hips', 0, 0.87);
  ellipsoid(hips, 'trousers waist', suit, 0, 0, 0, 0.27, 0.16, 0.15);
  for (const side of [-1, 1]) {
    cylinder(root, 'trouser leg', suit, side * 0.135, 0.46, 0, 0.125, 0.09, 0.77, 0.92);
    ellipsoid(root, 'formal shoe', shoe, side * 0.135, 0.07, 0.075, 0.112, 0.065, 0.19);
  }

  const chest = group(hips, 'torso');
  cylinder(chest, 'tailored jacket', suit, 0, 0.33, 0, 0.30, 0.23, 0.66, 0.58);
  ellipsoid(chest, 'shoulders', suit, 0, 0.60, 0, 0.325, 0.12, 0.17);
  panel(chest, 'white shirt', shirt, [[-0.12, 0.65], [0.12, 0.65], [0.07, 0.18], [-0.07, 0.18]], 0.18);
  panel(chest, 'left lapel', lapel, [[-0.23, 0.61], [-0.11, 0.66], [-0.03, 0.19], [-0.20, 0.45]], 0.183);
  panel(chest, 'right lapel', lapel, [[0.11, 0.66], [0.23, 0.61], [0.20, 0.45], [0.03, 0.19]], 0.183);
  panel(chest, 'emerald tie', emerald, [[-0.042, 0.57], [0.042, 0.57], [0.052, 0.28], [0, 0.22], [-0.052, 0.28]], 0.187);
  ellipsoid(chest, 'tie knot', emerald, 0, 0.59, 0.19, 0.045, 0.037, 0.022);
  ellipsoid(chest, 'lapel pin', gold, -0.17, 0.51, 0.191, 0.022, 0.022, 0.012);
  for (const y of [0.12, 0.02]) ellipsoid(chest, 'jacket button', shoe, 0.02, y, 0.15, 0.014, 0.014, 0.008);

  const arms = [-1, 1].map(side => {
    const shoulder = group(chest, side < 0 ? 'right shoulder' : 'left shoulder', side * 0.30, 0.56);
    ellipsoid(shoulder, 'jacket shoulder', suit, 0, -0.05, 0, 0.10, 0.13, 0.105);
    cylinder(shoulder, 'upper sleeve', suit, 0, -0.18, 0, 0.09, 0.074, 0.29, 0.93);
    const elbow = group(shoulder, 'elbow', 0, -0.32);
    cylinder(elbow, 'forearm sleeve', suit, 0, -0.13, 0, 0.074, 0.06, 0.27, 0.96);
    cylinder(elbow, 'shirt cuff', shirt, 0, -0.275, 0, 0.061, 0.058, 0.04);
    ellipsoid(elbow, 'hand', skin, 0, -0.34, 0.008, 0.06, 0.083, 0.045);
    return { side, shoulder, elbow };
  });

  const head = group(chest, 'head pivot', 0, 0.66);
  cylinder(head, 'neck', skin, 0, 0.06, 0, 0.075, 0.082, 0.17);
  ellipsoid(head, 'face', skin, 0, 0.26, 0, 0.175, 0.23, 0.148);
  ellipsoid(head, 'hair', hair, 0, 0.385, -0.019, 0.18, 0.125, 0.15);
  for (const side of [-1, 1]) ellipsoid(head, 'ear', skin, side * 0.172, 0.25, 0, 0.035, 0.062, 0.034);
  const eyes = [-1, 1].map(side => {
    const eye = group(head, 'eye', side * 0.071, 0.285, 0.137);
    ellipsoid(eye, 'eye white', white, 0, 0, 0, 0.044, 0.026, 0.016);
    ellipsoid(eye, 'iris', iris, 0, 0, 0.014, 0.016, 0.018, 0.008);
    ellipsoid(head, 'brow', hair, side * 0.071, 0.327, 0.139, 0.048, 0.009, 0.013);
    return eye;
  });
  ellipsoid(head, 'nose', skin, 0, 0.247, 0.151, 0.029, 0.045, 0.035);
  const mouth = ellipsoid(head, 'mouth', mouthColor, 0, 0.174, 0.133, 0.058, 0.008, 0.013);
  return { root, chest, head, eyes, arms, mouth };
}

// The phase is supplied by the caller. Mouth motion is an activity animation,
// independent of audio samples, words and phonemes.
export function poseHumanoid(model, phase, seconds, reducedMotion = false, blend = 1) {
  const t = reducedMotion ? 0 : seconds;
  const wave = Math.sin(t * 1.65);
  const speaking = phase === 'speaking' && !reducedMotion;
  const targets = {
    idle: [0, 0, 0], listening: [-0.06, 0.06, -0.08],
    thinking: [0.09, -0.12, 0.09], speaking: [wave * 0.025, wave * 0.04, 0],
    error: [0.15, 0, 0.035],
  };
  const [pitch, yaw, roll] = targets[phase] ?? targets.idle;
  const mix = (a, b) => THREE.MathUtils.lerp(a, b, blend);
  model.chest.scale.y = mix(model.chest.scale.y, 1 + (reducedMotion ? 0 : wave * 0.012));
  model.head.rotation.set(mix(model.head.rotation.x, pitch), mix(model.head.rotation.y, yaw), mix(model.head.rotation.z, roll));
  const blink = !reducedMotion && t % 4.7 > 4.48 && t % 4.7 < 4.62;
  for (const eye of model.eyes) eye.scale.y = blink ? 0.08 : 1;
  model.mouth.scale.y = mix(model.mouth.scale.y, speaking ? 0.009 + Math.abs(Math.sin(t * 7.3)) * 0.021 : 0.008);
  for (const { side, shoulder, elbow } of model.arms) {
    const gesture = speaking ? (1 + Math.sin(t * 2.2 + side)) * 0.11 : 0;
    shoulder.rotation.z = mix(shoulder.rotation.z, side * (0.12 + gesture));
    shoulder.rotation.x = mix(shoulder.rotation.x, -gesture * 0.6);
    elbow.rotation.x = mix(elbow.rotation.x, -0.10 - gesture * 2);
  }
}
