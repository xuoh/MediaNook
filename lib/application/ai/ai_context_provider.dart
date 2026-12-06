import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/ai_assistant_entities.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_source_entities.dart';

/// Tracks the user's live page, open work, chapter excerpt, selected text, and
/// active audio playback so the AI Assistant can act with automatic context.
class AiActiveContextNotifier extends Notifier<AiActiveContextSnapshot> {
  @override
  AiActiveContextSnapshot build() => const AiActiveContextSnapshot();

  void setActivePage(String page) {
    if (state.activePage == page) return;
    state = AiActiveContextSnapshot(
      activePage: page,
      mediaItemUuid: state.mediaItemUuid,
      mediaType: state.mediaType,
      title: state.title,
      author: state.author,
      chapterTitle: state.chapterTitle,
      chapterExcerpt: state.chapterExcerpt,
      selectedText: state.selectedText,
      nowPlayingTitle: state.nowPlayingTitle,
      isPlayingAudio: state.isPlayingAudio,
    );
  }

  void setActiveWork({
    required String mediaItemUuid,
    required MediaType mediaType,
    required String title,
    String? author,
    String? chapterTitle,
    String? chapterExcerpt,
    String? selectedText,
  }) {
    state = AiActiveContextSnapshot(
      activePage: state.activePage,
      mediaItemUuid: mediaItemUuid,
      mediaType: mediaType,
      title: title,
      author: author,
      chapterTitle: chapterTitle,
      chapterExcerpt: chapterExcerpt,
      selectedText: selectedText,
      nowPlayingTitle: state.nowPlayingTitle,
      isPlayingAudio: state.isPlayingAudio,
    );
  }

  void updateReaderExcerpt({
    String? chapterTitle,
    String? chapterExcerpt,
    String? selectedText,
  }) {
    state = AiActiveContextSnapshot(
      activePage: state.activePage,
      mediaItemUuid: state.mediaItemUuid,
      mediaType: state.mediaType,
      title: state.title,
      author: state.author,
      chapterTitle: chapterTitle ?? state.chapterTitle,
      chapterExcerpt: chapterExcerpt ?? state.chapterExcerpt,
      selectedText: selectedText ?? state.selectedText,
      nowPlayingTitle: state.nowPlayingTitle,
      isPlayingAudio: state.isPlayingAudio,
    );
  }

  void clearActiveWork() {
    state = AiActiveContextSnapshot(
      activePage: state.activePage,
      nowPlayingTitle: state.nowPlayingTitle,
      isPlayingAudio: state.isPlayingAudio,
    );
  }

  void syncAudioPlayback({
    String? nowPlayingTitle,
    required bool isPlayingAudio,
  }) {
    if (state.nowPlayingTitle == nowPlayingTitle &&
        state.isPlayingAudio == isPlayingAudio) {
      return;
    }
    state = AiActiveContextSnapshot(
      activePage: state.activePage,
      mediaItemUuid: state.mediaItemUuid,
      mediaType: state.mediaType,
      title: state.title,
      author: state.author,
      chapterTitle: state.chapterTitle,
      chapterExcerpt: state.chapterExcerpt,
      selectedText: state.selectedText,
      nowPlayingTitle: nowPlayingTitle,
      isPlayingAudio: isPlayingAudio,
    );
  }
}

final aiActiveContextProvider =
    NotifierProvider<AiActiveContextNotifier, AiActiveContextSnapshot>(
  AiActiveContextNotifier.new,
);

/// UI commands emitted by AI tool calls and handled by `MainShell` without
/// coupling `lib/application` to `lib/presentation`.
sealed class AiUiCommand {
  const AiUiCommand();
}

final class AiNavigatePageCommand extends AiUiCommand {
  const AiNavigatePageCommand(this.page);

  /// One of: `home`, `books`, `comics`, `videos`, `audio`, `online`, `stats`,
  /// `sources`, `settings`.
  final String page;
}

final class AiOpenLocalItemCommand extends AiUiCommand {
  const AiOpenLocalItemCommand(this.entry);

  final MediaItemWithProgress entry;
}

final class AiOpenOnlineWorkCommand extends AiUiCommand {
  const AiOpenOnlineWorkCommand({
    required this.source,
    required this.item,
  });

  final OnlineRuleSource source;
  final OnlineSearchResult item;
}

final class AiShowToastCommand extends AiUiCommand {
  const AiShowToastCommand(this.message);

  final String message;
}

class AiUiCommandNotifier extends Notifier<({int seq, AiUiCommand? command})> {
  @override
  ({int seq, AiUiCommand? command}) build() => (seq: 0, command: null);

  void emit(AiUiCommand command) {
    state = (seq: state.seq + 1, command: command);
  }
}

final aiUiCommandProvider =
    NotifierProvider<AiUiCommandNotifier, ({int seq, AiUiCommand? command})>(
  AiUiCommandNotifier.new,
);
