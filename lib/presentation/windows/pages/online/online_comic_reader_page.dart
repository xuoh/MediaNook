import 'package:fluent_ui/fluent_ui.dart';

import '../../../../domain/entities/online_source_entities.dart';
import '../comic_reader/comic_reader_page.dart';

/// Unified online comic reader delegating directly to the local Sky-Glass
/// desktop [ComicReaderPage] workbench so online and local comics share 100%
/// identical single/double/webtoon modes, spread pairing, fit options, zoom,
/// auto-scroll, sidebars, and floating progress controls.
class OnlineComicReaderPage extends StatelessWidget {
  const OnlineComicReaderPage({
    super.key,
    required this.detail,
    this.initialChapterIndex = 0,
    this.initialPageIndex = 0,
    this.initialScrollFraction = 0.0,
  });

  final OnlineWorkDetail detail;
  final int initialChapterIndex;
  final int initialPageIndex;
  final double initialScrollFraction;

  @override
  Widget build(BuildContext context) {
    return ComicReaderPage.online(
      detail: detail,
      initialChapterIndex: initialChapterIndex,
      initialPageIndex: initialPageIndex,
      initialScrollFraction: initialScrollFraction,
    );
  }
}
