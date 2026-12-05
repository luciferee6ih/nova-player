import 'package:nova_player/core/motion/nova_motion.dart';
import 'package:nova_player/core/theme/nova_ink.dart';
import 'package:nova_player/core/motion/nova_scroll_physics.dart';
import 'package:flutter/material.dart';
import 'package:nova_player/core/utils/ui_utils.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:nova_player/core/theme/app_fonts.dart';
import 'package:nova_player/features/settings/domain/app_defaults.dart';
import 'package:nova_player/core/theme/theme_provider.dart';
import 'package:nova_player/core/utils/ui_scale_steps.dart';
import 'package:nova_player/core/utils/artwork_colors.dart' show boostChroma;
import 'package:nova_player/features/playback/presentation/widgets/lyrics/advanced_lyric_line/advanced_lyric_line.dart'
    show activeLyricsColor, AdvancedLyricLine, inactiveLyricsOpacity;
import 'package:nova_player/features/playback/presentation/widgets/lyrics/lyrics_scale.dart';
import 'package:nova_player/features/settings/presentation/providers/settings_notifier.dart';
import 'package:nova_player/l10n/app_localizations.dart';
import '../../settings_widgets.dart';
import '../../settings_dialogs.dart';
import '../../settings_previews.dart';
import '../../avatar_picker_sheet.dart';
import '../../artwork_visualizer_sheet.dart';
import '../../progress_bar_style_sheet.dart';
import '../../quality_badge_sheet.dart';
import 'package:nova_player/features/settings/domain/artwork_visualizer_style.dart';
import 'package:nova_player/core/services/haptics/app_haptics.dart';
import 'package:nova_player/ui/android/player/expanded/player_style_picker.dart';
import 'package:nova_player/features/settings/data/nova_feature_settings.dart';
import 'package:nova_player/core/glass/glass_quality.dart';
import 'package:nova_player/core/services/app_icon_service.dart';
import 'package:nova_player/core/theme/nova_colors.dart';
import 'package:nova_player/ui/navigation/nav_appearance_provider.dart';
import '../../nav_customizer_sheet.dart';
export 'darkness_sliders.dart';
export 'package:nova_player/features/playback/presentation/widgets/lyrics/advanced_lyric_line/advanced_lyric_line.dart'
    show activeLyricsIsWhite, AdvancedLyricLine, inactiveLyricsOpacity;
part 'appearance_tiles.dart';
part 'lyrics_appearance_tiles.dart';
part 'player_appearance_tiles.dart';
part 'font_tiles.dart';
part 'feature_tiles.dart';

TextStyle _tileTitleStyle() =>
    AppFonts.settingsStyle(color: NovaInk.fg, fontWeight: FontWeight.w500);

TextStyle _tileSubtitleStyle() =>
    AppFonts.settingsStyle(color: NovaInk.fg54, fontSize: 12);
