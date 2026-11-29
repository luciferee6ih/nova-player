// Telegram music downloads belong in the library; voice messages do not.
import 'package:flutter_test/flutter_test.dart';
import 'package:nova_player/features/library/data/scanner/scanner.dart';

void main() {
  const root = '/storage/emulated/0';
  test('Telegram Audio and Download/Telegram are scanned by default', () {
    for (final path in [
      '$root/Android/media/org.telegram.messenger/Telegram/Telegram Audio/song.mp3',
      '$root/Telegram/Telegram Audio/song.mp3',
      '$root/Download/Telegram/song.mp3',
      '$root/Download/song.flac',
    ]) {
      expect(isIgnoredScanPath(path), isFalse, reason: path);
    }
  });

  test('voice messages and app-private data stay out', () {
    expect(
      isIgnoredScanPath(
        '$root/Android/media/org.telegram.messenger/Telegram/Telegram Voice/1.ogg',
      ),
      isTrue,
    );
    expect(
      isIgnoredScanPath(
        '$root/Android/data/org.telegram.messenger/files/a.mp3',
      ),
      isTrue,
    );
    expect(
      isIgnoredScanPath('$root/WhatsApp/Media/WhatsApp Audio/a.mp3'),
      isTrue,
    );
  });
}
