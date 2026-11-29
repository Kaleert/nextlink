import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pub_semver/pub_semver.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppBuild {
  const AppBuild(this.version, this.code, this.flavor, this.abis);

  final Version version;
  final int code;
  final String flavor;
  final List<String> abis;

  static Future<AppBuild> installed() async {
    const channel = MethodChannel('pro.kaleert.nextlink/vpn');
    final info = await channel.invokeMapMethod<String, dynamic>('getAppBuild');
    if (info == null) throw const FormatException('Missing app version');
    return AppBuild(
      Version.parse(info['version'] as String),
      info['code'] as int,
      info['flavor'] as String,
      List<String>.from(info['abis'] as List),
    );
  }

  String get displayVersion => '$version+$code';
}

class AppUpdate {
  const AppUpdate(this.version, this.notes, this.releaseUrl, this.downloadUrl);

  final Version version;
  final String notes;
  final Uri releaseUrl;
  final Uri downloadUrl;
}

class AppUpdateChecker {
  static const _repo = 'Kaleert/nextlink';
  static const _lastCheck = 'last_app_release_check';
  static Future<AppUpdate?>? _inFlight;

  static Future<AppUpdate?> check({bool automatic = false}) async {
    if (automatic) {
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final previous = prefs.getInt(_lastCheck) ?? 0;
      if (now >= previous &&
          now - previous < const Duration(days: 1).inMilliseconds) {
        return null;
      }
      await prefs.setInt(_lastCheck, now);
    }
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  static Future<AppUpdate?> _fetch() async {
    final installed = await AppBuild.installed();
    final client = http.Client();
    try {
      final response = await client
          .get(
            Uri.https('api.github.com', '/repos/$_repo/releases', {
              'per_page': '30',
            }),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) {
        throw StateError('GitHub Releases: ${response.statusCode}');
      }
      return selectUpdate(jsonDecode(response.body) as List, installed);
    } finally {
      client.close();
    }
  }

  static AppUpdate? selectUpdate(List releases, AppBuild installed) {
    final suffix = switch (installed.flavor) {
      'original' => '',
      'shadow' => '-s',
      _ => null,
    };
    if (suffix == null) return null;

    AppUpdate? best;
    for (final release in releases.whereType<Map>()) {
      if (release['draft'] == true) continue;
      final tag = release['tag_name'];
      if (tag is! String || !RegExp(r'^v[0-9]').hasMatch(tag)) continue;
      final Version version;
      try {
        version = Version.parse(tag.substring(1));
      } on FormatException {
        continue;
      }
      if (!installed.version.isPreRelease &&
          (release['prerelease'] == true || version.isPreRelease)) {
        continue;
      }
      final build = version.build.singleOrNull;
      final releaseVersion = Version.parse(version.toString().split('+').first);
      if (build is! int ||
          build <= installed.code ||
          releaseVersion < installed.version ||
          (best != null && version <= best.version)) {
        continue;
      }
      final assets = release['assets'];
      if (assets is! List) continue;
      for (final abi in installed.abis) {
        final name = 'NextLink-$abi$suffix.apk';
        final asset = assets
            .whereType<Map>()
            .where((a) => a['name'] == name)
            .firstOrNull;
        if (asset == null) continue;
        best = AppUpdate(
          version,
          release['body']?.toString().trim() ?? '',
          Uri.https('github.com', '/$_repo/releases/tag/$tag'),
          Uri.https('github.com', '/$_repo/releases/download/$tag/$name'),
        );
        break;
      }
    }
    return best;
  }
}
