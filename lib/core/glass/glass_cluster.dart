import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nova_player/core/theme/artwork_palette.dart';
import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';

import 'liquid_glass.dart';

/// The glass pieces to draw right now, in the widget's local coordinates.
/// Read at paint time, so a moving piece costs a repaint, never a build or
/// a layout.
typedef GlassShapes = List<RRect> Function();

/// Loads the bottom-cluster lens shader once for the whole app.
abstract final class LiquidClusterShader {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram?>? _loading;

  static ui.FragmentProgram? get program => _program;

  /// Tests: pretend the shader failed to load.
  @visibleForTesting
  static bool debugFail = false;

  static Future<ui.FragmentProgram?> ensureLoaded() {
    if (debugFail) return Future.value(null);
    return _loading ??= ui.FragmentProgram.fromAsset(
      'shaders/liquid_cluster.frag',
    ).then<ui.FragmentProgram?>((p) => _program = p).catchError((_) => null);
  }

  @visibleForTesting
  static void resetForTest() {
    _program = null;
    _loading = null;
    debugFail = false;
  }
}

bool get _shaderFiltersWork => glassShaderFiltersSupported;

/// Settings > Appearance > Liquid glass (1.1.2, off by default): whether
/// the bottom cluster is drawn with the refraction lens right now. An
/// explicit Reduce effects wins; without shader filters (Skia, the test
/// renderer) the cluster keeps the normal glass.
final liquidGlassActiveProvider = Provider<bool>((ref) {
  final s = ref.watch(
    novaFeatureSettingsProvider.select(
      (s) => (s.liquidGlassBar, s.reduceEffects),
    ),
  );
  return s.$1 && s.$2 != true && _shaderFiltersWork;
});

/// The colour the liquid glass is tinted with: the playing cover's dark
/// wash (read off the UI thread and cached per cover), or null.
final liquidGlassTintProvider = Provider<Color?>((ref) {
  if (!ref.watch(liquidGlassActiveProvider)) return null;
  final String? art = ref.watch(
    playbackProvider.select((s) => s.currentSong?.artPath),
  );
  if (art == null || art.isEmpty) return null;
  return ref.watch(artworkPaletteProvider(art)).value?.washDark;
});

/// Several glass pieces drawn with one backdrop read: one clip (the union
/// of the pieces), one backdrop filter and one painter. With Liquid glass
/// on (and shader filters available) the filter is the refraction lens;
/// otherwise the frosted blur, or a solid fill on [GlassQuality.solid].
///
/// [shapes] is read at paint time and [repaint] says when to read it
/// again: an animation moves the pieces with no rebuild or layout.
/// [backdropKey] shares the backdrop with other glass of the cluster.
class GlassCluster extends ConsumerStatefulWidget {
  const GlassCluster({
    super.key,
    required this.shapes,
    required this.repaint,
    this.backdropKey,
    this.shadow = true,
  });

  final GlassShapes shapes;
  final Listenable repaint;
  final BackdropKey? backdropKey;
  final bool shadow;

  @override
  ConsumerState<GlassCluster> createState() => _GlassClusterState();
}

class _GlassClusterState extends ConsumerState<GlassCluster> {
  ui.FragmentShader? _shader;
  bool _loading = false;

  void _ensureShader() {
    if (_shader != null || _loading) return;
    final program = LiquidClusterShader.program;
    if (program != null && !LiquidClusterShader.debugFail) {
      _shader = program.fragmentShader();
      return;
    }
    _loading = true;
    unawaited(
      LiquidClusterShader.ensureLoaded().then((p) {
        _loading = false;
        if (!mounted || p == null) return;
        setState(() => _shader = p.fragmentShader());
      }),
    );
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final GlassQuality q =
        GlassQualityOverride.of(context) ?? ref.watch(glassQualityProvider);
    final bool liquid = ref.watch(liquidGlassActiveProvider);
    final Color? coverTint = ref.watch(liquidGlassTintProvider);
    if (liquid) _ensureShader();
    final ui.FragmentShader? shader = liquid ? _shader : null;
    final GlassColors colors = GlassColors.of(context);
    final bool solid = shader == null && !q.seesThrough;

    final Widget face = CustomPaint(
      painter: _FacesPainter(
        shapes: widget.shapes,
        repaint: widget.repaint,
        colors: colors,
        solid: solid,
        lens: shader != null,
      ),
      child: const SizedBox.expand(),
    );
    Widget glass;
    if (solid) {
      glass = face;
    } else {
      final Widget filtered = shader != null
          ? ClusterLensFilter(
              key: const ValueKey('glass_cluster_lens'),
              shader: shader,
              shapes: widget.shapes,
              repaint: widget.repaint,
              tint: Color.lerp(
                colors.tint.withValues(alpha: 1),
                coverTint,
                coverTint == null ? 0 : 0.55,
              )!.withValues(alpha: colors.tint.a * 0.75),
              devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
              backdropKey: widget.backdropKey,
              child: face,
            )
          : BackdropFilter(
              key: const ValueKey('glass_cluster_blur'),
              backdropGroupKey: widget.backdropKey,
              filter: _blur(
                q == GlassQuality.lite
                    ? GlassTokens.blurSigmaLite
                    : GlassTokens.blurSigma,
              ),
              child: face,
            );
      glass = ClipPath(
        clipper: _UnionClipper(widget.shapes, widget.repaint),
        child: filtered,
      );
    }
    return IgnorePointer(
      child: RepaintBoundary(
        child: widget.shadow
            ? CustomPaint(
                painter: _ShadowsPainter(
                  shapes: widget.shapes,
                  repaint: widget.repaint,
                  color: colors.shadow,
                ),
                child: glass,
              )
            : glass,
      ),
    );
  }

  static final Map<double, ui.ImageFilter> _filters = {};
  static ui.ImageFilter _blur(double sigma) =>
      _filters[sigma] ??= ui.ImageFilter.blur(
        sigmaX: sigma,
        sigmaY: sigma,
        tileMode: TileMode.mirror,
      );
}

class _UnionClipper extends CustomClipper<Path> {
  _UnionClipper(this.shapes, Listenable repaint) : super(reclip: repaint);

  final GlassShapes shapes;

  @override
  Path getClip(Size size) {
    final Path path = Path();
    for (final RRect r in shapes()) {
      if (r.width > 0.5 && r.height > 0.5) path.addRRect(r);
    }
    return path;
  }

  @override
  bool shouldReclip(_UnionClipper old) => !identical(old.shapes, shapes);
}

class _FacesPainter extends CustomPainter {
  _FacesPainter({
    required this.shapes,
    required Listenable repaint,
    required this.colors,
    required this.solid,
    required this.lens,
  }) : super(repaint: repaint);

  final GlassShapes shapes;
  final GlassColors colors;
  final bool solid;
  final bool lens;

  @override
  void paint(Canvas canvas, Size size) {
    for (final RRect r in shapes()) {
      if (r.width <= 0.5 || r.height <= 0.5) continue;
      GlassFacePainter.paintFace(
        canvas,
        r,
        colors,
        solid: solid,
        // The lens shader tints and lights the rim itself.
        tinted: !lens,
        rim: !lens,
      );
    }
  }

  @override
  bool shouldRepaint(_FacesPainter old) =>
      !identical(old.shapes, shapes) ||
      old.colors != colors ||
      old.solid != solid ||
      old.lens != lens;
}

class _ShadowsPainter extends CustomPainter {
  _ShadowsPainter({
    required this.shapes,
    required Listenable repaint,
    required this.color,
  }) : super(repaint: repaint);

  final GlassShapes shapes;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final Paint paint = Paint()
      ..color = color
      ..maskFilter = const MaskFilter.blur(
        BlurStyle.normal,
        GlassTokens.shadowBlur / 2,
      );
    for (final RRect r in shapes()) {
      if (r.width <= 0.5 || r.height <= 0.5) continue;
      canvas.drawRRect(
        r.shift(const Offset(0, GlassTokens.shadowOffsetY)).deflate(6),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ShadowsPainter old) =>
      !identical(old.shapes, shapes) || old.color != color;
}

/// Pushes one backdrop filter whose filter is the cluster lens shader, with
/// the pieces' places (global, physical pixels) set as uniforms each time
/// it paints. At most three pieces.
class ClusterLensFilter extends SingleChildRenderObjectWidget {
  const ClusterLensFilter({
    super.key,
    required this.shader,
    required this.shapes,
    required this.repaint,
    required this.tint,
    required this.devicePixelRatio,
    this.backdropKey,
    super.child,
  });

  final ui.FragmentShader shader;
  final GlassShapes shapes;
  final Listenable repaint;
  final Color tint;
  final double devicePixelRatio;
  final BackdropKey? backdropKey;

  @override
  RenderClusterLensFilter createRenderObject(BuildContext context) =>
      RenderClusterLensFilter(
        shader: shader,
        shapes: shapes,
        repaint: repaint,
        tint: tint,
        devicePixelRatio: devicePixelRatio,
        backdropKey: backdropKey,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderClusterLensFilter renderObject,
  ) {
    renderObject
      ..shader = shader
      ..shapes = shapes
      ..repaint = repaint
      ..tint = tint
      ..devicePixelRatio = devicePixelRatio
      ..backdropKey = backdropKey;
  }
}

class RenderClusterLensFilter extends RenderProxyBox {
  RenderClusterLensFilter({
    required ui.FragmentShader shader,
    required this.shapes,
    required Listenable repaint,
    required Color tint,
    required double devicePixelRatio,
    BackdropKey? backdropKey,
  }) : _shader = shader,
       _repaint = repaint,
       _tint = tint,
       _dpr = devicePixelRatio,
       _backdropKey = backdropKey;

  ui.FragmentShader _shader;
  set shader(ui.FragmentShader v) {
    if (identical(v, _shader)) return;
    _shader = v;
    markNeedsPaint();
  }

  GlassShapes shapes;

  Listenable _repaint;
  set repaint(Listenable v) {
    if (identical(v, _repaint)) return;
    if (attached) {
      _repaint.removeListener(markNeedsPaint);
      v.addListener(markNeedsPaint);
    }
    _repaint = v;
  }

  Color _tint;
  set tint(Color v) {
    if (v == _tint) return;
    _tint = v;
    markNeedsPaint();
  }

  double _dpr;
  set devicePixelRatio(double v) {
    if (v == _dpr) return;
    _dpr = v;
    markNeedsPaint();
  }

  BackdropKey? _backdropKey;
  set backdropKey(BackdropKey? v) {
    if (v == _backdropKey) return;
    _backdropKey = v;
    markNeedsPaint();
  }

  /// The uniforms last set (tests read them).
  @visibleForTesting
  List<Rect> debugLastRects = const [];

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _repaint.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _repaint.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  BackdropFilterLayer? get layer => super.layer as BackdropFilterLayer?;

  ui.ImageFilter _filter(Offset global) {
    final double d = _dpr;
    final List<RRect> pieces = shapes()
        .where((r) => r.width > 0.5 && r.height > 0.5)
        .take(3)
        .toList();
    final List<Rect> rects = [];
    var i = 2; // 0, 1: uSize, set by the engine.
    for (int k = 0; k < 3; k++) {
      final Rect px = k < pieces.length
          ? Rect.fromLTWH(
              (pieces[k].left + global.dx) * d,
              (pieces[k].top + global.dy) * d,
              pieces[k].width * d,
              pieces[k].height * d,
            )
          : Rect.zero;
      rects.add(px);
      _shader
        ..setFloat(i++, px.left)
        ..setFloat(i++, px.top)
        ..setFloat(i++, px.width)
        ..setFloat(i++, px.height);
    }
    for (int k = 0; k < 3; k++) {
      _shader.setFloat(i++, k < pieces.length ? pieces[k].tlRadiusX * d : 0);
    }
    debugLastRects = rects;
    _shader
      ..setFloat(i++, GlassTokens.liquidZoom)
      ..setFloat(i++, GlassTokens.lensDepth * d)
      ..setFloat(i++, GlassTokens.lensBend * d)
      ..setFloat(i++, GlassTokens.lensSplit)
      ..setFloat(i++, _tint.r)
      ..setFloat(i++, _tint.g)
      ..setFloat(i++, _tint.b)
      ..setFloat(i++, _tint.a)
      ..setFloat(i++, GlassTokens.rimStrength)
      ..setFloat(i++, GlassTokens.rimWidth * d);
    return ui.ImageFilter.compose(
      outer: ui.ImageFilter.shader(_shader),
      inner: ui.ImageFilter.blur(
        sigmaX: GlassTokens.liquidBlurSigma,
        sigmaY: GlassTokens.liquidBlurSigma,
      ),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (child == null) return;
    layer ??= BackdropFilterLayer();
    layer!
      ..filter = _filter(localToGlobal(Offset.zero))
      ..backdropKey = _backdropKey;
    context.pushLayer(layer!, super.paint, offset);
  }
}
