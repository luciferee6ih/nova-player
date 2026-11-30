import 'package:nova_player/features/lyrics/lrc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('parseLrc', () {
    test('parses [mm:ss.xx], [mm:ss.xxx], and [mm:ss] formats', () {
      const lrc = '''
[00:05]First line without fractions
[00:12.34]Second line with hundredths
[01:02.345]Third line with milliseconds
''';
      final doc = parseLrc(lrc);

      expect(doc.lines, hasLength(3));
      expect(doc.lines[0].time, const Duration(seconds: 5));
      expect(doc.lines[0].text, 'First line without fractions');

      expect(doc.lines[1].time, const Duration(seconds: 12, milliseconds: 340));
      expect(doc.lines[1].text, 'Second line with hundredths');

      expect(
        doc.lines[2].time,
        const Duration(minutes: 1, seconds: 2, milliseconds: 345),
      );
      expect(doc.lines[2].text, 'Third line with milliseconds');
    });

    test(
      'expands multiple timestamps on a single line and sorts chronologically',
      () {
        const lrc = '''
[00:45.00][00:15.50]Repeated chorus line
[00:30.00]Middle verse line
''';
        final doc = parseLrc(lrc);

        expect(doc.lines, hasLength(3));
        expect(
          doc.lines[0].time,
          const Duration(seconds: 15, milliseconds: 500),
        );
        expect(doc.lines[0].text, 'Repeated chorus line');

        expect(doc.lines[1].time, const Duration(seconds: 30));
        expect(doc.lines[1].text, 'Middle verse line');

        expect(doc.lines[2].time, const Duration(seconds: 45));
        expect(doc.lines[2].text, 'Repeated chorus line');
      },
    );

    test('parses metadata tags and applies offsets (positive = sooner)', () {
      const positiveOffsetLrc = '''
[ar:Homayoun Shajarian]
[ti:Arayeshe Ghaliz]
[al:Arayeshe Ghaliz]
[by:NOVA]
[offset:+500]
[00:10.00]Line shown sooner
''';
      final posDoc = parseLrc(positiveOffsetLrc);

      expect(posDoc.tags['ar'], 'Homayoun Shajarian');
      expect(posDoc.tags['ti'], 'Arayeshe Ghaliz');
      expect(posDoc.tags['al'], 'Arayeshe Ghaliz');
      expect(posDoc.tags['by'], 'NOVA');
      expect(posDoc.offset, const Duration(milliseconds: 500));
      expect(
        posDoc.lines.single.time,
        const Duration(seconds: 9, milliseconds: 500),
      );

      const largeOffsetLrc = '''
[offset:+1500]
[00:01.00]Clamped to zero
[00:05.25]Shown sooner
''';
      final largeDoc = parseLrc(largeOffsetLrc);

      expect(largeDoc.offset, const Duration(milliseconds: 1500));
      expect(largeDoc.lines[0].time, Duration.zero);
      expect(
        largeDoc.lines[1].time,
        const Duration(seconds: 3, milliseconds: 750),
      );
    });

    test(
      'parses enhanced word timing <mm:ss.xx> and applies offset to words',
      () {
        const lrc = '''
[offset:-200]
[00:10.00]<00:10.00>Hello <00:10.50>world <00:11.20>today
''';
        final doc = parseLrc(lrc);

        expect(doc.lines, hasLength(1));
        final line = doc.lines.single;
        expect(line.time, const Duration(seconds: 10, milliseconds: 200));
        expect(line.text, 'Hello world today');
        expect(line.words, hasLength(3));

        expect(
          line.words[0].start,
          const Duration(seconds: 10, milliseconds: 200),
        );
        expect(line.words[0].text, 'Hello ');

        expect(
          line.words[1].start,
          const Duration(seconds: 10, milliseconds: 700),
        );
        expect(line.words[1].text, 'world ');

        expect(
          line.words[2].start,
          const Duration(seconds: 11, milliseconds: 400),
        );
        expect(line.words[2].text, 'today');
      },
    );

    test(
      'handles UTF-8 BOM, CRLF line endings, empty lines, and untimed lines',
      () {
        const lrc =
            '\uFEFF[ti:Test Song]\r\n'
            '\r\n'
            'Plain comment without timestamp\r\n'
            '   \r\n'
            '[00:02.00]Valid CRLF line\r\n';

        final doc = parseLrc(lrc);

        expect(doc.tags['ti'], 'Test Song');
        expect(doc.lines, hasLength(1));
        expect(doc.lines.single.time, const Duration(seconds: 2));
        expect(doc.lines.single.text, 'Valid CRLF line');
      },
    );

    test('preserves Persian and Arabic text verbatim', () {
      const lrc = '''
[ar:محسن چاوشی]
[ti:امیر بی‌گزند]
[00:14.20]من همانم که وضو با تپش دل می‌ساخت
[00:21.80]يا حبيبي في كل زمان ومكان
''';
      final doc = parseLrc(lrc);

      expect(doc.tags['ar'], 'محسن چاوشی');
      expect(doc.tags['ti'], 'امیر بی‌گزند');
      expect(doc.lines, hasLength(2));
      expect(doc.lines[0].text, 'من همانم که وضو با تپش دل می‌ساخت');
      expect(doc.lines[1].text, 'يا حبيبي في كل زمان ومكان');
    });

    test('never throws on malformed input and skips invalid timestamps', () {
      const badInput = '''
[99:99.99]Invalid seconds over 59
[abc:de.fg]Non-numeric timestamp
[00:10.00
random garbage ]]] [[[
[offset:not_a_number]
[00:08.50]Valid surviving line
''';
      final doc = parseLrc(badInput);

      expect(doc.offset, Duration.zero);
      expect(doc.lines, hasLength(1));
      expect(
        doc.lines.single.time,
        const Duration(seconds: 8, milliseconds: 500),
      );
      expect(doc.lines.single.text, 'Valid surviving line');
    });
  });

  group('indexAt', () {
    final lines = parseLrc('''
[00:05.00]Line 0
[00:10.00]Line 1
[00:10.00]Line 2 (duplicate timestamp)
[00:20.00]Line 3
''').lines;

    test('returns -1 when list is empty or position is before first line', () {
      expect(indexAt(const [], const Duration(seconds: 5)), -1);
      expect(indexAt(lines, Duration.zero), -1);
      expect(indexAt(lines, const Duration(seconds: 4, milliseconds: 999)), -1);
    });

    test(
      'returns exact and intermediate active line indices via binary search',
      () {
        expect(indexAt(lines, const Duration(seconds: 5)), 0);
        expect(
          indexAt(lines, const Duration(seconds: 7, milliseconds: 500)),
          0,
        );
        expect(indexAt(lines, const Duration(seconds: 10)), 2);
        expect(indexAt(lines, const Duration(seconds: 15)), 2);
        expect(indexAt(lines, const Duration(seconds: 20)), 3);
        expect(indexAt(lines, const Duration(minutes: 5)), 3);
      },
    );
  });
}
