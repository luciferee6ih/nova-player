import 'package:flutter/foundation.dart';

enum NavMode { offline, client }

enum OfflineTab { home, replay, library, client }

enum ClientTab { home, explore, radio, library, search }

@immutable
class NavAppearance {
  const NavAppearance({
    this.glassEnabled = false,
    this.showLabels = true,
    this.blurSigma = 14.0,
    this.tintOpacity = 0.55,
    this.cornerRadius = 28.0,
    this.offlineTabOrder = const [
      OfflineTab.home,
      OfflineTab.replay,
      OfflineTab.library,
      OfflineTab.client,
    ],
  });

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
