import 'package:flutter/material.dart';
import 'package:nova_player/l10n/app_localizations.dart';

import '../playback/client_playback.dart';

/// Tells the user why a Client row did not play (offline / no stream).
/// Nothing is shown when it played.
void showClientPlayResult(
  ScaffoldMessengerState? messenger,
  AppLocalizations l10n,
  ClientPlayResult result,
  String title,
) {
  final message = switch (result) {
    ClientPlayResult.played || ClientPlayResult.superseded => null,
    ClientPlayResult.offline => l10n.offlineClientNeedsConnection,
    ClientPlayResult.notPlayable => l10n.clientNotPlayable(title),
  };
  if (message == null) return;
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
}

/// Runs [start] and reports its result; a thrown error counts as "not
/// playable".
Future<ClientPlayResult> runClientPlay(
  BuildContext context,
  String title,
  Future<ClientPlayResult> Function() start,
) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.maybeOf(context);
  ClientPlayResult result;
  try {
    result = await start();
  } catch (_) {
    result = ClientPlayResult.notPlayable;
  }
  showClientPlayResult(messenger, l10n, result, title);
  return result;
}
