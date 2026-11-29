import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/features/settings/presentation/widgets/settings_widgets.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/widgets/common/setup_kit.dart';

/// Redirect URI the user registers in their own Spotify developer app.
const kSpotifyRedirectUri = 'novaplayer://spotify-auth';

/// Links the user's own Spotify account to NOVA Client.
///
/// Signed out it walks through the one-time developer-app setup (Spotify's
/// Development Mode needs each user's own Client ID) and the sign-in;
/// with [connectedName] set it shows the linked account instead.
///
/// Holds no auth logic of its own: the host runs the PKCE sign-in in
/// [onSignIn] and passes the result back in. Built from the settings
/// screens' pieces ([SettingsHeader], [SettingsGroupCard], the settings
/// card tint) over the Account screen's [SetupBackground].
class SpotifyConnectScreen extends StatefulWidget {
  const SpotifyConnectScreen({
    super.key,
    required this.onSignIn,
    this.onBack,
    this.onLater,
    this.onDisconnect,
    this.onOpenDeveloperSite,
    this.initialClientId = '',
    this.connectedName,
    this.connectedAvatar,
    this.signingIn = false,
    this.reduceEffects = false,
  });

  /// Called with the trimmed Client ID when the user taps Sign in.
  final ValueChanged<String> onSignIn;
  final VoidCallback? onBack;
  final VoidCallback? onLater;
  final VoidCallback? onDisconnect;

  /// Opens developer.spotify.com; the step shows no open button when null.
  final VoidCallback? onOpenDeveloperSite;
  final String initialClientId;

  /// The Spotify display name once connected; null while signed out.
  final String? connectedName;

  /// The Spotify profile picture, if the account has one.
  final ImageProvider? connectedAvatar;

  /// Shows progress on the sign-in button while the browser flow runs.
  final bool signingIn;

  /// Settings > Reduce effects (or a slow phone): skips the animated
  /// backdrop and plays no decorative motion.
  final bool reduceEffects;

  bool get isConnected => connectedName != null;

  @override
  State<SpotifyConnectScreen> createState() => _SpotifyConnectScreenState();
}

class _SpotifyConnectScreenState extends State<SpotifyConnectScreen> {
  late final _clientId = TextEditingController(text: widget.initialClientId);

  @override
  void dispose() {
    _clientId.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted) return;
    AppHaptics.light();
    _clientId.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  void _signIn() {
    final id = _clientId.text.trim();
    if (id.isEmpty || widget.signingIn) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.onSignIn(id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final base = Theme.of(context);
    final page = SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(22, 12, 12, 4),
            child: Row(
              children: [
                Expanded(
                  child: SettingsHeader(
                    title: l10n.spotifyConnectTitle,
                    onBack: widget.onBack == null
                        ? null
                        : () {
                            AppHaptics.light();
                            widget.onBack!();
                          },
                  ),
                ),
                if (!widget.isConnected && widget.onLater != null)
                  TextButton(
                    key: const Key('spotify_later_button'),
                    onPressed: () {
                      AppHaptics.light();
                      widget.onLater!();
                    },
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(
                      l10n.spotifyConnectLater,
                      style: AppFonts.settingsStyle(
                        color: Colors.white.withValues(alpha: 0.7),
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 10),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              physics: const NovaScrollPhysics(),
              padding: const EdgeInsetsDirectional.fromSTEB(22, 10, 22, 12),
              children: widget.isConnected
                  ? [_ConnectedCard(screen: widget)]
                  : [
                      _IntroCard(text: l10n.spotifyConnectIntro),
                      _SectionLabel(l10n.spotifyConnectSetupTitle),
                      _SetupSteps(
                        clientId: _clientId,
                        onPaste: _paste,
                        onSubmit: _signIn,
                        onOpenDeveloperSite: widget.onOpenDeveloperSite,
                      ),
                    ],
            ),
          ),
          if (!widget.isConnected)
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(22, 4, 22, 10),
              child: _SignInFooter(
                clientId: _clientId,
                signingIn: widget.signingIn,
                onSignIn: _signIn,
              ),
            ),
        ],
      ),
    );

    return Theme(
      data: settingsTheme(base),
      child: Material(
        color: base.colorScheme.surface,
        child: widget.reduceEffects
            ? page
            : SetupBackground(color: base.colorScheme.surface, child: page),
      ),
    );
  }
}

TextStyle _title([double size = 15]) => AppFonts.settingsStyle(
  color: Colors.white,
  fontSize: size,
  fontWeight: FontWeight.w500,
);

TextStyle _muted([double size = 13]) => AppFonts.settingsStyle(
  color: Colors.white.withValues(alpha: 0.4),
  fontSize: size,
  height: 1.35,
);

BorderRadius _cardRadius() => BorderRadius.circular(15);

/// Settings section title (same look as the category screens' titles).
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(2, 18, 0, 10),
      child: Text(
        text,
        style: AppFonts.settingsStyle(
          color: Colors.white.withValues(alpha: 0.7),
          fontSize: 16,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

/// Accent icon tile + what connecting brings.
class _IntroCard extends StatelessWidget {
  const _IntroCard({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 16, 14),
      decoration: BoxDecoration(
        color: SettingsCardTint.of(context, kSettingsCard),
        borderRadius: _cardRadius(),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.library_music_rounded,
              color: scheme.primary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: AppFonts.settingsStyle(
                color: Colors.white.withValues(alpha: 0.75),
                fontSize: 13.5,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The three developer-app steps, one settings card.
class _SetupSteps extends StatelessWidget {
  const _SetupSteps({
    required this.clientId,
    required this.onPaste,
    required this.onSubmit,
    required this.onOpenDeveloperSite,
  });

  final TextEditingController clientId;
  final VoidCallback onPaste;
  final VoidCallback onSubmit;
  final VoidCallback? onOpenDeveloperSite;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SettingsGroupCard(
      children: [
        _Step(
          number: 1,
          title: l10n.spotifyConnectStep1Title,
          description: l10n.spotifyConnectStep1Desc,
          trailing: onOpenDeveloperSite == null
              ? null
              : IconButton(
                  tooltip: l10n.spotifyConnectOpenSite,
                  onPressed: () {
                    AppHaptics.light();
                    onOpenDeveloperSite!();
                  },
                  icon: const Icon(
                    LucideIcons.arrowUpRight,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
        ),
        _Step(
          number: 2,
          title: l10n.spotifyConnectStep2Title,
          description: l10n.spotifyConnectStep2Desc,
          child: const _RedirectUriChip(),
        ),
        _Step(
          number: 3,
          title: l10n.spotifyConnectStep3Title,
          description: l10n.spotifyConnectStep3Desc,
          child: _ClientIdField(
            controller: clientId,
            onPaste: onPaste,
            onSubmit: onSubmit,
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.number,
    required this.title,
    required this.description,
    this.trailing,
    this.child,
  });

  final int number;
  final String title;
  final String description;
  final Widget? trailing;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    return Padding(
      padding: EdgeInsetsDirectional.fromSTEB(
        16,
        12,
        trailing == null ? 16 : 6,
        12,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            child: Text(
              NumberFormat.decimalPattern(locale).format(number),
              style: AppFonts.settingsStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                height: 1,
              ),
            ),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(top: 3),
                  child: Text(title, style: _title()),
                ),
                const SizedBox(height: 3),
                Text(description, style: _muted()),
                if (child != null) ...[const SizedBox(height: 10), child!],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 4), trailing!],
        ],
      ),
    );
  }
}

/// The redirect URI (always left-to-right) with a copy button.
class _RedirectUriChip extends StatefulWidget {
  const _RedirectUriChip();

  @override
  State<_RedirectUriChip> createState() => _RedirectUriChipState();
}

class _RedirectUriChipState extends State<_RedirectUriChip> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    AppHaptics.light();
    await Clipboard.setData(const ClipboardData(text: kSpotifyRedirectUri));
    if (!mounted) return;
    setState(() => _copied = true);
    _reset?.cancel();
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final reduced = Motion.reducedOf(context);
    return Material(
      color: Colors.white.withValues(alpha: 0.06),
      borderRadius: BorderRadius.circular(10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _copy,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  kSpotifyRedirectUri,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.start,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppFonts.settingsStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Semantics(
                liveRegion: true,
                child: AnimatedSwitcher(
                  duration: Duration(milliseconds: reduced ? 0 : 180),
                  child: Row(
                    key: ValueKey(_copied),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _copied ? LucideIcons.check : LucideIcons.copy,
                        size: 15,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _copied
                            ? l10n.spotifyConnectCopied
                            : l10n.spotifyConnectCopy,
                        style: AppFonts.settingsStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Settings-style field; the ID itself is typed left-to-right.
class _ClientIdField extends StatelessWidget {
  const _ClientIdField({
    required this.controller,
    required this.onPaste,
    required this.onSubmit,
  });

  final TextEditingController controller;
  final VoidCallback onPaste;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      height: 48,
      padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Expanded(
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: controller,
              builder: (context, value, _) => TextField(
                key: const Key('spotify_client_id_field'),
                controller: controller,
                cursorColor: Colors.white,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => onSubmit(),
                // The hint follows the UI direction; an entered ID reads LTR.
                textDirection: value.text.isEmpty ? null : TextDirection.ltr,
                style: AppFonts.settingsStyle(
                  color: Colors.white,
                  fontSize: 14,
                ),
                decoration: InputDecoration(
                  hintText: l10n.spotifyConnectClientIdHint,
                  hintStyle: AppFonts.settingsStyle(
                    color: Colors.white.withValues(alpha: 0.2),
                    fontSize: 14,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                ),
              ),
            ),
          ),
          TextButton.icon(
            key: const Key('spotify_paste_button'),
            onPressed: onPaste,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              minimumSize: const Size(0, 36),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            icon: const Icon(LucideIcons.clipboardPaste, size: 15),
            label: Text(
              l10n.spotifyConnectPaste,
              style: AppFonts.settingsStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Accent pill (sign in) and the privacy note, pinned under the list.
class _SignInFooter extends StatelessWidget {
  const _SignInFooter({
    required this.clientId,
    required this.signingIn,
    required this.onSignIn,
  });

  final TextEditingController clientId;
  final bool signingIn;
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: clientId,
          builder: (context, value, _) {
            final enabled = value.text.trim().isNotEmpty && !signingIn;
            final label = enabled
                ? scheme.onPrimary
                : Colors.white.withValues(alpha: 0.35);
            return Semantics(
              button: true,
              enabled: enabled,
              child: SetupPressable(
                key: const Key('spotify_sign_in_button'),
                onTap: enabled ? onSignIn : null,
                // Opaque even when disabled, so the backdrop doesn't show
                // through the pill.
                child: AnimatedContainer(
                  duration: Duration(
                    milliseconds: Motion.reducedOf(context) ? 0 : 200,
                  ),
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: enabled || signingIn
                        ? scheme.primary
                        : Color.alphaBlend(
                            scheme.primary.withValues(alpha: 0.22),
                            kSettingsCard,
                          ),
                    borderRadius: BorderRadius.circular(27),
                  ),
                  child: signingIn
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: scheme.onPrimary,
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.login_rounded, color: label, size: 20),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                l10n.authSignInSpotify,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppFonts.settingsStyle(
                                  color: label,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 6, top: 1),
              child: Icon(
                LucideIcons.lockKeyhole,
                size: 13,
                color: Colors.white.withValues(alpha: 0.4),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(l10n.spotifyConnectPrivacy, style: _muted(12)),
            ),
          ],
        ),
      ],
    );
  }
}

/// The linked account: photo (or a person glyph), name, status, Disconnect.
class _ConnectedCard extends StatelessWidget {
  const _ConnectedCard({required this.screen});
  final SpotifyConnectScreen screen;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final avatar = screen.connectedAvatar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(18, 18, 18, 18),
          decoration: BoxDecoration(
            color: SettingsCardTint.of(context, kSettingsCard),
            borderRadius: _cardRadius(),
          ),
          child: Row(
            children: [
              Container(
                width: 62,
                height: 62,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF1C1C1C),
                  image: avatar == null
                      ? null
                      : DecorationImage(image: avatar, fit: BoxFit.cover),
                ),
                child: avatar == null
                    ? Icon(
                        LucideIcons.user,
                        size: 28,
                        color: Colors.white.withValues(alpha: 0.35),
                      )
                    : null,
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      screen.connectedName!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _title(18).copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: scheme.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Text(
                          l10n.spotifyConnectConnected,
                          style: AppFonts.settingsStyle(
                            color: scheme.primary,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
          child: Text(l10n.spotifyConnectConnectedDesc, style: _muted(14)),
        ),
        if (screen.onDisconnect != null) ...[
          const SizedBox(height: 22),
          SettingsGroupCard(
            children: [
              ListTile(
                key: const Key('spotify_disconnect_button'),
                leading: const Icon(
                  LucideIcons.unplug,
                  color: Colors.redAccent,
                ),
                title: Text(
                  l10n.spotifyConnectDisconnect,
                  style: AppFonts.settingsStyle(
                    color: Colors.redAccent,
                    fontSize: 16,
                  ),
                ),
                onTap: () {
                  AppHaptics.light();
                  screen.onDisconnect!();
                },
              ),
            ],
          ),
        ],
      ],
    );
  }
}
