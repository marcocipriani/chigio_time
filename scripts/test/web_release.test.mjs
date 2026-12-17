import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFile, mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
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
  const run = () => spawnSync(process.execPath, [check], { encoding: 'utf8' });
  const put = (file, content) => writeFile(join(dir, file), content);
  await put('pubspec.yaml', 'version: 1.0.0+1');
  await put('build/web/version.json', '{"version":"1.0.0","build_number":"1"}');
  await put('web/index.html', '<script>{{flutter_bootstrap_js}}</script>');
  await put('build/web/flutter_bootstrap.js', 'start()');
  await put('build/web/index.html', '<script>start()</script>');
  await put('build/web/main.dart.js', 'home-skeleton-hero');
  assert.equal(run().status, 0);
  await put('build/web/main.dart.js', 'home-skeleton-hero bootstrap-hero-shape');
  assert.match(run().stderr, /JavaScript della Home obsoleto/);
  await put('build/web/index.html', '<script>old()</script>');
  assert.match(run().stderr, /HTML o bootstrap non allineati/);
});
