import 'package:nova_player/ui/navigation/models/nav_config.dart';

/// Whether the online Client (YouTube Music / Spotify section, its tab, its
/// bar, its settings and its entry points) is shown in this build.
///
/// Off until the Client rewrite is done (owner, v1.5.0): the code stays in
/// the app, but nothing reaches it. Same kind of gate as kMrTehranEnabled.
const bool kClientEnabled = false;

/// The offline tabs the bars show: the user's order, without Client while
/// it is gated off.
List<OfflineTab> visibleOfflineTabs(List<OfflineTab> order) => kClientEnabled
    ? order
    : [
        for (final t in order)
          if (t != OfflineTab.client) t,
      ];
