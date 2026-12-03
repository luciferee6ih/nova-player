import 'package:nova_player/core/motion/nova_motion.dart';
import 'package:nova_player/core/perf/live_blur.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'floating_glass_navbar.dart';
import 'liquid_tab_bar.dart';
import 'pill_navbar.dart';
import 'client_navbar.dart';
import 'package:nova_player/features/client/config/client_gate.dart';
import 'package:nova_player/ui/android/shell/music_bar/docked_mini_player.dart';
import 'package:nova_player/core/glass/glass_tokens.dart';
import 'package:nova_player/features/client/providers/client_nav_provider.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';
import 'package:nova_player/features/client/presentation/client_home_tab.dart';
import 'package:nova_player/core/utils/motion.dart';
import 'package:nova_player/ui/welcome/setup_exit_transition.dart';

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:nova_player/features/library/presentation/providers/library/library_notifier.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/core/providers/navigation_provider.dart';
import 'package:nova_player/core/utils/responsive.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/features/settings/presentation/screens/settings_view/settings_view.dart';
import 'package:nova_player/features/settings/presentation/screens/account_view.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import 'package:nova_player/ui/android/shell/music_bar/premium_music_bar.dart';
import 'package:nova_player/ui/android/shell/music_bar/fluid_player_motion.dart';
import 'package:nova_player/ui/welcome/welcome_screen.dart';
import 'package:nova_player/ui/widgets/collection_detail/collection_detail_view.dart';
import 'package:nova_player/features/playlists/presentation/screens/playlist_view.dart';
import 'package:nova_player/ui/android/tabs/library/categories/library_categories_views.dart';

import '../tabs/home/android_home_tab.dart';
import 'package:nova_player/features/settings/domain/home_order.dart'
    show homeReorderCancel;
import '../tabs/search/android_search_tab.dart';
import '../tabs/library/android_library_tab.dart';
import '../tabs/songs/android_songs_tab.dart';

import 'package:nova_player/features/playback/presentation/providers/playback/playback_notifier.dart';
import 'package:nova_player/core/providers/player_expand_provider.dart';
import 'package:nova_player/core/services/storage/storage_access.dart';

import 'premium_navbar.dart';
import '../widgets/premium_section.dart';

import 'package:nova_player/features/library/presentation/screens/smart_views.dart';
import 'package:nova_player/features/library/presentation/screens/queue_view.dart';
import 'package:nova_player/features/analyze/presentation/screens/nova_analyze_view.dart';
import 'package:nova_player/ui/widgets/player/player_gradient/animated_player_gradient.dart';

import 'blurred_background_art.dart';

import 'package:nova_player/core/utils/l10n.dart';
import 'package:nova_player/core/services/support_prompt.dart';
import 'package:nova_player/core/utils/app_links.dart';
import 'package:url_launcher/url_launcher.dart';

export 'blurred_background_art.dart';

part 'android_main_screen.g.dart';
part 'nav_depth_observer.dart';

@Riverpod(keepAlive: true)
GlobalKey<NavigatorState> androidNavigatorKey(Ref ref) =>
    GlobalKey<NavigatorState>();

/// The bottom-nav "root" tab (Home/Songs/Library/Client) currently active, derived
/// by walking back through navigation history when a pushed sub-view (a
/// collection, settings, search, ...) is on top. Used via `.select()` so
/// screens only rebuild when this actually changes value, not on every
/// NavigationState field (isPlayerExpanded, collectionSongs, ...).
NavItem _rootNavItem(NavigationState nav) {
  final active = nav.activeItem;
  if (_isRootTab(active)) return active;
  for (final histState in nav.history.reversed) {
    final histActive = histState.activeItem;
    if (_isRootTab(histActive)) return histActive;
  }
  return NavItem.home;
}

bool _isRootTab(NavItem item) =>
    item == NavItem.home ||
    item == NavItem.songs ||
    item == NavItem.library ||
    item == NavItem.client;

/// Position of a root tab in the tab stack (fixed; the bars may order their
/// tabs differently, see [NavAppearance.offlineTabOrder]).
int _navItemTabIndex(NavItem item) => switch (item) {
  NavItem.songs => 1,
  NavItem.library => 2,
  NavItem.client => 3,
  _ => 0,
};

class AndroidMainScreen extends ConsumerStatefulWidget {
  const AndroidMainScreen({super.key});

  @override
  ConsumerState<AndroidMainScreen> createState() => _AndroidMainScreenState();
}

class _AndroidMainScreenState extends ConsumerState<AndroidMainScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  // Set while setup shows, so home opens with the reveal right after it.
  bool _cameFromWelcome = false;
  DateTime? _lastBackPressTime;
  bool _permissionsGranted = true;

  bool _navAtRoot = true;

  /// Whether the Liquid Glass tab bar is shrunk (the page scrolled down).
  final ValueNotifier<bool> _tabBarCollapsed = ValueNotifier(false);

  /// Scroll travel in the current direction since it last changed.
  double _scrollRun = 0;

  /// Folds the tab bar while a page scrolls down and opens it on the way up
  /// or near the top (iOS 26). Direction with hysteresis (1.1.1): it takes
  /// a run of 28 px down to fold and 36 px up to open, so a jittery finger
  /// or a fling's last pixels never flip it back and forth. The fold itself
  /// is one timed animation (see [_dock]), not tied to the pixels. Vertical
  /// lists only; never rebuilds the shell.
  bool _onPageScroll(ScrollNotification n) {
    if (n.metrics.axis != Axis.vertical || n.depth > 1) return false;
    if (n is ScrollUpdateNotification) {
      final double delta = n.scrollDelta ?? 0;
      final double pixels = n.metrics.pixels;
      if (pixels <= n.metrics.minScrollExtent + 24) {
        _scrollRun = 0;
        _tabBarCollapsed.value = false;
        return false;
      }
      if (delta == 0) return false;
      if ((delta > 0) != (_scrollRun > 0)) _scrollRun = 0;
      _scrollRun += delta;
      if (_scrollRun > 28 && pixels > 80) {
        _tabBarCollapsed.value = true;
      } else if (_scrollRun < -36) {
        _tabBarCollapsed.value = false;
      }
    }
    return false;
  }

  late final _NavDepthObserver _navDepthObserver;

  /// 1.5: how far the mini player is docked into the collapsed tab bar
  /// (0 = above the bar, 1 = the bar's middle piece). Mirrors the bar's own
  /// collapse (same notifier, duration and curves).
  late final AnimationController _dock = AnimationController(
    vsync: this,
    duration: NovaMotion.barFold,
  );

  void _mirrorDock() {
    ref.read(playerMiniDockProvider).value = _dock.value;
  }

  void _onCollapsedForDock() {
    final bool c = _tabBarCollapsed.value;
    if (!mounted) return;
    if (MediaQuery.disableAnimationsOf(context)) {
      _dock.value = c ? 1 : 0;
    } else {
      // One controller for the bar's fold and the mini player docking into
      // it; the same no-overshoot curve both ways (the bouncy one pushed
      // the bar past full size on the way back).
      _dock.animateTo(
        c ? 1 : 0,
        duration: NovaMotion.scaled(NovaMotion.barFold),
        curve: NovaMotion.fold,
      );
    }
  }

  void _setNavAtRoot(bool atRoot) {
    // A pushed page has no tab bar: the mini player goes back on its own.
    if (!atRoot) _tabBarCollapsed.value = false;
    if (_navAtRoot == atRoot) return;
    setState(() => _navAtRoot = atRoot);
  }

  final List<Widget> _tabs = [
    const AndroidHomeTab(),
    const AndroidSongsTab(),
    const AndroidLibraryTab(),
    // Not mounted while the Client is gated off (it would start loading).
    kClientEnabled ? const ClientHomeTab() : const SizedBox.shrink(),
  ];

  // The three root tabs stay mounted permanently (see _buildTabStack) so
  // switching tabs no longer tears down and recreates their state - it used
  // to, via a PageTransitionSwitcher keyed by tab index, which meant e.g.
  // AndroidSongsTab was destroyed and rebuilt from scratch (new
  // ScrollController, fresh initState-triggered library rescan, brand new
  // ListView) on every single Home<->Songs switch. That rebuild landing
  // right as the user's first scroll gesture arrived was what caused the
  // stutter. _tabFadeController drives a manual crossfade reproducing
  // Material's "fade through" timing/curves (see _tabFadeOutOpacity /
  // _tabFadeInOpacity / _tabScaleIn below - lifted straight from the
  // `animations` package's FadeThroughTransition) so the transition looks
  // and feels the same as the old PageTransitionSwitcher did, without the
  // underlying destroy/rebuild.
  late final AnimationController _tabFadeController;
  int _currentTabIndex = 0;
  int? _previousTabIndex;

  // Outgoing tab: fades 1->0 over the first 30% of the transition with an
  // ease-in curve, then stays hidden.
  static final CurveTween _tabFadeOutCurve = CurveTween(
    curve: const Cubic(0.4, 0.0, 1.0, 1.0),
  );
  static final TweenSequence<double> _tabFadeOutOpacity =
      TweenSequence<double>([
        TweenSequenceItem(
          tween: Tween(begin: 1.0, end: 0.0).chain(_tabFadeOutCurve),
          weight: 6 / 20,
        ),
        TweenSequenceItem(tween: ConstantTween(0.0), weight: 14 / 20),
      ]);

  // Incoming tab: stays hidden/scaled-down for the first 30%, then fades
  // 0->1 and scales 0.92->1.0 over the remaining 70% with a decelerate
  // curve. Scale only applies to the incoming tab, per the Material spec.
  static final CurveTween _tabFadeInCurve = CurveTween(
    curve: const Cubic(0.0, 0.0, 0.2, 1.0),
  );
  static final TweenSequence<double> _tabFadeInOpacity = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 6 / 20),
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: 1.0).chain(_tabFadeInCurve),
      weight: 14 / 20,
    ),
  ]);
  static final TweenSequence<double> _tabScaleIn = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(0.92), weight: 6 / 20),
    TweenSequenceItem(
      tween: Tween(begin: 0.92, end: 1.0).chain(_tabFadeInCurve),
      weight: 14 / 20,
    ),
  ]);

  @override
  void initState() {
    super.initState();
    _navDepthObserver = _NavDepthObserver(onAtRootChanged: _setNavAtRoot);
    _tabBarCollapsed.addListener(_onCollapsedForDock);
    _dock.addListener(_mirrorDock);
    WidgetsBinding.instance.addObserver(this);
    _checkAndroidPermissions();
    _tabFadeController =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 500),
          value: 1.0,
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            _previousTabIndex = null;
          }
        });

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await ref.read(settingsProvider.notifier).initialization;
      _maybeShowSupportPrompt();
    });
  }

  bool _supportPromptPending = false;

  /// Counts today as a day of use and, once a month after 10+ days of use
  /// that month, asks for support on Ko-fi in a snackbar above the navbar and
  /// mini player.
  Future<void> _maybeShowSupportPrompt() async {
    if (_supportPromptPending) return;
    _supportPromptPending = true;
    try {
      // No donation link configured (NOVA Player): never prompt.
      if (AppLinks.koFi.isEmpty) return;
      if (!await SupportPrompt.recordUseAndCheck()) return;
      // Let startup (permissions, library refresh) settle first.
      await Future<void>.delayed(const Duration(seconds: 8));
      if (!mounted ||
          !ref.read(welcomeBypassedProvider) ||
          ref.read(playerExpandProgressProvider).value > 0.01 ||
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return; // Try again on the next resume.
      }
      final l10n = AppLocalizations.of(context)!;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            l10n.supportPromptMessage,
            style: AppFonts.jostStyle(color: Colors.white),
          ),
          duration: const Duration(seconds: 10),
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: l10n.supportPromptAction,
            textColor: const Color(0xFFFFDD00),
            onPressed: () => launchUrl(
              Uri.parse(AppLinks.koFi),
              mode: LaunchMode.externalApplication,
            ),
          ),
        ),
      );
      await SupportPrompt.markShown();
    } finally {
      _supportPromptPending = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabFadeController.dispose();
    _tabBarCollapsed.removeListener(_onCollapsedForDock);
    _tabBarCollapsed.dispose();
    _dock.dispose();
    super.dispose();
  }

  Widget _buildTabStack() {
    return AnimatedBuilder(
      animation: _tabFadeController,
      builder: (context, _) {
        final double t = _tabFadeController.value;
        return Stack(
          children: List.generate(_tabs.length, (i) {
            final bool isCurrent = i == _currentTabIndex;
            final bool isPrevious = i == _previousTabIndex;
            final bool participates = isCurrent || isPrevious;
            final double opacity = isCurrent
                ? _tabFadeInOpacity.transform(t)
                : (isPrevious ? _tabFadeOutOpacity.transform(t) : 0.0);
            final double scale = isCurrent && !Motion.reducedOf(context)
                ? _tabScaleIn.transform(t)
                : 1.0;

            // Every tab keeps the exact same wrapper shape across frames
            // (only these bool/double params change) so Flutter updates
            // each Element in place instead of tearing the subtree (and its
            // state) down when a tab moves in or out of the fade.
            return Offstage(
              key: ValueKey('root_tab_$i'),
              offstage: !participates,
              child: TickerMode(
                enabled: isCurrent,
                child: Opacity(
                  opacity: opacity,
                  child: Transform.scale(
                    scale: scale,
                    child: IgnorePointer(
                      ignoring: !isCurrent,
                      child: TransitionStatusProvider(
                        isTransitioning:
                            _tabFadeController.isAnimating && participates,
                        child: _tabs[i],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAndroidPermissions();
      ref.read(libraryProvider.notifier).refreshIfStale();
      _maybeShowSupportPrompt();
    }
  }

  Future<void> _checkAndroidPermissions() async {
    if (Platform.isAndroid) {
      int sdkInt = 0;
      try {
        final sdkMatch = RegExp(
          r'API\s+(\d+)',
        ).firstMatch(Platform.operatingSystemVersion);
        if (sdkMatch != null) {
          sdkInt = int.parse(sdkMatch.group(1)!);
        }
      } catch (_) {}

      final hasAudio = await Permission.audio.isGranted;
      final hasStorage = sdkInt < 33 && await Permission.storage.isGranted;
      // hasAllFilesAccess() is always false on the Play build.
      final isGranted =
          hasAudio || hasStorage || await StorageAccess.hasAllFilesAccess();
      if (mounted && _permissionsGranted != isGranted) {
        setState(() {
          _permissionsGranted = isGranted;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = ref.watch(playbackProvider.select((s) => s.currentSong));
    final navigatorKey = ref.read(androidNavigatorKeyProvider);
    final rootItem = ref.watch(appNavigationProvider.select(_rootNavItem));

    // Drives the tab crossfade (see _buildTabStack) whenever the active root
    // tab actually changes - kept separate from the sub-view Navigator
    // listener below since this is only about Home/Songs/Library, not the
    // full navigation stack.
    ref.listen(appNavigationProvider.select(_rootNavItem), (previous, next) {
      final int newIndex = _navItemTabIndex(next);
      if (newIndex == _currentTabIndex) return;
      _tabBarCollapsed.value = false;
      _previousTabIndex = _currentTabIndex;
      _currentTabIndex = newIndex;
      _tabFadeController.forward(from: 0);
    });

    // Handle Sub-view Navigation via Navigator (to enable Hero)
    ref.listen(appNavigationProvider, (previous, next) {
      final isForward = next.history.length >= (previous?.history.length ?? 0);

      if (next.activeItem == NavItem.home) {
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
      } else if (next.activeItem == NavItem.songs) {
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
      } else if (next.activeItem == NavItem.library ||
          next.activeItem == NavItem.client) {
        navigatorKey.currentState?.popUntil((route) => route.isFirst);
      } else if (isForward && next.activeItem == NavItem.playlists) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            CategoryDetailWrapper(title: 'Playlists', child: PlaylistView()),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.collectionDetail) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            CollectionDetailView(
              title: next.collectionTitle ?? context.l10n.unknown,
              subtitle: next.collectionSubtitle,
              artPath: next.collectionArt,
              imageUrl: next.collectionImageUrl,
              songs: next.collectionSongs,
              playlist: next.activePlaylist,
              album: next.activeAlbum,
              artist: next.activeArtist,
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.search) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(const AndroidSearchTab()),
        );
      } else if (isForward && next.activeItem == NavItem.account) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(const AccountView()),
        );
      } else if (isForward && next.activeItem == NavItem.settings) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(const SettingsView()),
        );
      } else if (isForward && next.activeItem == NavItem.settingsCategory) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            SettingsCategoryScreen(
              categoryId: next.settingsCategoryId ?? '',
              title: next.settingsCategoryTitle ?? '',
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.favorites) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Favorites',
              child: FavoritesView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.albums) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Albums',
              child: AlbumsGridView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.artists) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Artists',
              child: ArtistsGridView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.genres) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Genres',
              child: GenresGridView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.folders) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Folders',
              child: FoldersListView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.queue) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(title: 'Queue', child: QueueView()),
          ),
        );
      } else if (isForward &&
          (next.activeItem == NavItem.history ||
              next.activeItem == NavItem.recentlyPlayed)) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(
            const CategoryDetailWrapper(
              title: 'Recently Played',
              child: RecentlyPlayedView(),
            ),
          ),
        );
      } else if (isForward && next.activeItem == NavItem.analyze) {
        navigatorKey.currentState?.push(
          _createPremiumRoute(const NovaAnalyzeView()),
        );
      } else if (!isForward) {
        if (navigatorKey.currentState?.canPop() ?? false) {
          navigatorKey.currentState?.pop();
        }
      }
    });

    final settings = ref.watch(settingsProvider);
    final isWelcomeBypassed = ref.watch(welcomeBypassedProvider);
    // Stable ValueNotifier - watching it never rebuilds this screen.
    final expandProgress = ref.watch(playerExpandProgressProvider);
    final sheetDrag = ref.watch(playerSheetDragProvider);
    final showSupportUsSheet = ref.watch(supportUsSheetVisibleProvider);
    // Mirrors PremiumNavbar's own compact sizing on a short (landscape
    // phone) window, so the mini player's resting offset and the navbar's
    // off-screen slide distance both still match its real height exactly.
    final bool isShortWindow = Responsive.isShort(MediaQuery.sizeOf(context));
    // Glass is replaced by the pill while effects are reduced.
    final NavbarStyle navbarStyle = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.effectiveNavbarStyle),
    );
    final bool reduceEffects = ref.watch(
      novaFeatureSettingsProvider.select((s) => s.reduceEffectsActive),
    );
    final bool glassNavbar = navbarStyle == NavbarStyle.floatingGlass;
    final bool pillNavbar = navbarStyle == NavbarStyle.pill;
    final bool liquidNavbar = navbarStyle == NavbarStyle.liquid;
    // In the Client section the second (Client) bar replaces the offline
    // bar, whatever the offline bar's style; it has the pill's sizes.
    final bool clientMode = rootItem == NavItem.client;
    final NavAppearance appearance = ref.watch(navAppearanceProvider);
    final List<OfflineTab> tabOrder = visibleOfflineTabs(
      appearance.offlineTabOrder,
    );
    // The pill bars' glass is live blur too: never on slower phones.
    final PillBarLook barLook = PillBarLook.resolve(
      appearance,
      reduceEffects: reduceEffects || !liveBlurAllowed(context, ref),
    );
    // The floating bars leave the page visible around them.
    final bool floatingNavbar =
        glassNavbar || pillNavbar || liquidNavbar || clientMode;
    final double navbarHeight = (clientMode || liquidNavbar)
        ? PillNavbarMetrics.totalHeight(
            compact: isShortWindow,
            systemBottom: MediaQuery.of(context).padding.bottom,
          )
        : glassNavbar
        ? FloatingGlassNavbarMetrics.totalHeight(
            compact: isShortWindow,
            systemBottom: MediaQuery.of(context).padding.bottom,
          )
        : pillNavbar
        ? PillNavbarMetrics.totalHeight(
            compact: isShortWindow,
            systemBottom: MediaQuery.of(context).padding.bottom,
          )
        : (isShortWindow ? 56.0 + 10.0 : 72.0 + 18.0) +
              MediaQuery.of(context).padding.bottom;
    // Slot of the active root tab in the user's tab order.
    final int navIndex = math.max(
      0,
      tabOrder.indexWhere((t) => navItemForOfflineTab(t) == rootItem),
    );
    void onNavTap(int index) {
      ref
          .read(appNavigationProvider.notifier)
          .setItem(navItemForOfflineTab(tabOrder[index]));
    }

    void onSearch() =>
        ref.read(appNavigationProvider.notifier).setItem(NavItem.search);

    // Built once per real change; the slots below only move/fade it. Every
    // style has the Client tab, so Client is always reachable.
    final Widget offlineNavbar = liquidNavbar
        ? LiquidTabBar.offline(
            key: const ValueKey('liquid_navbar'),
            l10n: l10n,
            order: tabOrder,
            currentIndex: navIndex,
            onTap: onNavTap,
            onSearch: onSearch,
            collapsed: _tabBarCollapsed,
            collapseAnimation: _dock,
            // With a song, scrolling folds the bar into three pieces with
            // the mini player in the middle.
            dockedCenter: song != null && !showSupportUsSheet
                ? DockedMiniPlayer(onOpen: () => _tabBarCollapsed.value = false)
                : null,
          )
        : pillNavbar
        ? PillNavbar(
            key: const ValueKey('pill_navbar'),
            currentIndex: navIndex,
            onTap: onNavTap,
            onSearch: onSearch,
            reduceEffects: reduceEffects,
            order: tabOrder,
            look: barLook,
          )
        : glassNavbar
        ? FloatingGlassNavbar(
            key: const ValueKey('glass_navbar'),
            currentIndex: navIndex,
            onTap: onNavTap,
            onSearch: onSearch,
            order: tabOrder,
          )
        : PremiumNavbar(
            key: const ValueKey('classic_navbar'),
            currentIndex: navIndex,
            onTap: onNavTap,
            order: tabOrder,
          );
    final Widget navbar = BottomBarSwitcher(
      key: const ValueKey('bottom_bar_switcher'),
      clientMode: clientMode,
      instant: reduceEffects,
      offlineBar: offlineNavbar,
      // Only this Consumer rebuilds when the Client page changes.
      clientBar: Consumer(
        builder: (context, ref, _) => liquidNavbar
            ? LiquidTabBar.client(
                key: const ValueKey('client_navbar'),
                l10n: l10n,
                current: ref.watch(clientTabProvider),
                onTap: (tab) => ref.read(clientTabProvider.notifier).set(tab),
                onBack: () =>
                    ref.read(appNavigationProvider.notifier).leaveClient(),
                collapsed: _tabBarCollapsed,
              )
            : ClientNavbar(
                key: const ValueKey('client_navbar'),
                current: ref.watch(clientTabProvider),
                onTap: (tab) => ref.read(clientTabProvider.notifier).set(tab),
                onBack: () =>
                    ref.read(appNavigationProvider.notifier).leaveClient(),
                reduceEffects: reduceEffects,
                look: barLook,
              ),
      ),
    );

    final baseTheme = Theme.of(context);
    final double systemBottom = MediaQuery.of(context).padding.bottom;
    // Mirrors the music bar slots below (resting bottom + its height).
    final double musicBarHeight = settings.enableSlideGesture
        ? FluidPlayerGeometry.miniHeight
        : (isShortWindow ? 56.0 : 72.0);
    final double barsTop = song != null
        ? (_navAtRoot ? navbarHeight + 4.0 : 16.0 + systemBottom) +
              musicBarHeight
        : (_navAtRoot ? navbarHeight : systemBottom);
    // Scaffold adds the system inset itself.
    final double snackBarInset = barsTop - systemBottom + 10.0;

    final activeDarkness = () {
      final val = rootItem == NavItem.home
          ? settings.homeDarkness
          : rootItem == NavItem.songs
          ? settings.songsDarkness
          : rootItem == NavItem.library
          ? settings.libraryDarkness
          : 0.72;
      return val.isNaN ? 0.72 : val;
    }();

    final isSetupComplete = isWelcomeBypassed;

    if (!isSetupComplete) {
      _cameFromWelcome = true;
      return const WelcomeScreen();
    }

    return HomeReveal(
      play: _cameFromWelcome,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;

          // 1. If sliding player is open/expanded (vertical motion), collapse it
          final double slideProgress = ref
              .read(playerExpandProgressProvider)
              .value;
          if (settings.enableSlideGesture && slideProgress > 0.01) {
            _lastBackPressTime = null;
            ref.read(playerCollapseTriggerProvider.notifier).bump();
            return;
          }

          // 2. If non-sliding player is expanded, collapse it
          if (!settings.enableSlideGesture &&
              ref.read(appNavigationProvider).isPlayerExpanded) {
            _lastBackPressTime = null;
            ref.read(appNavigationProvider.notifier).setPlayerExpansion(false);
            return;
          }
          // Home reorder mode: back cancels it.
          if (homeReorderCancel != null) {
            homeReorderCancel!();
            return;
          }
          final bool canPopNavigator =
              navigatorKey.currentState?.canPop() ?? false;
          if (canPopNavigator) {
            ref.read(appNavigationProvider.notifier).goBack();
            return;
          }

          // 3. Client section: a Client page goes back to Client Home, and
          // Client Home goes back to the offline bar.
          switch (clientBackStep(
            inClient:
                ref.read(appNavigationProvider).activeItem == NavItem.client,
            tab: ref.read(clientTabProvider),
          )) {
            case ClientBackStep.toClientHome:
              _lastBackPressTime = null;
              ref.read(clientTabProvider.notifier).set(ClientTab.home);
              return;
            case ClientBackStep.leaveClient:
              _lastBackPressTime = null;
              ref.read(appNavigationProvider.notifier).leaveClient();
              return;
            case ClientBackStep.notInClient:
              break;
          }

          // 4. If we have tab history, navigate back through the tabs
          if (ref.read(appNavigationProvider).history.isNotEmpty) {
            ref.read(appNavigationProvider.notifier).goBack();
            return;
          }

          // 5. Double press to exit
          final now = DateTime.now();
          if (_lastBackPressTime == null ||
              now.difference(_lastBackPressTime!) >
                  const Duration(seconds: 2)) {
            _lastBackPressTime = now;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  l10n.pressBackExit,
                  style: AppFonts.jostStyle(color: Colors.white),
                ),
                duration: const Duration(seconds: 2),
                behavior: SnackBarBehavior.floating,
              ),
            );
          } else {
            SystemNavigator.pop();
          }
        },
        // Floating snackbars sit above whatever is at the bottom: the navbar
        // (tab roots) and the music bar. Only the snackbar sees this theme;
        // the body gets the original back so nothing else rebuilds.
        child: Theme(
          data: baseTheme.copyWith(
            snackBarTheme: baseTheme.snackBarTheme.copyWith(
              insetPadding: EdgeInsets.fromLTRB(16, 0, 16, snackBarInset),
            ),
          ),
          child: Scaffold(
            resizeToAvoidBottomInset: false,
            backgroundColor: Theme.of(context).colorScheme.surface,
            body: Theme(
              data: baseTheme,
              child: Stack(
                children: [
                  // Dynamic Background / Gradient Layer
                  if (settings.enableDynamicTheming ||
                      settings.keepBackgroundGradient) ...[
                    // One switcher for art and gradient, so going between a
                    // song with a cover and one without fades instead of cutting.
                    Positioned.fill(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 800),
                        transitionBuilder: (child, animation) {
                          return FadeTransition(
                            opacity: animation,
                            child: child,
                          );
                        },
                        child:
                            song?.artPath != null &&
                                settings.enableDynamicTheming
                            ? SizedBox.expand(
                                key: ValueKey(('art', song!.artPath)),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    BlurredBackgroundArt(song: song),
                                    // Dark overlay
                                    ColoredBox(
                                      color: Colors.black.withValues(
                                        alpha: activeDarkness,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : settings.animateBackgroundGradient
                            // Animated Background: the player's flowing
                            // gradient, with the same per-screen darkness
                            // sliders as its darkness layer.
                            ? SizedBox.expand(
                                key: const ValueKey('animatedGradient'),
                                child: AnimatedPlayerGradient(
                                  darkness: activeDarkness,
                                  pauseUnderPlayer: true,
                                ),
                              )
                            : SizedBox.expand(
                                key: const ValueKey('gradient'),
                                child: Stack(
                                  fit: StackFit.expand,
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 600,
                                      ),
                                      curve: Curves.easeInOut,
                                      decoration: BoxDecoration(
                                        gradient: RadialGradient(
                                          center: Alignment.topRight,
                                          radius: 1.5,
                                          colors: [
                                            Theme.of(context)
                                                .colorScheme
                                                .primary
                                                .withValues(alpha: 0.18),
                                            Theme.of(
                                              context,
                                            ).colorScheme.surface,
                                          ],
                                          stops: const [0.0, 1.0],
                                        ),
                                      ),
                                    ),
                                    // Dark overlay - same per-screen darkness
                                    // sliders as the dynamic-art background, so
                                    // they aren't dead controls in gradient mode.
                                    ColoredBox(
                                      color: Colors.black.withValues(
                                        alpha: activeDarkness,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ],

                  Positioned.fill(
                    // Not painted (and its tickers paused) while the Fluid
                    // Player covers the whole screen: Home's list, images and
                    // GIFs were still drawn under the opaque player every
                    // frame.
                    child: _HiddenUnderFluidPlayer(
                      progress: expandProgress,
                      sheetDrag: sheetDrag,
                      enabled: settings.enableSlideGesture,
                      child: NotificationListener<ScrollNotification>(
                        onNotification: _onPageScroll,
                        child: Navigator(
                          key: navigatorKey,
                          observers: [_navDepthObserver],
                          onGenerateRoute: (settings) {
                            return PageRouteBuilder(
                              pageBuilder:
                                  (context, animation, secondaryAnimation) =>
                                      _buildTabStack(),
                              // The tab stack gets the same covered/uncovered parallax
                              // as pushed pages, so popping back to it eases it in
                              // instead of snapping it on in the last frame.
                              transitionsBuilder:
                                  (
                                    context,
                                    animation,
                                    secondaryAnimation,
                                    child,
                                  ) => _coveredTransition(
                                    secondaryAnimation,
                                    child,
                                  ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                  // Backdrop behind the navbar - always present and faded with it
                  // (same duration) rather than popping in/out out of sync with it.
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: IgnorePointer(
                      child: AnimatedOpacity(
                        opacity: _navAtRoot ? 1.0 : 0.0,
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeInOut,
                        // The glass bar shows the content through itself,
                        // so its scrim is lighter and shorter.
                        child: Container(
                          height: floatingNavbar ? 120 : 180,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: floatingNavbar
                                  ? [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.18),
                                      Colors.black.withValues(alpha: 0.45),
                                    ]
                                  : [
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.45),
                                      Colors.black.withValues(alpha: 0.8),
                                      Colors.black,
                                    ],
                              stops: floatingNavbar
                                  ? const [0.0, 0.5, 1.0]
                                  : const [0.0, 0.35, 0.7, 1.0],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  if (settings.enableSlideGesture)
                    Positioned.fill(
                      // Not a Consumer watching the expand progress anymore: that
                      // rebuilt this whole stack, navbar included, on every frame
                      // of a Fluid Player drag. The ValueListenableBuilders inside
                      // only rerun the Positioned/Opacity wrappers that move.
                      child: Stack(
                        children: [
                          Positioned(
                            key: const ValueKey('navbar_slot'),
                            left: 0,
                            right: 0,
                            bottom: MediaQuery.of(context).viewInsets.bottom > 0
                                ? -150
                                : 0,
                            child: IgnorePointer(
                              ignoring: !_navAtRoot,
                              // Discrete show/hide only (tab root, keyboard). The
                              // Fluid Player's expand fade is applied directly
                              // below - feeding a per-frame value into this
                              // AnimatedOpacity restarted its 300ms tween every
                              // frame, so the navbar trailed the finger.
                              child: AnimatedOpacity(
                                opacity: !_navAtRoot
                                    ? 0.0
                                    : (MediaQuery.of(
                                                context,
                                              ).viewInsets.bottom >
                                              0
                                          ? 0.0
                                          : 1.0),
                                duration: const Duration(milliseconds: 300),
                                curve: Curves.easeInOut,
                                child: AnimatedSlide(
                                  // Offset is a fraction of the navbar's own
                                  // size - 1.2 clears it fully off-screen
                                  // (previously 0.4, only 40% of its own
                                  // height, which just moved it partway while
                                  // fading, on a different clock than the
                                  // mini player's reposition below).
                                  offset: _navAtRoot
                                      ? Offset.zero
                                      : const Offset(0, 1.2),
                                  duration: const Duration(milliseconds: 300),
                                  curve: Curves.easeInOut,
                                  // Only this thin wrapper reruns per expand
                                  // frame; the navbar itself is built once.
                                  child: AnimatedBuilder(
                                    animation: Listenable.merge([
                                      expandProgress,
                                      sheetDrag,
                                    ]),
                                    builder: (context, child) {
                                      // The open sheet pulled down reads as
                                      // the player closing.
                                      // (1.1.1: back in by half the pull, so
                                      // a docked pill is ready under the
                                      // sheet when it leaves.)
                                      final double progress =
                                          expandProgress.value *
                                          (1 -
                                              (sheetDrag.value * 2.0).clamp(
                                                0.0,
                                                1.0,
                                              ));
                                      return Opacity(
                                        opacity: (1.0 - progress * 3.0).clamp(
                                          0.0,
                                          1.0,
                                        ),
                                        child: Transform.translate(
                                          offset: Offset(0.0, progress * 110.0),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: navbar,
                                  ),
                                ),
                              ),
                            ),
                          ),

                          if (song != null && !showSupportUsSheet)
                            // A fixed full-screen slot: the Fluid Player lays its panel out
                            // itself (fluid_player_motion.dart), so nothing here changes per
                            // frame. Only the resting gap's *target* is passed down; the bar
                            // animates it (same 300ms easeInOut as the navbar) without this
                            // host rebuilding it every frame.
                            Positioned.fill(
                              key: const ValueKey('music_bar_slot'),
                              child: Offstage(
                                // Hidden, not unmounted, while the keyboard is up, so the
                                // expanded player it keeps warm survives a search.
                                offstage:
                                    MediaQuery.of(context).viewInsets.bottom >
                                    0,
                                child: _DockedAway(
                                  dock: liquidNavbar && !clientMode
                                      ? _dock
                                      : null,
                                  progress: expandProgress,
                                  child: PremiumMusicBar(
                                    key: const ValueKey('music_bar'),
                                    restingBottom: _navAtRoot
                                        ? (navbarHeight + 4.0)
                                        : (16.0 +
                                              MediaQuery.of(
                                                context,
                                              ).padding.bottom),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    )
                  else ...[
                    // Mini player and navbar each get their own AnimatedPositioned,
                    // on the same duration/curve, instead of both being stacked in
                    // one Column that an AnimatedSwitcher resized abruptly. That
                    // old version only animated *opacity* (AnimatedSwitcher doesn't
                    // animate its own layout box's size) while the Column's actual
                    // height snapped to the new value the instant the switch
                    // resolved - since the whole block was pinned by `bottom: 0`,
                    // that snap yanked the mini player to its new position in one
                    // frame. Now the navbar genuinely slides fully off-screen and
                    // the mini player genuinely slides down into the spot it
                    // vacates, in lockstep.
                    if (song != null && !showSupportUsSheet)
                      AnimatedPositioned(
                        // Keyed so the conditional `if` above never makes this
                        // slot's element get reused-by-index for the always-
                        // present navbar slot below when it disappears (that
                        // index shuffle was corrupting the navbar's own
                        // AnimatedPositioned - it would resume its animation from
                        // this widget's last position instead of its own,
                        // producing a visible pop on dismiss).
                        key: const ValueKey('music_bar_slot'),
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeInOut,
                        left: 0,
                        right: 0,
                        bottom: MediaQuery.of(context).viewInsets.bottom > 0
                            ? -150
                            : (_navAtRoot
                                  ? navbarHeight + 4.0
                                  : 16.0 +
                                        MediaQuery.of(context).padding.bottom),
                        child: AnimatedOpacity(
                          opacity: MediaQuery.of(context).viewInsets.bottom > 0
                              ? 0.0
                              : 1.0,
                          duration: const Duration(milliseconds: 200),
                          child: _DockedAway(
                            dock: liquidNavbar && !clientMode ? _dock : null,
                            progress: expandProgress,
                            child: const PremiumMusicBar(
                              key: ValueKey('music_bar'),
                            ),
                          ),
                        ),
                      ),
                    AnimatedPositioned(
                      key: const ValueKey('navbar_slot'),
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeInOut,
                      left: 0,
                      right: 0,
                      bottom: MediaQuery.of(context).viewInsets.bottom > 0
                          ? -150
                          : (_navAtRoot ? 0 : -navbarHeight),
                      child: IgnorePointer(
                        ignoring: !_navAtRoot,
                        child: AnimatedOpacity(
                          opacity: MediaQuery.of(context).viewInsets.bottom > 0
                              ? 0.0
                              : (_navAtRoot ? 1.0 : 0.0),
                          duration: const Duration(milliseconds: 200),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [const SizedBox(height: 4), navbar],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// How a page moves while another page covers it (push) or uncovers it
  /// (pop). The push keeps its original curve. On pop the page waits out
  /// the first 40% - while the leaving page and its backdrop clear - then
  /// decelerates back into place.
  static Widget _coveredTransition(
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final covered = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeInCubic,
      reverseCurve: const Interval(0.0, 0.6, curve: Curves.easeInCubic),
    );
    return SlideTransition(
      position: Tween<Offset>(
        begin: Offset.zero,
        end: Motion.reduced ? Offset.zero : const Offset(-0.06, 0),
      ).animate(covered),
      child: FadeTransition(
        opacity: Tween<double>(begin: 1, end: 0).animate(covered),
        child: child,
      ),
    );
  }

  Route _createPremiumRoute(Widget page) {
    // System animations off: a short plain crossfade, no slide.
    if (Motion.reduced) {
      return PageRouteBuilder(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 120),
        reverseTransitionDuration: const Duration(milliseconds: 120),
        pageBuilder: (context, animation, secondaryAnimation) => page,
        transitionsBuilder: (context, animation, secondaryAnimation, child) =>
            FadeTransition(opacity: animation, child: child),
      );
    }
    return PageRouteBuilder(
      opaque: true,
      // Shared timing (NovaMotion), shorter on slower phones.
      transitionDuration: NovaMotion.scaled(NovaMotion.page),
      reverseTransitionDuration: NovaMotion.scaled(
        NovaMotion.page + const Duration(milliseconds: 30),
      ),
      pageBuilder: (context, animation, secondaryAnimation) => page,
      transitionsBuilder: (context, animation, secondaryAnimation, child) {
        final enter = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        // Forward curves are unchanged. Reverse used to keep the solid
        // backdrop until the route was removed: the page faded out onto
        // near-black and the screen below snapped in on the last frame (the
        // "black flash"). Now on pop the backdrop clears in the first half,
        // the content fades out a little behind it, and the page below
        // eases in (see _coveredTransition).
        final backdrop = CurvedAnimation(
          parent: animation,
          curve: const Threshold(0.0),
          reverseCurve: const Interval(0.5, 1.0, curve: Curves.easeOut),
        );
        final content = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
          reverseCurve: const Interval(0.4, 1.0, curve: Curves.easeOut),
        );
        return Stack(
          children: [
            Positioned.fill(
              child: FadeTransition(
                opacity: backdrop,
                child: ColoredBox(color: Theme.of(context).colorScheme.surface),
              ),
            ),
            SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.06, 0),
                end: Offset.zero,
              ).animate(enter),
              child: FadeTransition(
                opacity: content,
                child: _coveredTransition(secondaryAnimation, child),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Hides [child] - no paint, tickers paused - while the Fluid Player is
/// fully open over it. Layout and state are kept, so collapsing shows it
/// again on the next frame.
class _HiddenUnderFluidPlayer extends StatelessWidget {
  const _HiddenUnderFluidPlayer({
    required this.progress,
    required this.enabled,
    required this.child,
    this.sheetDrag,
  });

  static final ValueNotifier<double> _zero = ValueNotifier(0.0);

  final ValueNotifier<double> progress;
  final bool enabled;
  final Widget child;

  final ValueListenable<double>? sheetDrag;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    final ValueListenable<double> sheet = sheetDrag ?? _zero;
    return AnimatedBuilder(
      animation: Listenable.merge([progress, sheet]),
      builder: (context, child) {
        // Drawn again as soon as the open sheet is pulled down, so the
        // page shows above it (dimmed) instead of a black band.
        final bool covered =
            progress.value >= kFluidHandoff && sheet.value <= 0.0;
        return Offstage(
          offstage: covered,
          child: TickerMode(enabled: !covered, child: child!),
        );
      },
      child: child,
    );
  }
}

/// The mini player docking into the folded tab bar (1.1.1): with the fold
/// (one controller), the bar at rest above the tab bar moves and shrinks
/// onto the middle piece's place, fading into it, like a shared element;
/// on the way back it grows out of it. Transform and opacity only, and
/// never while the player is open. Only this wrapper reruns per frame.
class _DockedAway extends StatelessWidget {
  const _DockedAway({
    required this.dock,
    required this.progress,
    required this.child,
  });

  final Animation<double>? dock;
  final ValueListenable<double> progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final Animation<double>? d = dock;
    if (d == null) return child;
    final Size screen = MediaQuery.sizeOf(context);
    final double systemBottom = MediaQuery.paddingOf(context).bottom;
    final bool compact = Responsive.isShort(screen);
    final Rect from = dockedMiniFromRect(
      screen: screen,
      systemBottom: systemBottom,
      compact: compact,
    );
    final Rect to = dockedMiniToRect(
      screen: screen,
      systemBottom: systemBottom,
      compact: compact,
      rtl: Directionality.of(context) == TextDirection.rtl,
    );
    return AnimatedBuilder(
      animation: Listenable.merge([d, progress]),
      child: child,
      builder: (context, child) {
        final double p = progress.value;
        final double f = p > 0.001 ? 0.0 : d.value.clamp(0.0, 1.0);
        if (f == 0) return child!;
        final double sx = 1 + (to.width / from.width - 1) * f;
        final double sy = 1 + (to.height / from.height - 1) * f;
        final Offset shift = (to.center - from.center) * f;
        // Gone by the time the piece has taken over (the piece fades in
        // over the second half; see LiquidTabBar).
        final double opacity = (1 - (f - 0.35) / 0.4).clamp(0.0, 1.0);
        return IgnorePointer(
          ignoring: f > 0.5,
          child: Opacity(
            opacity: opacity,
            child: Transform(
              transform: Matrix4.identity()
                ..translateByDouble(
                  shift.dx + from.center.dx,
                  shift.dy + from.center.dy,
                  0,
                  1,
                )
                ..scaleByDouble(sx, sy, 1, 1)
                ..translateByDouble(-from.center.dx, -from.center.dy, 0, 1),
              child: child,
            ),
          ),
        );
      },
    );
  }
}

/// Where the mini player rests above the Liquid Glass tab bar.
Rect dockedMiniFromRect({
  required Size screen,
  required double systemBottom,
  required bool compact,
}) {
  final double navbar = PillNavbarMetrics.totalHeight(
    compact: compact,
    systemBottom: systemBottom,
  );
  final double bottom = screen.height - (navbar + 4.0);
  return Rect.fromLTRB(
    FluidPlayerGeometry.miniMargin,
    bottom - FluidPlayerGeometry.miniHeight,
    screen.width - FluidPlayerGeometry.miniMargin,
    bottom,
  );
}

/// The folded tab bar's middle piece (see LiquidTabBar._docked).
Rect dockedMiniToRect({
  required Size screen,
  required double systemBottom,
  required bool compact,
  required bool rtl,
}) {
  const double m = PillNavbarMetrics.horizontalMargin;
  const double g = PillNavbarMetrics.gap;
  final double h = liquidDockedHeight(compact: compact);
  final double bottom =
      screen.height -
      (PillNavbarMetrics.bottomMargin(compact: compact) + systemBottom);
  final double w = screen.width - 2 * m;
  final double start = h + g;
  final double width = (w - start - (h + g)).clamp(1.0, w);
  final double left = rtl ? m + w - start - width : m + start;
  return Rect.fromLTWH(left, bottom - h, width, h);
}
