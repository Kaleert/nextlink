import 'package:flutter_test/flutter_test.dart';
import 'package:nextlink/core/engine/config_builder.dart';
import 'package:nextlink/core/providers/chains_provider.dart';
import 'package:nextlink/core/providers/settings_provider.dart';
import 'package:nextlink/core/models/proxies/forward_proxy_config.dart';
import 'package:nextlink/core/models/proxies/proxy_parser.dart';

void main() {
  test('old installations move the default proxy check to HTTPS', () {
    const customProbe = 'http://checks.example/health';
    expect(SettingsState().pingUrl, SettingsState.defaultPingUrl);
    expect(
      SettingsState.fromMap({'pingUrl': 'http://www.gstatic.com/generate_204'})
          .pingUrl,
      SettingsState.defaultPingUrl,
    );
    expect(
      SettingsState.fromMap({'pingUrl': customProbe}).pingUrl,
      customProbe,
    );
  });

  test('scheme-less exports can be assigned to a protocol without losing credentials', () {
    const exports = [
      'proxy.example:1080:alice:p:a',
      'alice:p%3Aa@proxy.example:1080',
      '[2001:db8::1]:1080:alice:p:a',
    ];
    for (final text in exports) {
      expect(ProxyParser.hasSchemeLessProxies(text), isTrue);
      final result =
          ProxyParser.parseSubscription(
                text,
                bareProxyProtocol: ForwardProxyProtocol.socks5,
              ).single
              as ForwardProxyConfig;
      expect(result.username, 'alice');
      expect(result.password, 'p:a');
      expect(result.port, 1080);
      expect(ProxyParser.fromMap(result.toMap()).uniqueKey, result.uniqueKey);
    }
  });

  test('proxy links and subscription URLs reach different import paths', () {
    const links = [
      'socks5://alice:pass@proxy.example:1080',
      'http://alice:pass@proxy.example:8080',
      'https://[2001:db8::1]:443',
    ];
    for (final link in links) {
      expect(ProxyParser.isSubscriptionLink(link), isFalse);
      final config = ProxyParser.parse(link) as ForwardProxyConfig;
      expect(ProxyParser.parse(config.toUri()).uniqueKey, config.uniqueKey);
    }
    expect(
      ProxyParser.isSubscriptionLink('https://provider.example:8443/feed?id=1'),
      isTrue,
    );
  });

  test(
    'scheme selects the proxy protocol and an explicit port is preserved',
    () {
      for (final kind in ForwardProxyProtocol.values) {
        final config = ProxyParser.parse(
          '${kind.scheme}://alice:pass@proxy.example:10990',
        ) as ForwardProxyConfig;
        expect(config.kind, kind);
        expect(
          (ProxyParser.fromMap(config.toMap()) as ForwardProxyConfig).port,
          10990,
        );
        final settings = SettingsState();
        final singBox = SingBoxConfigBuilder(
          activeProxy: config,
          settings: settings,
          customRules: [],
        ).build();
        final xray = XrayConfigBuilder(
          activeProxy: config,
          settings: settings,
          customRules: [],
        ).build();
        Map proxy(Map built) => (built['outbounds'] as List).firstWhere(
          (node) => node['tag'] == 'proxy',
        );
        expect(proxy(singBox)['server_port'], 10990);
        expect(proxy(xray)['settings']['servers'][0]['port'], 10990);
      }
    },
  );

  test(
    'Telegram indentation is normalized without changing the proxy secret',
    () {
      const text =
          '{\n\u00a0"type": "socks",\n\u202f"server": "proxy.example",'
          '\n"server_port": 1080, "version": "5", "username": "alice",'
          '\n"password": "p\u00a0ass\\"word"}';
      final config =
          ProxyParser.parseSubscription(text).single as ForwardProxyConfig;
      expect(config.password, 'p\u00a0ass"word');
    },
  );

  test('provider JSON imports both proxy links from an exported entry', () {
    const text = '''
    [{"protocol":{
      "http":{"build_connection":"http://alice:pass@proxy.example:8080"},
      "socks":{"build_connection":"socks5://alice:pass@proxy.example:1080"}
    }}]
    ''';
    expect(
      ProxyParser.parseSubscription(text).map((config) => config.protocol),
      ['HTTP', 'SOCKS5'],
    );
  });

  test('both cores build an authenticated SOCKS5 to HTTPS chain', () {
    final socks = ProxyParser.parse('socks5://alice:pass@socks.example:1080');
    final https = ProxyParser.parse('https://bob:secret@https.example:443');
    final chain = ProxyChain(id: 'test', name: 'Test', nodes: [socks, https]);
    final settings = SettingsState();
    final singBox = SingBoxConfigBuilder(
      activeProxy: socks,
      settings: settings,
      customRules: [],
      activeChain: chain,
    ).build();
    final xray = XrayConfigBuilder(
      activeProxy: socks,
      settings: settings,
      customRules: [],
      activeChain: chain,
    ).build();
    Map outbound(Map config, String tag) =>
        (config['outbounds'] as List).firstWhere((node) => node['tag'] == tag);

    final singBoxSocks = outbound(singBox, 'chain-node-0');
    expect(singBoxSocks['version'], '5');
    expect(singBoxSocks['username'], 'alice');
    final singBoxHttps = outbound(singBox, 'proxy');
    expect(singBoxHttps['type'], 'http');
    expect(singBoxHttps['tls']['server_name'], 'https.example');
    expect(singBoxHttps['detour'], 'chain-node-0');

    final xraySocks = outbound(xray, 'chain-node-0');
    expect(xraySocks['protocol'], 'socks');
    expect(xraySocks['settings']['servers'][0]['users'][0]['pass'], 'pass');
    final xrayHttps = outbound(xray, 'proxy');
    expect(xrayHttps['streamSettings']['security'], 'tls');
    expect(
      xrayHttps['streamSettings']['sockopt']['dialerProxy'],
      'chain-node-0',
    );
  });
}
