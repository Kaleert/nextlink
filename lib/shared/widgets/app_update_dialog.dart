import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/localization/app_localizations.dart';
import '../../core/utils/app_update_checker.dart';
import 'custom_notification.dart';

Future<void> showAppUpdateDialog(BuildContext context, AppUpdate update) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(
        AppLocalizations.text(
          context,
          'Доступен NextLink {0}',
          args: [update.version],
        ),
      ),
      content: update.notes.isEmpty
          ? null
          : SingleChildScrollView(child: Text(update.notes)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: Text(AppLocalizations.text(context, 'Позже')),
        ),
        TextButton(
          onPressed: () => _open(dialogContext, update.releaseUrl),
          child: Text(AppLocalizations.text(context, 'Страница релиза')),
        ),
        FilledButton(
          onPressed: () => _open(dialogContext, update.downloadUrl),
          child: Text(AppLocalizations.text(context, 'Скачать APK')),
        ),
      ],
    ),
  );
}

Future<void> _open(BuildContext context, Uri uri) async {
  try {
    const channel = MethodChannel('pro.kaleert.nextlink/vpn');
    await channel.invokeMethod<void>('openExternalUrl', uri.toString());
  } on PlatformException {
    if (context.mounted) {
      CustomNotification.show(
        context,
        AppLocalizations.text(
          context,
          'Не удалось открыть страницу обновления',
        ),
        isError: true,
      );
    }
  }
}
