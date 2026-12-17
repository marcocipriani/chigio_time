import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'index and Flutter bootstrap keep a structural loader until the first frame',
    () {
      final html = File('web/index.html').readAsStringSync();
      final bootstrap = File('web/flutter_bootstrap.js').readAsStringSync();

      expect(
        html,
        contains(
          'name="viewport" content="width=device-width, initial-scale=1.0"',
        ),
      );
      expect(html, contains('min-width: 800px'));
      expect(html, contains('.loader-hero { height: 300px'));
      expect(html, contains('prefers-reduced-motion: reduce'));
      expect(html, contains('prefers-color-scheme: dark'));
      expect(
        bootstrap,
        contains("window.addEventListener('flutter-first-frame'"),
      );
      expect(html, contains('id="app-loader"'));
      expect(html, contains('aria-label="Caricamento della Home"'));
      expect(html, contains('class="loader-hero"'));
      expect(html, contains('class="loader-card"'));
      expect(html, contains('<script>{{flutter_bootstrap_js}}</script>'));
      expect(html, isNot(contains('src="flutter_bootstrap.js"')));
      expect(html, isNot(contains('favicon.svg')));
      for (final manifest in ['FontManifest.json', 'AssetManifest.bin.json']) {
        expect(
          html,
          contains(
            'rel="preload" href="assets/$manifest" as="fetch" crossorigin',
          ),
        );
      }
      expect(bootstrap, contains('{{flutter_js}}'));
      expect(bootstrap, contains('{{flutter_build_config}}'));
      expect(bootstrap, contains('await appRunner.runApp()'));
      expect(
        bootstrap,
        contains("document.getElementById('app-loader')?.remove()"),
      );
    },
  );

  test(
    'Hosting revalidates the entry files without bypassing the asset cache',
    () {
      final config = jsonDecode(File('firebase.json').readAsStringSync());
      final main = (config['hosting'] as List).singleWhere(
        (site) => site['target'] == 'main',
      );
      final rule = (main['headers'] as List).singleWhere(
        (rule) => (rule['headers'] as List).any(
          (h) => h['key'] == 'Cache-Control' && h['value'] == 'no-cache',
        ),
      );
      final pattern = RegExp(rule['regex'] as String);
      for (final path in [
        '/',
        '/index.html',
        '/flutter_bootstrap.js',
        '/version.json',
      ]) {
        expect(pattern.hasMatch(path), isTrue, reason: path);
      }
      expect(pattern.hasMatch('/assets/fonts/Roboto.ttf'), isFalse);
      expect(pattern.hasMatch('/main.dart.js'), isFalse);
      expect(
        main['predeploy'],
        contains('node scripts/check_web_release.mjs --prepare'),
      );
    },
  );

  test('login uses a small bundled icon', () {
    const path = 'web/icons/web-app-manifest-192x192.png';
    expect(File(path).lengthSync(), lessThan(50000));
    expect(File('pubspec.yaml').readAsStringSync(), contains('- $path'));
    final login = File(
      'lib/features/authentication/presentation/login_screen.dart',
    ).readAsStringSync();
    expect(login, contains(path));
    expect(login, isNot(contains('assets/images/app_icon.png')));
  });
}
