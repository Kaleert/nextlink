import 'dart:io';

import 'package:flutter/services.dart';

Future<void> useLocalHttpProxy(HttpClient client, int port) async {
  var authority = '127.0.0.1:$port';
  if (Platform.isAndroid) {
    const channel = MethodChannel('pro.kaleert.nextlink/vpn');
    final credentials = await channel.invokeMethod<String>(
      'getLocalProxyCredentials',
    );
    if (credentials == null)
      throw StateError('Missing local proxy credentials');
    authority = '$credentials@$authority';
  }
  client.findProxy = (_) => 'PROXY $authority';
}
