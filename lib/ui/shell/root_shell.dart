import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/tokens.dart';
import '../app.dart';
import '../home/home_screen.dart';
import '../library/library_screen.dart';
import '../player/now_playing_screen.dart';
import '../player/queue_screen.dart';
import '../playlists/playlist_screen.dart';
import '../search/search_screen.dart';
import '../settings/settings_screen.dart';
import 'mini_player.dart';

/// The frame: navigation on the phone, sidebar on tablet, sidebar plus an
/// up-next column at 1240dp and wider.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    final layout = context.layout;
    final palette = context.palette;

    final content = IndexedStack(
      index: _index,
      children: const [HomeScreen(), SearchScreen(), LibraryScreen()],
    );

    final mini = ListenableBuilder(
      listenable: services.playback,
      builder: (context, _) => Padding(
        padding: EdgeInsets.symmetric(
          horizontal: layout.hasSidebar ? 0 : 8,
          vertical: layout.hasSidebar ? 0 : 4,
        ),
        child: MiniPlayer(playback: services.playback, wide: layout.hasSidebar),
      ),
    );

    if (layout.hasSidebar) {
      return Scaffold(
        backgroundColor: palette.background,
        body: Row(
          children: [
            ListenableBuilder(
              listenable: services.store,
              builder: (context, _) => AppSidebar(
                index: _index,
                onChanged: (i) => setState(() => _index = i),
                playlists: services.store.playlists,
                compact: !layout.hasRightBar && layout.width < 1100,
                onSettings: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ),
                onPlaylistTap: (pl) => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => PlaylistScreen(playlistId: pl.id)),
                ),
              ),
            ),
            Expanded(
              child: Column(
                children: [
                  Expanded(child: content),
                  SafeArea(top: false, child: mini),
                ],
              ),
            ),
            if (layout.hasRightBar)
              SizedBox(
                width: layout.rightBarWidth,
                child: SafeArea(
                  left: false,
                  child: Column(
                    children: [
                      const SizedBox(height: 16),
                      Expanded(child: QueueList(playback: services.playback, compact: true)),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Expanded(child: content),
            mini,
            AppBottomNav(
              index: _index,
              onChanged: (i) => setState(() => _index = i),
            ),
            const SizedBox(height: Tok.unit),
          ],
        ),
      ),
    );
  }
}
