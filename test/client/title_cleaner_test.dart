import 'package:nova_player/features/client/data/title_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('cleanTitle', () {
    test(
      'parses Telegram remix track with channel link and x-separated artists',
      () {
        final cleaned = cleanTitle(
          "I'm So Sorry REMIX BY MAHAN ONIX",
          rawArtist: 'BIG SHAGGY x MAHDIYAR • https://t.me/mp3probot',
        );

        expect(cleaned.title, "I'm So Sorry");
        expect(cleaned.artists, equals(['BIG SHAGGY', 'MAHDIYAR']));
        expect(cleaned.featured, isEmpty);
        expect(cleaned.isRemix, isTrue);
        expect(cleaned.isLive, isFalse);
        expect(cleaned.remixBy, 'MAHAN ONIX');
      },
    );

    test('parses parenthesized Remix By with multiple remixers', () {
      final cleaned = cleanTitle(
        'Deltang Cheshat ( Remix By : Mehrab & Elliowt1 )',
      );

      expect(cleaned.title, 'Deltang Cheshat');
      expect(cleaned.isRemix, isTrue);
      expect(cleaned.remixBy, 'Mehrab & Elliowt1');
    });

    test('strips @handles and bullet separators from artist field', () {
      final cleaned = cleanTitle(
        'SHAHR',
        rawArtist: 'Mir Ahmad x videotextmoon • @videotextmoon',
      );

      expect(cleaned.title, 'SHAHR');
      expect(cleaned.artists, equals(['Mir Ahmad', 'videotextmoon']));
      expect(cleaned.featured, isEmpty);
      expect(cleaned.isRemix, isFalse);
    });

    test('parses "Artist - Title" when rawArtist is null or empty', () {
      final fromNull = cleanTitle(
        'Shadmehr Aghili - Taghdir (Official Music Video) | 4K',
      );
      expect(fromNull.title, 'Taghdir');
      expect(fromNull.artists, equals(['Shadmehr Aghili']));
      expect(fromNull.isRemix, isFalse);
      expect(fromNull.isLive, isFalse);

      final fromEmpty = cleanTitle(
        'Reza Bahram - Divaneh [Lyric Video]',
        rawArtist: '   ',
      );
      expect(fromEmpty.title, 'Divaneh');
      expect(fromEmpty.artists, equals(['Reza Bahram']));
    });

    test(
      'removes English and Persian noise keywords in brackets and after delimiters',
      () {
        final enNoise = cleanTitle(
          'Bohemian Rhapsody (Remastered 2011) [Official Video] - HD - Audio',
          rawArtist: 'Queen',
        );
        expect(enNoise.title, 'Bohemian Rhapsody');
        expect(enNoise.artists, equals(['Queen']));

        final faNoise = cleanTitle(
          'محسن چاوشی - رفیق من (موزیک ویدیو) | آهنگ جدید - با متن - کیفیت بالا - اختصاصی',
        );
        expect(faNoise.title, 'رفیق من');
        expect(faNoise.artists, equals(['محسن چاوشی']));
        expect(faNoise.isRemix, isFalse);
        expect(faNoise.isLive, isFalse);
      },
    );

    test(
      'splits primary artists and puts feat/ft/featuring artists in featured',
      () {
        final cleaned = cleanTitle(
          'Starboy (feat. Daft Punk)',
          rawArtist:
              'The Weeknd & Kendrick Lamar ft. Future, SZA and Drake و Yas × Hichkas',
        );

        expect(cleaned.title, 'Starboy');
        expect(cleaned.artists, equals(['The Weeknd', 'Kendrick Lamar']));
        expect(
          cleaned.featured,
          equals(['Future', 'SZA', 'Drake', 'Yas', 'Hichkas', 'Daft Punk']),
        );
      },
    );

    test('detects remix and live flags in both English and Persian', () {
      final xRemix = cleanTitle('Gole Sangam (DJ Aligator Remix)');
      expect(xRemix.title, 'Gole Sangam');
      expect(xRemix.isRemix, isTrue);
      expect(xRemix.remixBy, 'DJ Aligator');

      final faRemix = cleanTitle('عاشقانه (ریمیکس)');
      expect(faRemix.title, 'عاشقانه');
      expect(faRemix.isRemix, isTrue);

      final liveEn = cleanTitle('Hotel California (Live Performance)');
      expect(liveEn.title, 'Hotel California');
      expect(liveEn.isLive, isTrue);

      final liveFa = cleanTitle('همایون شجریان - هوای گریه (اجرای زنده)');
      expect(liveFa.title, 'همایون شجریان - هوای گریه'.split(' - ').last);
      expect(liveFa.artists, equals(['همایون شجریان']));
      expect(liveFa.isLive, isTrue);
    });

    test(
      'trims spaces, collapses double spaces, drops trailing dots, and strips emojis',
      () {
        final cleaned = cleanTitle(
          '  Hello   World... 🔥🎵  ',
          rawArtist: '  Artist   One..  ',
        );

        expect(cleaned.title, 'Hello World');
        expect(cleaned.artists, equals(['Artist One']));
      },
    );
  });

  group('normalizeKey', () {
    test(
      'lowercases, strips Latin diacritics and Arabic harakat, maps Arabic letters, removes ZWNJ and punctuation',
      () {
        expect(normalizeKey('Beyoncé — Déjà Vu!'), 'beyonce deja vu');
        expect(normalizeKey('مُحَمَّد كَريمي يار'), 'محمد کریمی یار');
        expect(normalizeKey('می‌روم به خانه'), 'می روم به خانه');
      },
    );
  });

  group('matchScore', () {
    test(
      'scores identical tracks across Spotify and noisy YouTube titles near 1.0',
      () {
        final spotify = cleanTitle(
          'Deltang Cheshat (Remix)',
          rawArtist: 'Mehrab, Elliowt1',
        );
        final youtube = cleanTitle(
          'Deltang Cheshat ( Remix By : Mehrab & Elliowt1 ) [Official Audio] | 4K',
          rawArtist: 'Mehrab & Elliowt1',
        );

        final score = matchScore(spotify, youtube);
        expect(score, greaterThan(0.85));
      },
    );

    test('lowers score significantly on remix vs non-remix mismatch', () {
      final original = cleanTitle(
        "I'm So Sorry",
        rawArtist: 'BIG SHAGGY x MAHDIYAR',
      );
      final remix = cleanTitle(
        "I'm So Sorry REMIX BY MAHAN ONIX",
        rawArtist: 'BIG SHAGGY x MAHDIYAR • https://t.me/mp3probot',
      );

      final mismatchScore = matchScore(original, remix);
      final exactRemixScore = matchScore(remix, remix);

      expect(exactRemixScore, closeTo(1.0, 0.001));
      expect(mismatchScore, lessThan(0.55));
      expect(mismatchScore, lessThan(exactRemixScore * 0.6));
    });

    test('matches Persian tracks with Arabic/Persian character variants', () {
      final spotifyFa = cleanTitle('امیر بی‌گزند', rawArtist: 'محسن چاوشی');
      final telegramFa = cleanTitle(
        'محسن چاوشي - امير بي گزند (آهنگ جدید) @persian_music',
      );

      final score = matchScore(spotifyFa, telegramFa);
      expect(score, greaterThan(0.90));
    });
  });

  group('cleanTitle (fixes)', () {
    test(
      'splits "Artist - Title" when the artist is only a link or handle',
      () {
        final c = cleanTitle(
          'Sirvan Khosravi - Dobareh',
          rawArtist: 'https://t.me/some_channel @some_channel',
        );
        expect(c.title, 'Dobareh');
        expect(c.artists, equals(['Sirvan Khosravi']));
      },
    );

    test('drops Persian Telegram phrases from the artist', () {
      final c = cleanTitle(
        'Baroon',
        rawArtist: 'Siavash Ghomayshi کانال تلگرام',
      );
      expect(c.artists, equals(['Siavash Ghomayshi']));
    });
  });
}
