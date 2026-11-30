// Which page of the Client section shows (the second bar's selection), and
// what system Back does there.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/ui/navigation/models/nav_config.dart';

export 'package:nova_player/ui/navigation/models/nav_config.dart'
    show ClientTab;

class ClientTabNotifier extends Notifier<ClientTab> {
  @override
  ClientTab build() => ClientTab.home;

  void set(ClientTab tab) => state = tab;
}

/// The selected Client page. Kept while the user is on the offline bar, so
/// coming back to Client reopens the page they left.
final clientTabProvider = NotifierProvider<ClientTabNotifier, ClientTab>(
  ClientTabNotifier.new,
);

enum ClientBackStep {
  /// Not in the Client section: Back does what it did before.
  notInClient,

  /// On a Client page other than Home: Back goes to Client Home first.
  toClientHome,

  /// On Client Home: Back leaves Client for the offline bar.
  leaveClient,
}

/// System Back at the root of the Client section (no page pushed on top).
ClientBackStep clientBackStep({
  required bool inClient,
  required ClientTab tab,
}) {
  if (!inClient) return ClientBackStep.notInClient;
  return tab == ClientTab.home
      ? ClientBackStep.leaveClient
      : ClientBackStep.toClientHome;
}
