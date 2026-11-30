import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { test } from 'node:test';

const svgPaths = ['public/dingbell-logo.svg', 'desktop/assets/logo.svg'];

test('DingBell logo sources share one transparent, single-color cat silhouette', async () => {
  const component = await readFile('src/web/components/dingbell-logo.tsx', 'utf8');
  const componentPath = component.match(/const logoPath = '([^']+)'/)?.[1];
  assert.ok(componentPath, 'the React logo must declare its shared path');
  assert.match(component, /fillRule="evenodd"/, 'the eyes must be transparent cutouts');

  for (const path of svgPaths) {
    const svg = await readFile(path, 'utf8');
    const paths = [...svg.matchAll(/<path\b[^>]*\bd="([^"]+)"[^>]*\/>/g)];
    assert.equal(paths.length, 1, `${path} must contain only the cat silhouette`);
    assert.equal(paths[0]?.[1], componentPath, `${path} must match the React logo geometry`);
    assert.match(svg, /fill="#E56B1F"/, `${path} must use the muted brand orange`);
    assert.match(svg, /fill-rule="evenodd"/, `${path} must cut out both eyes`);
    assert.doesNotMatch(svg, /<(?:rect|circle|image|style|script)\b|stroke=|opacity=/, `${path} must not add a background or extra artwork`);
  }

  const styles = await readFile('src/web/styles.css', 'utf8');
  assert.match(styles, /--brand-mark:\s*#E56B1F;/);
  assert.doesNotMatch(styles, /--brand-mark-accent/);
});

test('the desktop workspace rail shows the app logo instead of the company initial', async () => {
  const workspace = await readFile('src/web/pages/workspace.tsx', 'utf8');
  assert.match(workspace, /<DingBellLogo className="size-8" aria-hidden="true" \/>/);
  assert.doesNotMatch(workspace, /Array\.from\(company\.name\.trim\(\)\)\[0\]/);
});

test('DingBell desktop icon is a transparent-capable 1024px PNG', async () => {
  const icon = await readFile('desktop/assets/icon.png');
  assert.deepEqual([...icon.subarray(0, 8)], [137, 80, 78, 71, 13, 10, 26, 10]);
  const view = new DataView(icon.buffer, icon.byteOffset, icon.byteLength);
  assert.equal(view.getUint32(16), 1024);
  assert.equal(view.getUint32(20), 1024);
  assert.equal(icon[25], 6, 'PNG color type 6 includes an alpha channel');
});
