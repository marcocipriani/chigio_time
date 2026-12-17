import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

const root = new URL('../', import.meta.url);
const read = (file) => readFile(new URL(file, root), 'utf8');
const built = (file) => read('build/web/' + file);
const live = process.argv.includes('--live');

const version = JSON.parse(await built('version.json'));
const expected = (await read('pubspec.yaml')).match(/^version:\s*(\S+)$/m)[1];
assert.equal(version.version + '+' + version.build_number, expected, 'Versione Web obsoleta');

// Una build interrotta può lasciare HTML nuovo e codice Dart vecchio.
const bootstrap = await built('flutter_bootstrap.js');
const html = (await read('web/index.html'))
  .replace('$FLUTTER_BASE_HREF', '/')
  .replace('{{flutter_bootstrap_js}}', () => bootstrap);
assert.ok(html === await built('index.html'), 'HTML o bootstrap non allineati');
const main = await built('main.dart.js');
assert.ok(main.includes('home-skeleton-hero') && !main.includes('bootstrap-hero-shape'),
  'JavaScript della Home obsoleto o non riconosciuto');
console.log('Build Web verificata', expected);

if (live) {
  const config = JSON.parse(await read('.firebaserc'));
  const [site] = config.targets[config.projects.default].hosting.main;
  await Promise.all(['', 'index.html', 'flutter_bootstrap.js', 'main.dart.js', 'version.json'].map(async (path) => {
    const url = new URL(path, 'https://' + site + '.web.app/');
    const response = await fetch(url, { cache: 'no-cache', signal: AbortSignal.timeout(30000) });
    assert.ok(response.ok, url + ' HTTP ' + response.status);
    const local = await readFile(new URL('build/web/' + (path || 'index.html'), root));
    assert.ok(local.equals(Buffer.from(await response.arrayBuffer())), url + ' diverso dalla build');
    assert.match(response.headers.get('cache-control') || '', /\bno-cache\b/i, url + ' cache obsoleta');
    console.log('Verificato', url.href);
  }));
}
