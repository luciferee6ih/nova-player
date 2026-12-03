import 'package:flutter/foundation.dart';
import 'package:nova_player/features/client/config/client_gate.dart';

enum NavMode { offline, client }

/// The tabs of the offline (main) bar. [replay] is the Songs tab: the
/// owner's plan called that slot "Replay"; NOVA shows the Songs list there.
enum OfflineTab { home, replay, library, client }

/// The offline tabs in their shipped order.
const List<OfflineTab> kDefaultOfflineTabOrder = [
  OfflineTab.home,
  OfflineTab.replay,
  OfflineTab.library,
  OfflineTab.client,
];

enum ClientTab { home, explore, radio, library, search }

@immutable
class NavAppearance {
  const NavAppearance({
    this.glassEnabled = false,
    this.showLabels = true,
    this.blurSigma = 14.0,
    this.tintOpacity = 0.55,
    this.cornerRadius = 28.0,
    this.offlineTabOrder = kDefaultOfflineTabOrder,
  });

  /// What a fresh install gets: the glass look (drawn only where the phone
  /// is fast enough and Reduce effects is off; solid elsewhere).
  static const NavAppearance initial = NavAppearance(
    glassEnabled: true,
    tintOpacity: 0.40,
  );

  Map<String, dynamic> toJson() => {
    'glassEnabled': glassEnabled,
    'showLabels': showLabels,
    'blurSigma': blurSigma,
    'tintOpacity': tintOpacity,
    'cornerRadius': cornerRadius,
    'offlineTabOrder': [for (final t in offlineTabOrder) t.name],
  };

  /// Reads a stored value; anything missing or malformed falls back to
  /// [initial], and a tab order that is not all four tabs exactly once
  /// falls back to the default order.
  factory NavAppearance.fromJson(Map<String, dynamic> json) {
    double readNum(String key, double fallback, double min, double max) {
      final v = json[key];
      return v is num && v.isFinite
          ? v.toDouble().clamp(min, max).toDouble()
          : fallback;
    }

    final rawOrder = json['offlineTabOrder'];
    var order = kDefaultOfflineTabOrder;
    if (rawOrder is List) {
      final parsed = <OfflineTab>[
        for (final name in rawOrder)
          for (final t in OfflineTab.values)
            if (t.name == name) t,
      ];
      if (parsed.length == OfflineTab.values.length &&
          parsed.toSet().length == OfflineTab.values.length) {
        order = List.unmodifiable(parsed);
      }
    }
    // 1.1.0 migration: a saved order from a build with the Client tab keeps
    // the user's order of the other tabs and parks Client at the end, where
    // it stays hidden while the Client is gated off.
    if (!kClientEnabled) {
      order = List.unmodifiable([
        for (final t in order)
          if (t != OfflineTab.client) t,
        OfflineTab.client,
      ]);
    }
    const d = initial;
    return NavAppearance(
      glassEnabled: json['glassEnabled'] is bool
          ? json['glassEnabled'] as bool
          : d.glassEnabled,
      showLabels: json['showLabels'] is bool
          ? json['showLabels'] as bool
          : d.showLabels,
      blurSigma: readNum('blurSigma', d.blurSigma, 4, 24),
      tintOpacity: readNum('tintOpacity', d.tintOpacity, 0.15, 0.85),
      cornerRadius: readNum('cornerRadius', d.cornerRadius, 16, 36),
      offlineTabOrder: order,
    );
  }

  final bool glassEnabled;
  final bool showLabels;
  final double blurSigma;
  final double tintOpacity;
  final double cornerRadius;
  final List<OfflineTab> offlineTabOrder;

  NavAppearance copyWith({
    bool? glassEnabled,
    bool? showLabels,
    double? blurSigma,
    double? tintOpacity,
    double? cornerRadius,
    List<OfflineTab>? offlineTabOrder,
  }) {
    final nextOrder = offlineTabOrder ?? this.offlineTabOrder;
    assert(nextOrder.contains(OfflineTab.client) && nextOrder.length == 4);
    return NavAppearance(
      glassEnabled: glassEnabled ?? this.glassEnabled,
      showLabels: showLabels ?? this.showLabels,
      blurSigma: (blurSigma ?? this.blurSigma).clamp(4.0, 24.0),
      tintOpacity: (tintOpacity ?? this.tintOpacity).clamp(0.15, 0.85),
      cornerRadius: (cornerRadius ?? this.cornerRadius).clamp(16.0, 36.0),
      offlineTabOrder: List.unmodifiable(nextOrder),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NavAppearance &&
          runtimeType == other.runtimeType &&
          glassEnabled == other.glassEnabled &&
          showLabels == other.showLabels &&
          blurSigma == other.blurSigma &&
          tintOpacity == other.tintOpacity &&
          cornerRadius == other.cornerRadius &&
          listEquals(offlineTabOrder, other.offlineTabOrder);

  @override
  int get hashCode => Object.hash(
    glassEnabled,
    showLabels,
    blurSigma,
    tintOpacity,
    cornerRadius,
    Object.hashAll(offlineTabOrder),
  );
}
