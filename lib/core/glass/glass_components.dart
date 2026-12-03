import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';

import 'liquid_glass.dart';

/// Start of the segmented control's thumb for a (fractional) [position];
/// in RTL counted from the right. Pure, for tests.
double segmentThumbOffset({
  required double position,
  required int count,
  required double segmentWidth,
  required TextDirection direction,
}) {
  final double p = direction == TextDirection.rtl
      ? (count - 1) - position
      : position;
  return p * segmentWidth;
}

/// A round Liquid Glass button (back, close, more, play...).
class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = GlassTokens.controlHeight,
    this.iconColor,
    this.iconSize = 22,
    this.filled = false,
    this.mirrorInRtl = false,
  });

  final IconData icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final Color? iconColor;
  final double iconSize;

  /// Accent-tinted glass with a black icon (the main action).
  final bool filled;

  /// Flips the icon in right-to-left layouts (directional arrows whose
  /// glyph does not mirror by itself).
  final bool mirrorInRtl;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    final bool rtl = Directionality.of(context) == TextDirection.rtl;
    Widget glyph = Icon(
      icon,
      size: iconSize,
      color: filled ? Colors.black : (iconColor ?? colors.onGlass),
    );
    if (mirrorInRtl && rtl) glyph = Transform.flip(flipX: true, child: glyph);
    final radius = BorderRadius.circular(size / 2);
    Widget button = Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: GlassPressable(
        onTap: onPressed == null
            ? null
            : () {
                AppHaptics.light();
                onPressed!();
              },
        semanticLabel: tooltip,
        borderRadius: radius,
        child: SizedBox.square(
          dimension: size,
          child: LiquidGlass(
            borderRadius: radius,
            tint: filled ? GlassTokens.accent : null,
            shadow: false,
            child: Center(child: glyph),
          ),
        ),
      ),
    );
    if (tooltip != null) button = Tooltip(message: tooltip, child: button);
    return button;
  }
}

/// A capsule Liquid Glass button with a label.
class GlassButton extends StatelessWidget {
  const GlassButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.prominent = false,
    this.expand = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// Accent glass with black text (Play, Connect...).
  final bool prominent;

  /// Fills the available width.
  final bool expand;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    final Color fg = prominent ? Colors.black : colors.onGlass;
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 20, color: fg),
          const SizedBox(width: 8),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: fg,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
    return Opacity(
      opacity: onPressed == null ? 0.45 : 1,
      child: GlassPressable(
        onTap: onPressed == null
            ? null
            : () {
                AppHaptics.light();
                onPressed!();
              },
        semanticLabel: label,
        child: SizedBox(
          height: GlassTokens.controlHeight,
          width: expand ? double.infinity : null,
          child: LiquidGlass.capsule(
            tint: prominent ? GlassTokens.accent : null,
            shadow: false,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: Center(widthFactor: 1, child: content),
          ),
        ),
      ),
    );
  }
}

/// iOS 26 segmented control: a glass capsule track with a lighter glass
/// thumb that springs to the selected segment (mirrored in RTL).
class GlassSegmentedControl<T> extends StatefulWidget {
  const GlassSegmentedControl({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
    this.height = 36,
  });

  final List<(T, String)> segments;
  final T selected;
  final ValueChanged<T> onChanged;
  final double height;

  @override
  State<GlassSegmentedControl<T>> createState() =>
      _GlassSegmentedControlState<T>();
}

class _GlassSegmentedControlState<T> extends State<GlassSegmentedControl<T>>
    with SingleTickerProviderStateMixin {
  int get _index => widget.segments
      .indexWhere((s) => s.$1 == widget.selected)
      .clamp(0, widget.segments.length - 1);

  late final AnimationController _pos = AnimationController.unbounded(
    vsync: this,
    value: _index.toDouble(),
  );

  @override
  void didUpdateWidget(covariant GlassSegmentedControl<T> old) {
    super.didUpdateWidget(old);
    final double target = _index.toDouble();
    if (_pos.value == target) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _pos.value = target;
    } else {
      _pos.animateWith(
        SpringSimulation(
          GlassTokens.springSnappy,
          _pos.value,
          target,
          _pos.velocity,
        ),
      );
    }
  }

  @override
  void dispose() {
    _pos.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    final bool light = Theme.of(context).brightness == Brightness.light;
    final TextDirection dir = Directionality.of(context);
    final int n = widget.segments.length;
    return SizedBox(
      height: widget.height,
      child: LiquidGlass.capsule(
        shadow: false,
        child: LayoutBuilder(
          builder: (context, box) {
            const double inset = 3;
            final double w = (box.maxWidth - inset * 2) / n;
            return Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _pos,
                      builder: (context, _) => Padding(
                        padding: const EdgeInsets.all(inset),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: Transform.translate(
                            offset: Offset(
                              segmentThumbOffset(
                                position: _pos.value,
                                count: n,
                                segmentWidth: w,
                                direction: dir,
                              ),
                              0,
                            ),
                            child: SizedBox(
                              width: w,
                              height: double.infinity,
                              child: DecoratedBox(
                                decoration: ShapeDecoration(
                                  shape: StadiumBorder(
                                    side: BorderSide(
                                      color: Colors.white.withValues(
                                        alpha: light ? 0.8 : 0.14,
                                      ),
                                      width: 0.8,
                                    ),
                                  ),
                                  color: Colors.white.withValues(
                                    alpha: light ? 0.9 : 0.16,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(inset),
                  child: Row(
                    children: [
                      for (int i = 0; i < n; i++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            selected: i == _index,
                            child: GestureDetector(
                              key: ValueKey('glass_segment_$i'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                if (i == _index) return;
                                AppHaptics.selection();
                                widget.onChanged(widget.segments[i].$1);
                              },
                              child: Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                  ),
                                  child: Text(
                                    widget.segments[i].$2,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: i == _index
                                          ? FontWeight.w700
                                          : FontWeight.w600,
                                      color: i == _index
                                          ? GlassTokens.accent
                                          : colors.onGlassMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// iOS 26 search field: a glass capsule with a search glyph, the text and a
/// clear button while there is text.
class GlassSearchField extends StatefulWidget {
  const GlassSearchField({
    super.key,
    this.controller,
    this.focusNode,
    this.hintText,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.autofocus = false,
    this.fieldKey,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? hintText;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final bool autofocus;

  /// Key of the inner TextField (tests).
  final Key? fieldKey;

  @override
  State<GlassSearchField> createState() => _GlassSearchFieldState();
}

class _GlassSearchFieldState extends State<GlassSearchField> {
  TextEditingController? _own;
  TextEditingController get _c => widget.controller ?? _own!;

  @override
  void initState() {
    super.initState();
    if (widget.controller == null) _own = TextEditingController();
    _c.addListener(_changed);
  }

  @override
  void didUpdateWidget(covariant GlassSearchField old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      (old.controller ?? _own)?.removeListener(_changed);
      if (widget.controller == null) {
        _own ??= TextEditingController();
      }
      _c.addListener(_changed);
    }
  }

  void _changed() => setState(() {});

  @override
  void dispose() {
    _c.removeListener(_changed);
    _own?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    return SizedBox(
      height: GlassTokens.searchFieldHeight,
      child: LiquidGlass.capsule(
        shadow: false,
        padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 20, color: colors.onGlassMuted),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                key: widget.fieldKey,
                controller: _c,
                focusNode: widget.focusNode,
                autofocus: widget.autofocus,
                cursorColor: GlassTokens.accent,
                textInputAction: TextInputAction.search,
                onChanged: widget.onChanged,
                onSubmitted: widget.onSubmitted,
                style: TextStyle(color: colors.onGlass, fontSize: 16),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: widget.hintText,
                  hintStyle: TextStyle(
                    color: colors.onGlassMuted,
                    fontSize: 16,
                  ),
                ),
              ),
            ),
            if (_c.text.isNotEmpty)
              Semantics(
                button: true,
                label: MaterialLocalizations.of(context).deleteButtonTooltip,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    _c.clear();
                    widget.onChanged?.call('');
                    widget.onClear?.call();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.onGlassMuted.withValues(alpha: 0.5),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        size: 14,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// iOS 26 top bar: glass buttons floating over the page (no bar
/// background), a small centred title that fades in as the page's large
/// title scrolls away ([scrollProgress]).
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    this.title,
    this.leading,
    this.actions = const [],
    this.showBack = false,
    this.onBack,
    this.scrollProgress = 0,
  });

  final String? title;
  final Widget? leading;
  final List<Widget> actions;
  final bool showBack;
  final VoidCallback? onBack;
  final double scrollProgress;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    final Widget? lead =
        leading ??
        (showBack
            ? GlassIconButton(
                key: const ValueKey('glass_nav_back'),
                icon: Icons.arrow_back_ios_new_rounded,
                iconSize: 19,
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                onPressed: onBack ?? () => Navigator.maybePop(context),
              )
            : null);
    return SafeArea(
      bottom: false,
      child: SizedBox(
        height: GlassTokens.navBarHeight,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(
            children: [
              ?lead,
              Expanded(
                child: Opacity(
                  opacity: scrollProgress.clamp(0.0, 1.0),
                  child: Text(
                    title ?? '',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onGlass,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              for (int i = 0; i < actions.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                actions[i],
              ],
              if (lead != null && actions.isEmpty)
                const SizedBox(width: GlassTokens.controlHeight),
            ],
          ),
        ),
      ),
    );
  }
}

/// iOS large title at the top of a page.
class GlassLargeTitle extends StatelessWidget {
  const GlassLargeTitle({super.key, required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 16, 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.onGlass,
                fontSize: 32,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                height: 1.2,
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// An inset grouped section (iOS Settings style) on glass.
class GlassSection extends StatelessWidget {
  const GlassSection({
    super.key,
    this.header,
    required this.children,
    this.footer,
  });

  final String? header;
  final List<Widget> children;
  final String? footer;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (header != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 4, 8),
              child: Text(
                header!,
                style: TextStyle(
                  color: colors.onGlassMuted,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          LiquidGlass(
            borderRadius: BorderRadius.circular(GlassTokens.radiusCard),
            shadow: false,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  for (int i = 0; i < children.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 56),
                        child: Divider(
                          height: 0.5,
                          thickness: 0.5,
                          color: colors.onGlass.withValues(alpha: 0.10),
                        ),
                      ),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
          if (footer != null)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 4, 0),
              child: Text(
                footer!,
                style: TextStyle(color: colors.onGlassMuted, fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }
}

/// A row of a [GlassSection].
class GlassListRow extends StatelessWidget {
  const GlassListRow({
    super.key,
    this.icon,
    this.iconBackground,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.chevron = false,
  });

  final IconData? icon;
  final Color? iconBackground;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(14, 8, 12, 8),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: iconBackground ?? GlassTokens.accent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 18, color: Colors.white),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: colors.onGlass,
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          subtitle!,
                          style: TextStyle(
                            color: colors.onGlassMuted,
                            fontSize: 13,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              ?trailing,
              // Material's chevron already mirrors in right-to-left.
              if (chevron)
                Icon(Icons.chevron_right_rounded, color: colors.onGlassMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A bottom sheet on Liquid Glass, floating a little off the screen edges.
Future<T?> showGlassSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = true,
  bool useRootNavigator = true,
  double maxHeightFactor = 0.9,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: useRootNavigator,
  isScrollControlled: isScrollControlled,
  backgroundColor: Colors.transparent,
  elevation: 0,
  barrierColor: Colors.black.withValues(alpha: 0.4),
  constraints: BoxConstraints(
    maxHeight: MediaQuery.sizeOf(context).height * maxHeightFactor,
  ),
  builder: (context) => GlassSheet(child: builder(context)),
);

/// The glass body of [showGlassSheet]: grabber on top, then [child].
class GlassSheet extends StatelessWidget {
  const GlassSheet({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = GlassColors.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        8,
        0,
        8,
        8 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: LiquidGlass(
        borderRadius: BorderRadius.circular(GlassTokens.radiusSheet),
        // Sheets carry long text: a denser tint keeps it readable.
        tint: Theme.of(context).brightness == Brightness.light
            ? null
            : const Color(0xFF151517),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 5,
                margin: const EdgeInsets.only(top: 8, bottom: 6),
                decoration: BoxDecoration(
                  color: colors.onGlassMuted.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
