import 'package:fluent_ui/fluent_ui.dart';

import '../../../../domain/entities/online_source_entities.dart';
import '../book_reader/reflow_reader_page.dart';

/// Unified online book reader delegating directly to the local Sky-Glass
/// desktop [ReflowReaderPage] workbench so online and local books share 100%
/// identical typography, themes, layout modes, sidebars, and controls.
class OnlineBookReaderPage extends StatelessWidget {
  const OnlineBookReaderPage({
    super.key,
    required this.detail,
    this.initialChapterIndex = 0,
    this.initialScrollFraction = 0.0,
    this.initialLocatorJson,
  });

  final OnlineWorkDetail detail;
  final int initialChapterIndex;
  final double initialScrollFraction;
  final String? initialLocatorJson;

  @override
  Widget build(BuildContext context) {
    return ReflowReaderPage.online(
      detail: detail,
      initialChapterIndex: initialChapterIndex,
      initialScrollFraction: initialScrollFraction,
      initialLocatorJson: initialLocatorJson,
    );
  }
}
