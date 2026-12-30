import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// The calculator pages (Setup Log included) come from the website, so Alan's
/// changes reach the app without an app update. The website publishes them at
/// chassis-doctor.com/app-pages/<key>.html on every deploy.
///
/// Order: the newest copy from the website (when it answers quickly), then the
/// last copy downloaded, then the copy built into the app. So the pages still
/// work with no signal at the track.
class AppPageService {
  AppPageService._();
  static final instance = AppPageService._();

  static const _base = String.fromEnvironment(
    'APP_PAGES_BASE',
    defaultValue: 'https://chassis-doctor.com/app-pages',
  );
  static const _timeout = Duration(seconds: 4);

  /// A page that the app can drive (saved setups go in and out through these).
  static bool looksValid(String html) =>
      html.contains('chassisDoctorGetState') &&
      html.contains('chassisDoctorLoad') &&
      html.contains('id="root"');

  @visibleForTesting
  Future<File> cacheFile(String key) => _cacheFile(key);

  Future<File> _cacheFile(String key) async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/app-pages/$key.html');
  }

  Future<String> load({required String key, required String asset}) async {
    try {
      final res = await http
          .get(Uri.parse('$_base/$key.html'))
          .timeout(_timeout);
      if (res.statusCode == 200) {
        // Always UTF-8: a server that leaves out the charset would garble £, ° and dashes.
        final html = utf8.decode(res.bodyBytes, allowMalformed: true);
        if (looksValid(html)) {
          unawaited(_save(key, html));
          return html;
        }
      }
    } catch (e) {
      debugPrint('[APP PAGES] $key: website copy not available ($e)');
    }
    try {
      final f = await _cacheFile(key);
      if (await f.exists()) {
        final html = await f.readAsString();
        if (looksValid(html)) return html;
      }
    } catch (e) {
      debugPrint('[APP PAGES] $key: saved copy not readable ($e)');
    }
    return rootBundle.loadString(asset);
  }

  Future<void> _save(String key, String html) async {
    try {
      final f = await _cacheFile(key);
      await f.parent.create(recursive: true);
      final tmp = File('${f.path}.tmp');
      await tmp.writeAsString(html, flush: true);
      await tmp.rename(f.path);
    } catch (e) {
      debugPrint('[APP PAGES] $key: could not keep a copy ($e)');
    }
  }
}
