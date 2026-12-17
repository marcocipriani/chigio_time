import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFile, mkdir, mkdtemp, readFile, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';

test('il numero di versione corretto non basta per pubblicare un bundle vecchio', async (t) => {
  const dir = await mkdtemp(join(tmpdir(), 'chigio-release-'));
  t.after(() => rm(dir, { recursive: true, force: true }));
  for (const sub of ['web', 'scripts', 'build/web']) {
    await mkdir(join(dir, sub), { recursive: true });
  }
  const check = join(dir, 'scripts/check_web_release.mjs');
  await copyFile(new URL('../check_web_release.mjs', import.meta.url), check);
  const run = (...args) => spawnSync(process.execPath, [check, ...args], { encoding: 'utf8' });
  const put = (file, content) => writeFile(join(dir, file), content);
  await put('pubspec.yaml', 'version: 1.0.0+1');
  await put('build/web/version.json', '{"version":"1.0.0","build_number":"1"}');
  await put('web/index.html', '<script>{{flutter_bootstrap_js}}</script>');
  const bootstrap = 'config={"mainJsPath":"main.dart.js"}';
  await put('build/web/flutter_bootstrap.js', bootstrap);
  await put('build/web/index.html', `<script>${bootstrap}</script>`);
  await put('build/web/main.dart.js', 'home-skeleton-hero');
  assert.equal(run().status, 0);
  assert.equal(run('--prepare').status, 0);
  const index = () => readFile(join(dir, 'build/web/index.html'), 'utf8');
  const packaged = await index();
  assert.match(packaged, /main\.dart\.js\?v=[a-f0-9]{16}"/);
  assert.equal(run('--prepare').status, 0);
  assert.equal(await index(), packaged);
  await put('build/web/main.dart.js', 'home-skeleton-hero changed');
  assert.match(run('--prepare').stderr, /HTML o bootstrap non allineati/);
  await put('build/web/main.dart.js', 'home-skeleton-hero bootstrap-hero-shape');
  assert.match(run().stderr, /JavaScript della Home obsoleto/);
  await put('build/web/index.html', '<script>old()</script>');
  await put('build/web/main.dart.js', 'home-skeleton-hero');
  assert.match(run().stderr, /HTML o bootstrap non allineati/);
});
