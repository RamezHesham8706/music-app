import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/library/tag_guesser.dart';

void main() {
  test('reads artist and title from a dashed file name', () {
    final g = guessFromPath('/music/Amr Diab - Tamally Maak.mp3');
    expect(g.artist, 'Amr Diab');
    expect(g.title, 'Tamally Maak');
  });

  test('drops the track number and the upload noise', () {
    final g = guessFromPath(
        '/music/03 - Amr Diab - Nour El Ein (Official Music Video) [HD].mp3');
    expect(g.trackNumber, 3);
    expect(g.artist, 'Amr Diab');
    expect(g.title, 'Nour El Ein');
  });

  test('falls back to the album folder and the year', () {
    final g = guessFromPath('/music/Amr Diab/1988 - Mayyal/05 - Yekhalleek.mp3');
    expect(g.trackNumber, 5);
    expect(g.title, 'Yekhalleek');
    expect(g.album, 'Mayyal');
    expect(g.year, 1988);
  });

  test('keeps an Arabic title intact', () {
    final g = guessFromPath('/music/محمد منير - شيكولاتة.mp3');
    expect(g.artist, 'محمد منير');
    expect(g.title, 'شيكولاتة');
  });

  test('ignores generic folders when guessing the album', () {
    final g = guessFromPath('/storage/emulated/0/Download/track 07.mp3');
    expect(g.album, '');
    expect(g.title, 'track 07');
  });

  test('strips bare quality tags', () {
    expect(stripNoise('Tamally Maak 320kbps'), 'Tamally Maak');
    expect(stripNoise('Nour El Ein (Lyrics)'), 'Nour El Ein');
  });
}
