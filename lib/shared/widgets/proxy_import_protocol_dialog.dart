import 'package:flutter/material.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/models/proxies/forward_proxy_config.dart';

Future<ForwardProxyProtocol?> chooseProxyImportProtocol(BuildContext context) {
  return showDialog<ForwardProxyProtocol>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text(AppLocalizations.text(context, 'Выберите протокол прокси')),
      children: [
        for (final protocol in ForwardProxyProtocol.values)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, protocol),
            child: Text(protocol.label),
          ),
        SimpleDialogOption(
          onPressed: () => Navigator.pop(context),
          child: Text(AppLocalizations.of(context)!.translate('cancel')),
        ),
      ],
    ),
  );
}
