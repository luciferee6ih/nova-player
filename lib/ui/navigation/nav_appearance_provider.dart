// The bar customisation (Settings > Appearance > Customise bars): glass,
// labels, blur, tint, corner radius and the offline tab order. Drives the
// offline pill bar and the Client bar; persisted in LocalJsonStore like the
// other v2 settings, so it needs no Isar migration.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/core/services/storage/local_json_store.dart';

import 'models/nav_config.dart';

export 'models/nav_config.dart';

class NavAppearanceNotifier extends Notifier<NavAppearance> {
  static const storeKey = 'nova_nav_appearance_v1';

  /// Set once the user changed something, so a slow disk read that lands
  /// later never overwrites the newer choice.
  bool _touched = false;

  @override
  NavAppearance build() {
    ref.onDispose(() {
      final pending = _save != null ? _latest : null;
      _save?.cancel();
      _save = null;
      if (pending != null) LocalJsonStore.write(storeKey, pending.toJson());
    });
    final cached = LocalJsonStore.readSync(storeKey);
    if (cached is Map) {
      return NavAppearance.fromJson(Map<String, dynamic>.from(cached));
    }
    _load();
    return NavAppearance.initial;
  }

  Future<void> _load() async {
    final raw = await LocalJsonStore.read(storeKey);
    if (raw is Map && !_touched && ref.mounted) {
      state = NavAppearance.fromJson(Map<String, dynamic>.from(raw));
    }
  }

  Timer? _save;
  NavAppearance? _latest;

  /// Applies [next] at once (the bars follow a slider live) and writes it
  /// to disk once the changes settle, not on every slider frame.
  void set(NavAppearance next) {
    _touched = true;
    if (next == state) return;
    state = next;
    _latest = next;
    _save?.cancel();
    _save = Timer(saveDelay, flush);
  }

  /// How long changes settle before they are written.
  static const Duration saveDelay = Duration(milliseconds: 400);

  /// Writes the current value now (also when the sheet closes).
  Future<void> flush() async {
    _save?.cancel();
    _save = null;
    final value = _latest ?? state;
    await LocalJsonStore.write(storeKey, value.toJson());
  }
}

final navAppearanceProvider =
    NotifierProvider<NavAppearanceNotifier, NavAppearance>(
      NavAppearanceNotifier.new,
    );

/// The root tab each offline bar slot opens.
NavItem navItemForOfflineTab(OfflineTab tab) => switch (tab) {
  OfflineTab.home => NavItem.home,
  OfflineTab.replay => NavItem.songs,
  OfflineTab.library => NavItem.library,
  OfflineTab.client => NavItem.client,
};
