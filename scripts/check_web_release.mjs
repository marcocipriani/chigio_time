import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFile, writeFile } from 'node:fs/promises';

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
const main = await built('main.dart.js');
assert.ok(main.includes('home-skeleton-hero') && !main.includes('bootstrap-hero-shape'),
  'JavaScript della Home obsoleto o non riconosciuto');

// Solo la pagina pubblicata usa un URL legato ai byte del programma.
// Il bootstrap originale resta intatto anche per le build incrementali.
const hash = createHash('sha256').update(main).digest('hex').slice(0, 16);
const entry = 'main.dart.js?v=' + hash;
const packaged = html.replace(/("mainJsPath"\s*:\s*)"main\.dart\.js"/, `$1"${entry}"`);
assert.ok(packaged !== html, 'Percorso JavaScript di Flutter non riconosciuto');
const index = await built('index.html');
assert.ok(index === html || index === packaged, 'HTML o bootstrap non allineati');
if (live) assert.ok(index === packaged, 'Eseguire prima --prepare');
if (process.argv.includes('--prepare') && index === html) {
  await writeFile(new URL('build/web/index.html', root), packaged);
}
console.log('Build Web verificata', expected);

if (live) {
  const config = JSON.parse(await read('.firebaserc'));
  const [site] = config.targets[config.projects.default].hosting.main;
  await Promise.all(['', 'index.html', 'flutter_bootstrap.js', entry, 'version.json'].map(async (path) => {
    const url = new URL(path, 'https://' + site + '.web.app/');
    const response = await fetch(url, { cache: 'no-cache', signal: AbortSignal.timeout(30000) });
    assert.ok(response.ok, url + ' HTTP ' + response.status);
    const local = await readFile(new URL('build/web/' + (url.pathname.slice(1) || 'index.html'), root));
    assert.ok(local.equals(Buffer.from(await response.arrayBuffer())), url + ' diverso dalla build');
    const policy = path === entry ? /\bmax-age=[1-9]\d*/i : /\bno-cache\b/i;
    assert.match(response.headers.get('cache-control') || '', policy, url + ' cache obsoleta');
    console.log('Verificato', url.href);
  }));
}
