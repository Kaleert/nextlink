import 'dart:convert';

import 'proxy_config.dart';
import 'vless_config.dart';
import 'vmess_config.dart';
import 'hy2_config.dart';
import 'trojan_config.dart';
import 'ss_config.dart';
import 'custom_config.dart';
import 'wireguard_config.dart';
import 'forward_proxy_config.dart';

class ProxyParser {
  static ProxyConfig parse(String link) {
    final cleanLink = link.replaceFirst('\uFEFF', '').trim();
    if (cleanLink.toLowerCase().startsWith('[interface]') ||
        RegExp(
          r'^(wireguard|wg|warp|awg|amneziawg)://',
          caseSensitive: false,
        ).hasMatch(cleanLink)) {
      return WireGuardConfig.parse(cleanLink);
    }

    if (cleanLink.startsWith('{')) {
      return _parseJsonConfig(
        Map<String, dynamic>.from(_decodeJson(cleanLink) as Map),
      );
    }

    final forwardProtocol = ForwardProxyConfig.protocolForLink(cleanLink);
    if (forwardProtocol != null) {
      return ForwardProxyConfig.parseUri(cleanLink, forwardProtocol);
    }

    final lowerLink = cleanLink.toLowerCase();
    if (lowerLink.startsWith('vless://'))
      return VlessConfig.parseUri(cleanLink);
    if (lowerLink.startsWith('vmess://'))
      return VmessConfig.parseUri(cleanLink);
    if (lowerLink.startsWith('hy2://') || lowerLink.startsWith('hysteria2://'))
      return HysteriaConfig.parseUri(cleanLink);
    if (lowerLink.startsWith('trojan://'))
      return TrojanConfig.parseUri(cleanLink);
    if (lowerLink.startsWith('ss://'))
      return ShadowsocksConfig.parseUri(cleanLink);

    throw const FormatException('Неизвестный формат конфигурации');
  }

  static bool isSubscriptionLink(String text) {
    final uri = Uri.tryParse(text);
    return uri != null &&
        (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty &&
        !text.contains(RegExp(r'\s')) &&
        !ForwardProxyConfig.isExplicitHttpProxyLink(text, uri);
  }

  static List<ProxyConfig> parseSubscription(
    String rawSubData, {
    ForwardProxyProtocol? bareProxyProtocol,
  }) {
    final List<ProxyConfig> servers = [];
    String decodedText = rawSubData.replaceFirst('\uFEFF', '').trim();
    if (decodedText.toLowerCase().startsWith('[interface]')) {
      return [WireGuardConfig.parse(decodedText)];
    }

    if (!decodedText.startsWith('{') && !decodedText.startsWith('[')) {
      try {
        String normalized = decodedText
            .replaceAll('\n', '')
            .replaceAll('\r', '')
            .replaceAll(' ', '');
        while (normalized.length % 4 != 0) normalized += '=';
        decodedText = utf8
            .decode(base64Decode(normalized), allowMalformed: true)
            .trim();
      } catch (e) {}
    }

    if (decodedText.toLowerCase().startsWith('[interface]'))
      return [WireGuardConfig.parse(decodedText)];
    if (decodedText.startsWith('{') ||
        (decodedText.startsWith('[') &&
            ForwardProxyConfig.withoutScheme(
                  decodedText.split('\n').first.trim(),
                ) ==
                null)) {
      final parsedJson = _decodeJson(decodedText);

      if (parsedJson is List) {
        for (var item in parsedJson) {
          if (item is Map && _isServiceOutbound(item)) continue;
          if (item is Map && item['protocol'] is Map) {
            final protocols = item['protocol'] as Map;
            final links = ['http', 'socks']
                .map((key) => protocols[key])
                .whereType<Map>()
                .map((entry) => entry['build_connection'])
                .whereType<String>()
                .toList();
            if (links.isNotEmpty) {
              servers.addAll(links.map(parse));
              continue;
            }
          }
          servers.add(_parseJsonConfig(Map<String, dynamic>.from(item as Map)));
        }
        return servers;
      } else if (parsedJson is Map<String, dynamic>) {
        if (parsedJson.containsKey('outbounds') &&
            (parsedJson.containsKey('routing') ||
                parsedJson.containsKey('route') ||
                parsedJson.containsKey('dns'))) {
          servers.add(_parseJsonConfig(parsedJson));
          return servers;
        } else if (parsedJson.containsKey('outbounds') &&
            parsedJson['outbounds'] is List) {
          for (var item in parsedJson['outbounds']) {
            if (item is Map && _isServiceOutbound(item)) continue;
            servers.add(
              _parseJsonConfig(Map<String, dynamic>.from(item as Map)),
            );
          }
          return servers;
        } else {
          servers.add(_parseJsonConfig(parsedJson));
          return servers;
        }
      }
    }

    final lines = decodedText.split(RegExp(r'\r?\n'));
    for (var line in lines) {
      final entry = line.trim();
      if (entry.isEmpty) continue;
      final authority = ForwardProxyConfig.withoutScheme(entry);
      if (authority != null && bareProxyProtocol != null) {
        servers.add(
          ForwardProxyConfig.parseUri(
            '${bareProxyProtocol.scheme}://$authority',
            bareProxyProtocol,
          ),
        );
        continue;
      }
      try {
        servers.add(parse(entry));
      } catch (_) {
        if (ForwardProxyConfig.protocolForLink(entry) != null &&
            lines.length == 1)
          rethrow;
      }
    }

    return servers;
  }

  static bool hasSchemeLessProxies(String text) => text
      .split(RegExp(r'\r?\n'))
      .any((line) => ForwardProxyConfig.withoutScheme(line.trim()) != null);

  static dynamic _decodeJson(String text) {
    // Telegram can insert non-breaking spaces in indentation. Keep quoted
    // text byte-for-byte intact, including credentials and escaped quotes.
    final cleaned = text.replaceAllMapped(
      RegExp(r'"(?:[^"\\]|\\[\s\S])*"|[\u00A0\u2007\u202F\uFEFF]'),
      (match) => match[0]!.startsWith('"') ? match[0]! : ' ',
    );
    try {
      return jsonDecode(cleaned);
    } on FormatException {
      throw const FormatException('Некорректный JSON конфигурации.');
    }
  }

  static bool _isServiceOutbound(Map map) => const {
    'freedom',
    'blackhole',
    'dns',
    'direct',
    'block',
  }.contains(map['protocol'] ?? map['type']);

  static ProxyConfig _parseJsonConfig(Map<String, dynamic> map) {
    if (map.containsKey('outbounds') || map.containsKey('endpoints')) {
      return CustomConfig.parseJson(jsonEncode(map));
    }
    final kind = (map['type'] ?? map['protocol'])?.toString().toLowerCase();
    final fields = map.keys
        .map((k) => k.toLowerCase().replaceAll('_', ''))
        .toSet();
    if (['wireguard', 'awg'].contains(kind) &&
        map['address'] is List &&
        map['peers'] is List) {
      return CustomConfig.parseJson(jsonEncode(map));
    }
    if (['wireguard', 'warp', 'awg', 'amneziawg'].contains(kind) ||
        fields.contains('privatekey') ||
        fields.contains('interface')) {
      return WireGuardConfig.fromJson(map);
    }
    if (![
      'vless',
      'vmess',
      'hysteria',
      'hysteria2',
      'trojan',
      'shadowsocks',
      'socks',
      'http',
      'tuic',
      'ssh',
      'shadowtls',
      'selector',
      'urltest',
    ].contains(kind)) {
      throw const FormatException(
        'JSON не содержит поддерживаемой конфигурации.',
      );
    }
    if ((kind == 'socks' || kind == 'http') &&
        map['server'] is String &&
        map['server_port'] != null &&
        map.keys.every(
          const {
            'type',
            'tag',
            'remarks',
            'name',
            'server',
            'server_port',
            'version',
            'username',
            'password',
          }.contains,
        ) &&
        (kind != 'socks' || ['5', null].contains(map['version']?.toString()))) {
      return ForwardProxyConfig(
        kind: kind == 'socks'
            ? ForwardProxyProtocol.socks5
            : ForwardProxyProtocol.http,
        name: (map['remarks'] ?? map['name'] ?? map['tag'] ?? map['server'])
            .toString(),
        address: map['server'] as String,
        port: int.tryParse(map['server_port'].toString()) ?? 0,
        username: map['username']?.toString() ?? '',
        password: map['password']?.toString() ?? '',
      );
    }
    return CustomConfig.parseJson(jsonEncode(map));
  }

  static ProxyConfig fromMap(Map<String, dynamic> map) {
    ProxyConfig config;

    if (map['classType'] == 'WireGuardConfig') {
      config = WireGuardConfig.parse(map['configText'] as String);
    } else if (map['classType'] == 'CustomConfig') {
      config = CustomConfig.parseJson(map['jsonString']);
    } else {
      config = parse(map['uri']);
    }

    config.name = map['name'] ?? config.name;
    config.isActive = map['isActive'] ?? false;
    config.rawJsonOverride = map['rawJsonOverride'];
    config.fp = map['fp'] ?? config.fp;

    return config;
  }
}
