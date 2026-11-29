import 'proxy_config.dart';

enum ForwardProxyProtocol {
  socks5('SOCKS5', 'socks5', 1080),
  http('HTTP', 'http', 80),
  https('HTTPS', 'https', 443);

  const ForwardProxyProtocol(this.label, this.scheme, this.defaultPort);

  final String label;
  final String scheme;
  final int defaultPort;
}

class ForwardProxyConfig extends ProxyConfig {
  ForwardProxyConfig({
    required this.kind,
    required super.name,
    required super.address,
    required super.port,
    this.username = '',
    this.password = '',
  }) : super(protocol: kind.label) {
    if (!isValidHost(address) || port < 1 || port > 65535) {
      throw const FormatException('Некорректный адрес или порт прокси.');
    }
    if (username.isEmpty && password.isNotEmpty) {
      throw const FormatException('Укажите имя пользователя прокси.');
    }
  }

  final ForwardProxyProtocol kind;
  final String username;
  final String password;

  static bool isValidHost(String host) =>
      host.isNotEmpty &&
      !RegExp(r'[\s/?#@\[\]]').hasMatch(host) &&
      (!host.contains(':') || _isIpv6(host));

  static bool _isIpv6(String host) {
    try {
      Uri.parseIPv6Address(host);
      return true;
    } on FormatException {
      return false;
    }
  }

  static ForwardProxyProtocol? protocolForLink(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null || uri.host.isEmpty) return null;
    return switch (uri.scheme) {
      'socks' || 'socks5' || 'socks5h' => ForwardProxyProtocol.socks5,
      'http' => ForwardProxyProtocol.http,
      'https' => ForwardProxyProtocol.https,
      _ => null,
    };
  }

  static bool isExplicitHttpProxyLink(String value, Uri uri) =>
      (uri.path.isEmpty || uri.path == '/') &&
      !uri.hasQuery &&
      (uri.userInfo.isNotEmpty ||
          RegExp(
            r'^https?://[^/?#]+:\d+(?:[/?#]|$)',
            caseSensitive: false,
          ).hasMatch(value));

  static ForwardProxyConfig parseUri(String value, ForwardProxyProtocol kind) {
    try {
      final uri = Uri.parse(value);
      if ((uri.path.isNotEmpty && uri.path != '/') || uri.hasQuery) {
        throw const FormatException();
      }
      final credentials = uri.userInfo.split(':');
      return ForwardProxyConfig(
        kind: kind,
        name: uri.fragment.isEmpty ? '${kind.label} ${uri.host}' : uri.fragment,
        address: uri.host,
        port: uri.hasPort ? uri.port : kind.defaultPort,
        username: Uri.decodeComponent(credentials.first),
        password: Uri.decodeComponent(credentials.skip(1).join(':')),
      );
    } on FormatException {
      throw const FormatException('Некорректная конфигурация прокси.');
    } on ArgumentError {
      throw const FormatException('Некорректная конфигурация прокси.');
    }
  }

  // The two scheme-less export formats require the user to select a protocol.
  static String? withoutScheme(String value) {
    if (value.contains('://')) return null;
    final match = RegExp(r'^([^:@\s]+|\[[^\]]+\]):(\d{1,5}):([^:\s]+):(\S+)$')
        .firstMatch(value);
    final authority = match == null
        ? value
        : '${Uri.encodeComponent(match[3]!)}:${Uri.encodeComponent(match[4]!)}@${match[1]}:${match[2]}';
    final uri = Uri.tryParse('socks5://$authority');
    if (uri == null ||
        !isValidHost(uri.host) ||
        !uri.hasPort ||
        uri.port < 1 ||
        uri.port > 65535 ||
        uri.path.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        value.contains(RegExp(r'\s'))) {
      return null;
    }
    return authority;
  }

  @override
  String toUri() {
    final host = address.contains(':') ? '[$address]' : address;
    final userInfo = username.isEmpty
        ? ''
        : '${Uri.encodeComponent(username)}:${Uri.encodeComponent(password)}@';
    return '${kind.scheme}://$userInfo$host:$port#${Uri.encodeComponent(name)}';
  }

  @override
  Map<String, dynamic> toOutboundJson() => {
    'protocol': kind == ForwardProxyProtocol.socks5 ? 'socks' : 'http',
    'tag': 'proxy',
    'settings': {
      'servers': [
        {
          'address': address,
          'port': port,
          if (username.isNotEmpty)
            'users': [
              {'user': username, 'pass': password},
            ],
        },
      ],
    },
    if (kind == ForwardProxyProtocol.https)
      'streamSettings': {
        'security': 'tls',
        'tlsSettings': {'serverName': address},
      },
  };
}
