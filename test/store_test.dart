import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models/models.dart';
import 'package:music_app/data/store/app_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory temp;
  late AppStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('music_test');
    store = AppStore(temp);
    await store.load();
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('library round-trips through the JSON document', () async {
    final track = Track(
      id: 'tr_1',
      title: 'Temly Maak',
      artist: 'Amr Diab',
      album: 'Test Album',
      uri: '/music/temly.mp3',
      addedAt: DateTime.now(),
      durationMs: 275000,
      favorite: true,
    );
    await store.upsertTrack(track);
    await store.flush();

    final reloaded = AppStore(temp);
    await reloaded.load();
    expect(reloaded.trackCount, 1);
    expect(reloaded.track('tr_1')!.title, 'Temly Maak');
    expect(reloaded.track('tr_1')!.favorite, isTrue);
    expect(reloaded.favorites.length, 1);
  });

  test('search folds Arabic letters and ignores diacritics', () async {
    await store.upsertTrack(Track(
      id: 'tr_2',
      title: 'أحمد سعد',
      uri: '/music/a.mp3',
      addedAt: DateTime.now(),
    ));
    expect(store.searchTracks('احمد'), hasLength(1));
    expect(store.searchTracks('أحمد'), hasLength(1));
  });

  test('playlists keep order and drop removed tracks', () async {
    await store.upsertTrack(Track(
      id: 'a',
      title: 'A',
      uri: '/a.mp3',
      addedAt: DateTime.now(),
    ));
    await store.upsertTrack(Track(
      id: 'b',
      title: 'B',
      uri: '/b.mp3',
      addedAt: DateTime.now(),
    ));
    final pl = await store.createPlaylist('Mix', ['a', 'b']);
    await store.reorderPlaylist(pl.id, 0, 1);
    expect(store.playlist(pl.id)!.trackIds, ['b', 'a']);
    await store.removeTrack('b');
    expect(store.playlist(pl.id)!.trackIds, ['a']);
  });
}
