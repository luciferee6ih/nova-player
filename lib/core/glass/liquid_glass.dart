import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'glass_quality.dart';
import 'glass_tokens.dart';

export 'glass_quality.dart';
export 'glass_tokens.dart';

/// The colour of what lies behind glass in this part of the screen (the
/// artwork's colour under the player, the page's under a bar). Glass mixes
/// a little of it into its tint so it feels lit by the content below it.
class GlassTintScope extends InheritedWidget {
  const GlassTintScope({super.key, required this.color, required super.child});

  final Color? color;

  static Color? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassTintScope>()?.color;

  @override
  bool updateShouldNotify(GlassTintScope oldWidget) => oldWidget.color != color;
}

/// Forces a [GlassQuality] for a subtree (screenshots, previews in
/// Settings). Wins over [glassQualityProvider].
class GlassQualityOverride extends InheritedWidget {
  const GlassQualityOverride({
    super.key,
    required this.quality,
    required super.child,
  });

  final GlassQuality quality;

  static GlassQuality? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<GlassQualityOverride>()
      ?.quality;

  @override
  bool updateShouldNotify(GlassQualityOverride oldWidget) =>
      oldWidget.quality != quality;
}

/// Colours of one glass surface, worked out once per theme/tint change.
@immutable
class GlassColors {
  const GlassColors({
    required this.tint,
    required this.solid,
    required this.rimKey,
    required this.rimFill,
    required this.sheen,
    required this.shadow,
    required this.onGlass,
    required this.onGlassMuted,
  });

  /// Tint laid over the blurred backdrop (with its alpha).
  final Color tint;

  /// Fill when nothing is seen through (Reduce effects).
  final Color solid;

  /// Rim light facing the key light (upper left).
  final Color rimKey;

  /// Rim light facing the fill light (lower right).
  final Color rimFill;

  /// Soft top sheen inside the glass.
  final Color sheen;
  final Color shadow;

  /// Text and icons drawn on the glass.
  final Color onGlass;
  final Color onGlassMuted;

  factory GlassColors.resolve({
    required Brightness brightness,
    Color? surface,
    Color? tint,
    Color? backdrop,
  }) {
    final bool light = brightness == Brightness.light;
    final Color base =
        tint ??
        (light
            ? const Color(0xFFF8F8FA)
            : (surface != null && surface.computeLuminance() > 0.002
                  ? Color.lerp(surface, const Color(0xFF1C1C1E), 0.5)!
                  : const Color(0xFF1C1C1E)));
    // Mix a little of the content behind into the tint (adaptive tint).
    final Color mixed = backdrop == null
        ? base
        : Color.lerp(base, backdrop, light ? 0.10 : 0.16)!;
    // A coloured glass (the green play button, a dense sheet) is mostly
    // its colour; plain glass stays clear.
    final double a = tint != null
        ? GlassTokens.tintColored
        : (light ? GlassTokens.tintLight : GlassTokens.tintDark);
    return GlassColors(
      tint: mixed.withValues(alpha: a),
      solid:
          (light
                  ? Color.lerp(mixed, Colors.white, 0.3)!
                  : Color.lerp(mixed, const Color(0xFF121214), 0.25)!)
              .withValues(alpha: GlassTokens.solidOpacity),
      rimKey: Colors.white.withValues(alpha: light ? 0.85 : 0.34),
      rimFill: Colors.white.withValues(alpha: light ? 0.45 : 0.12),
      sheen: Colors.white.withValues(alpha: light ? 0.22 : 0.07),
      shadow: Colors.black.withValues(
        alpha: light
            ? GlassTokens.shadowOpacityLight
            : GlassTokens.shadowOpacityDark,
      ),
      onGlass: light ? const Color(0xFF111113) : Colors.white,
      onGlassMuted: light
          ? const Color(0xFF111113).withValues(alpha: 0.6)
          : Colors.white.withValues(alpha: 0.62),
    );
  }

  static GlassColors of(BuildContext context, {Color? tint}) {
    final theme = Theme.of(context);
    return GlassColors.resolve(
      brightness: theme.brightness,
      surface: theme.colorScheme.surface,
      tint: tint,
      backdrop: GlassTintScope.of(context),
    );
  }
}

/// Loads the lens shader once for the whole app.
abstract final class LiquidGlassShader {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  static ui.FragmentProgram? get program => _program;

  static Future<ui.FragmentProgram?> ensureLoaded() {
    return _loading ??= ui.FragmentProgram.fromAsset(
      'shaders/liquid_glass.frag',
    ).then<ui.FragmentProgram?>((p) => _program = p).catchError((_) => null);
  }
}

/// NOVA's one glass material (iOS 26 Liquid Glass): a refraction lens or a
/// frosted blur of what's behind, an adaptive tint, a rim light catching
/// the light from the upper left, a soft top sheen and a soft shadow.
///
/// Cheap by design: the rim and sheen are painted once and cached
/// (RepaintBoundary); the only per-frame work is the backdrop filter
/// itself, which the GPU does, and only while what's behind moves. Several
/// glass surfaces under one [BackdropGroup] share one backdrop read. On
/// [GlassQuality.solid] nothing reads the backdrop at all.
class LiquidGlass extends ConsumerWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(GlassTokens.radiusCard),
    ),
    this.tint,
    this.shadow = true,
    this.rim = true,
    this.padding,
    this.quality,
    this.blurSigma,
    this.opacity = 1,
  });

  /// A capsule (stadium) shaped glass, the shape of bars and controls.
  const LiquidGlass.capsule({
    super.key,
    required this.child,
    this.tint,
    this.shadow = true,
    this.rim = true,
    this.padding,
    this.quality,
    this.blurSigma,
    this.opacity = 1,
  }) : borderRadius = const BorderRadius.all(
         Radius.circular(GlassTokens.radiusCapsule),
       );

  final Widget child;
  final BorderRadius borderRadius;

  /// Base colour of the glass (null: the theme's glass grey).
  final Color? tint;
  final bool shadow;
  final bool rim;
  final EdgeInsetsGeometry? padding;

  /// Forces a quality for this surface only.
  final GlassQuality? quality;
  final double? blurSigma;

  /// Fades the whole surface (0..1), for glass that appears/disappears.
  final double opacity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    GlassQuality q =
        quality ??
        GlassQualityOverride.of(context) ??
        ref.watch(glassQualityProvider);
    // The lens needs Impeller's shader filters; elsewhere it's the blur.
    if (q == GlassQuality.lens && !_shaderFiltersWork) q = GlassQuality.blur;
    final GlassColors colors = GlassColors.of(context, tint: tint);
    Widget content = padding == null
        ? child
        : Padding(padding: padding!, child: child);

    final Widget face = RepaintBoundary(
      child: CustomPaint(
        painter: GlassFacePainter(
          borderRadius: borderRadius,
          colors: colors,
          solid: !q.seesThrough,
          rim: rim,
          // The lens shader draws its own rim and tint.
          tinted: q != GlassQuality.lens,
          rimInShader: q == GlassQuality.lens,
        ),
        child: content,
      ),
    );

    Widget glass;
    if (!q.seesThrough || opacity <= 0.01) {
      glass = ClipRRect(borderRadius: borderRadius, child: face);
    } else {
      glass = ClipRRect(
        borderRadius: borderRadius,
        child: q == GlassQuality.lens
            ? _LensBackdrop(
                borderRadius: borderRadius,
                colors: colors,
                rim: rim,
                child: face,
              )
            : BackdropFilter(
                backdropGroupKey: BackdropGroup.of(context)?.backdropKey,
                filter: _blurFilter(
                  blurSigma ??
                      (q == GlassQuality.lite
                          ? GlassTokens.blurSigmaLite
                          : GlassTokens.blurSigma),
                ),
                child: face,
              ),
      );
    }

    if (shadow) {
      glass = DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: colors.shadow,
              blurRadius: GlassTokens.shadowBlur,
              offset: const Offset(0, GlassTokens.shadowOffsetY),
              spreadRadius: -6,
            ),
          ],
        ),
        child: glass,
      );
    }
    if (opacity < 1) {
      glass = Opacity(opacity: opacity.clamp(0.0, 1.0), child: glass);
    }
    return glass;
  }

  static final Map<double, ui.ImageFilter> _filters = {};

  /// Blur + saturation boost, cached per sigma.
  static ui.ImageFilter _blurFilter(double sigma) =>
      _filters[sigma] ??= ui.ImageFilter.compose(
        outer: const ui.ColorFilter.matrix(_saturationMatrix),
        inner: ui.ImageFilter.blur(
          sigmaX: sigma,
          sigmaY: sigma,
          tileMode: TileMode.mirror,
        ),
      );
}

const double _s = GlassTokens.saturation;
const double _rw = 0.2126 * (1 - _s);
const double _gw = 0.7152 * (1 - _s);
const double _bw = 0.0722 * (1 - _s);
const List<double> _saturationMatrix = <double>[
  _rw + _s, _gw, _bw, 0, 0, //
  _rw, _gw + _s, _bw, 0, 0, //
  _rw, _gw, _bw + _s, 0, 0, //
  0, 0, 0, 1, 0, //
];

/// Paints the tint, the top sheen and the rim light of a glass surface
/// (also used on its own over surfaces that clip and blur themselves, like
/// the mini player).
class GlassFacePainter extends CustomPainter {
  GlassFacePainter({
    required this.borderRadius,
    required this.colors,
    this.solid = false,
    this.rim = true,
    this.tinted = true,
    this.rimInShader = false,
  });

  final BorderRadius borderRadius;
  final GlassColors colors;
  final bool solid;
  final bool rim;
  final bool tinted;
  final bool rimInShader;

  @override
  void paint(Canvas canvas, Size size) {
    final RRect rrect = borderRadius
        .resolve(TextDirection.ltr)
        .toRRect(Offset.zero & size)
        .scaleRadii();
    paintFace(
      canvas,
      rrect,
      colors,
      solid: solid,
      tinted: tinted,
      rim: rim && !rimInShader,
    );
  }

  /// The face of one glass piece [rrect]: fill (solid or tint), the top
  /// sheen and the rim light. Shared with GlassCluster.
  static void paintFace(
    Canvas canvas,
    RRect rrect,
    GlassColors colors, {
    bool solid = false,
    bool tinted = true,
    bool rim = true,
  }) {
    final Rect rect = rrect.outerRect;
    if (solid) {
      canvas.drawRRect(rrect, Paint()..color = colors.solid);
    } else if (tinted) {
      canvas.drawRRect(rrect, Paint()..color = colors.tint);
    }
    // Soft sheen in the top half, the light catching the glass's dome.
    canvas.drawRRect(
      rrect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.center,
          colors: [colors.sheen, colors.sheen.withValues(alpha: 0)],
        ).createShader(rect),
    );
    if (rim) {
      final double w = GlassTokens.rimWidth;
      canvas.drawRRect(
        rrect.deflate(w / 2),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              colors.rimKey,
              colors.rimKey.withValues(alpha: 0.02),
              colors.rimFill.withValues(alpha: 0.02),
              colors.rimFill,
            ],
            stops: const [0, 0.4, 0.62, 1],
          ).createShader(rect),
      );
    }
  }

  @override
  bool shouldRepaint(GlassFacePainter old) =>
      old.colors != colors ||
      old.borderRadius != borderRadius ||
      old.solid != solid ||
      old.rim != rim ||
      old.tinted != tinted ||
      old.rimInShader != rimInShader;
}

/// Whether this engine can run shader image filters (Impeller only).
bool get _shaderFiltersWork {
  try {
    return ui.ImageFilter.isShaderFilterSupported;
  } catch (_) {
    return false;
  }
}

/// The refraction lens: a BackdropFilter whose filter is the liquid glass
/// shader, told where the glass sits in the backdrop each time it moves.
/// Falls back to the blur until the shader has loaded.
class _LensBackdrop extends StatefulWidget {
  const _LensBackdrop({
    required this.borderRadius,
    required this.colors,
    required this.rim,
    required this.child,
  });

  final BorderRadius borderRadius;
  final GlassColors colors;
  final bool rim;
  final Widget child;

  @override
  State<_LensBackdrop> createState() => _LensBackdropState();
}

class _LensBackdropState extends State<_LensBackdrop> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    final program = LiquidGlassShader.program;
    if (program != null) {
      _shader = program.fragmentShader();
    } else {
      unawaited(
        LiquidGlassShader.ensureLoaded().then((p) {
          if (!mounted || p == null) return;
          setState(() => _shader = p.fragmentShader());
        }),
      );
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null || !_shaderFiltersWork) {
      // Until the shader has loaded: the frosted glass with its tint.
      return BackdropFilter(
        filter: LiquidGlass._blurFilter(GlassTokens.blurSigma),
        child: ColoredBox(color: widget.colors.tint, child: widget.child),
      );
    }
    return _LensFilter(
      shader: shader,
      borderRadius: widget.borderRadius,
      colors: widget.colors,
      rim: widget.rim,
      devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
      child: widget.child,
    );
  }
}

/// A BackdropFilter that rebuilds its shader filter from where it was
/// last painted (global position), so the lens shape lines up with the
/// glass on screen. Uniforms are only set when the rect changes.
class _LensFilter extends SingleChildRenderObjectWidget {
  const _LensFilter({
    required this.shader,
    required this.borderRadius,
    required this.colors,
    required this.rim,
    required this.devicePixelRatio,
    super.child,
  });

  final ui.FragmentShader shader;
  final BorderRadius borderRadius;
  final GlassColors colors;
  final bool rim;
  final double devicePixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderLensFilter(
    shader: shader,
    borderRadius: borderRadius,
    colors: colors,
    rim: rim,
    devicePixelRatio: devicePixelRatio,
  );

  @override
  void updateRenderObject(BuildContext context, _RenderLensFilter r) {
    r
      ..shader = shader
      ..borderRadius = borderRadius
      ..colors = colors
      ..rim = rim
      ..devicePixelRatio = devicePixelRatio;
  }
}

class _RenderLensFilter extends RenderProxyBox {
  _RenderLensFilter({
    required ui.FragmentShader shader,
    required BorderRadius borderRadius,
    required GlassColors colors,
    required bool rim,
    required double devicePixelRatio,
  }) : _shader = shader,
       _borderRadius = borderRadius,
       _colors = colors,
       _rim = rim,
       _dpr = devicePixelRatio;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader v) {
    if (identical(v, _shader)) return;
    _shader = v;
    _invalidate();
  }

  BorderRadius _borderRadius;
  set borderRadius(BorderRadius v) {
    if (v == _borderRadius) return;
    _borderRadius = v;
    _invalidate();
  }

  GlassColors _colors;
  set colors(GlassColors v) {
    if (v == _colors) return;
    _colors = v;
    _invalidate();
  }

  bool _rim;
  set rim(bool v) {
    if (v == _rim) return;
    _rim = v;
    _invalidate();
  }

  double _dpr;
  set devicePixelRatio(double v) {
    if (v == _dpr) return;
    _dpr = v;
    _invalidate();
  }

  Rect? _lastRect;
  ui.ImageFilter? _filter;

  void _invalidate() {
    _lastRect = null;
    markNeedsPaint();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  BackdropFilterLayer? get layer => super.layer as BackdropFilterLayer?;

  ui.ImageFilter _filterFor(Rect globalRect) {
    if (_filter != null && _lastRect == globalRect) return _filter!;
    _lastRect = globalRect;
    final double d = _dpr;
    final Rect px = Rect.fromLTWH(
      globalRect.left * d,
      globalRect.top * d,
      globalRect.width * d,
      globalRect.height * d,
    );
    final double radius = _borderRadius.topLeft.x
        .clamp(0, globalRect.shortestSide / 2)
        .toDouble();
    final Color t = _colors.tint;
    final s = _shader;
    var i = 2; // 0, 1: uSize, set by the engine.
    s
      ..setFloat(i++, px.left)
      ..setFloat(i++, px.top)
      ..setFloat(i++, px.width)
      ..setFloat(i++, px.height)
      ..setFloat(i++, radius * d)
      ..setFloat(i++, GlassTokens.lensDepth * d)
      ..setFloat(i++, GlassTokens.lensBend * d)
      ..setFloat(i++, GlassTokens.lensSplit)
      ..setFloat(i++, GlassTokens.saturation)
      ..setFloat(i++, t.r)
      ..setFloat(i++, t.g)
      ..setFloat(i++, t.b)
      ..setFloat(i++, t.a)
      ..setFloat(i++, _rim ? GlassTokens.rimStrength : 0)
      ..setFloat(i++, GlassTokens.rimWidth * d);
    return _filter = ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(s),
      inner: ui.ImageFilter.blur(
        sigmaX: GlassTokens.lensBlurSigma,
        sigmaY: GlassTokens.lensBlurSigma,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    final Offset global = localToGlobal(Offset.zero);
    final filter = _filterFor(global & size);
    layer ??= BackdropFilterLayer();
    layer!.filter = filter;
    context.pushLayer(layer!, super.paint, offset);
  }
}

/// A press response shared by glass controls: the glass swells a little
/// and brightens under the finger, then springs back (iOS 26).
class GlassPressable extends StatefulWidget {
  const GlassPressable({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = GlassTokens.pressScale,
    this.enabled = true,
    this.semanticLabel,
    this.borderRadius = const BorderRadius.all(
      Radius.circular(GlassTokens.radiusCapsule),
    ),
  });

  final BorderRadius borderRadius;
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  final bool enabled;
  final String? semanticLabel;

  @override
  State<GlassPressable> createState() => _GlassPressableState();
}

class _GlassPressableState extends State<GlassPressable>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );

  /// Where the finger is relative to where it landed (follows it a little,
  /// rubber-banded), and the size the press scale is worked out from.
  final ValueNotifier<Offset> _drag = ValueNotifier(Offset.zero);
  Offset? _down;

  /// The control's size, read when a finger lands (size can't be read
  /// during build).
  Size _size = Size.zero;

  void _onDown(PointerDownEvent e) {
    _down = e.localPosition;
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) _size = box.size;
  }

  void _to(double target) {
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = target;
      return;
    }
    _c.animateWith(
      SpringSimulation(GlassTokens.springSnappy, _c.value, target, _c.velocity),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    _drag.dispose();
    super.dispose();
  }

  /// Press growth relative to the control's size (a fixed ~6 px, so a wide
  /// bar swells as little as a small button does), at most [widget.scale].
  static double pressGrowth(Size size, double maxScale) {
    final double side = size.shortestSide;
    if (side <= 0) return maxScale - 1;
    return (6 / side).clamp(0.015, maxScale - 1).toDouble();
  }

  /// The finger's offset as the control shows it: it leans toward the
  /// finger, softly limited (tanh) to a fraction of its size.
  static Offset follow(Offset drag, Size size) {
    final double m = size.shortestSide;
    if (m <= 0) return Offset.zero;
    double f(double v) => m * 0.08 * _tanh(v / (m * 1.6));
    return Offset(f(drag.dx), f(drag.dy));
  }

  static double _tanh(double x) {
    final double e = math.exp(2 * x.clamp(-10.0, 10.0));
    return (e - 1) / (e + 1);
  }

  void _endDrag() {
    _down = null;
    if (_drag.value != Offset.zero) _drag.value = Offset.zero;
  }

  @override
  Widget build(BuildContext context) {
    final bool active =
        widget.enabled && (widget.onTap != null || widget.onLongPress != null);
    final bool still = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      enabled: active,
      label: widget.semanticLabel,
      child: Listener(
        onPointerDown: active ? _onDown : null,
        onPointerMove: active && !still
            ? (e) {
                final d = _down;
                if (d != null) _drag.value = e.localPosition - d;
              }
            : null,
        onPointerUp: active ? (_) => _endDrag() : null,
        onPointerCancel: active ? (_) => _endDrag() : null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: active ? (_) => _to(1) : null,
          onTapUp: active ? (_) => _to(0) : null,
          onTapCancel: active ? () => _to(0) : null,
          onTap: active ? widget.onTap : null,
          onLongPress: active ? widget.onLongPress : null,
          child: AnimatedBuilder(
            animation: Listenable.merge([_c, _drag]),
            builder: (context, child) {
              // Same tree at rest and pressed, so a press never remounts
              // the control.
              final double v = _c.value;
              final Size size = _size;
              final double grow = pressGrowth(size, widget.scale);
              final Offset lean = follow(_drag.value, size) * v.clamp(0.0, 1.0);
              return Transform.translate(
                offset: lean,
                child: Transform.scale(
                  scale: 1 + grow * v,
                  child: Stack(
                    fit: StackFit.passthrough,
                    children: [
                      child!,
                      if (v.abs() >= 0.001)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: widget.borderRadius,
                                color: Colors.white.withValues(
                                  alpha: (0.10 * v).clamp(0.0, 0.10),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
