import test from 'node:test';
import assert from 'node:assert/strict';
import { createHumanoid, PHASES, poseHumanoid } from '../humanoid.js';
import { validateLocalGlb } from '../avatar_scene.js';

test('procedural humanoid has real articulated geometry and phase motion', () => {
  const model = createHumanoid();
  assert.equal(model.head.parent, model.chest);
  assert.equal(model.arms.length, 2);
  for (const arm of model.arms) assert.equal(arm.elbow.parent, arm.shoulder);
  assert.ok(model.root.getObjectByName('tailored jacket').isMesh);
  assert.ok(model.root.getObjectByName('emerald tie').isMesh);
  for (const phase of PHASES) {
    poseHumanoid(model, phase, 1.2);
    assert.ok(Number.isFinite(model.head.rotation.x));
    assert.ok(Number.isFinite(model.mouth.scale.y));
  }
  poseHumanoid(model, 'speaking', 0.2);
  assert.ok(model.mouth.scale.y > 0.008);
  poseHumanoid(model, 'speaking', 0.2, true);
  assert.equal(model.mouth.scale.y, 0.008);
  assert.equal(model.chest.scale.y, 1);
  poseHumanoid(model, 'idle', 4.55);
  assert.equal(model.eyes[0].scale.y, 0.08);
  poseHumanoid(model, 'idle', 4.55, true);
  assert.equal(model.eyes[0].scale.y, 1);
});

function glb(json) {
  const encoded = new TextEncoder().encode(JSON.stringify(json));
  const length = Math.ceil(encoded.length / 4) * 4;
  const buffer = new ArrayBuffer(20 + length);
  const view = new DataView(buffer);
  [0x46546c67, 2, buffer.byteLength, length, 0x4e4f534a].forEach((value, index) => view.setUint32(index * 4, value, true));
  new Uint8Array(buffer, 20).fill(32);
  new Uint8Array(buffer, 20).set(encoded);
  return buffer;
}

test('GLB preflight accepts an embedded manifest and rejects external resources', () => {
  assert.equal(validateLocalGlb(glb({ asset: { version: '2.0' } })).asset.version, '2.0');
  assert.throws(() => validateLocalGlb(glb({ asset: { version: '2.0' }, images: [{ uri: 'https://example.com/image.png' }] })));
  assert.throws(() => validateLocalGlb(glb({ asset: { version: '2.0' }, buffers: [{ uri: 'other.bin' }] })));
  assert.throws(() => validateLocalGlb(new ArrayBuffer(20)));
});
