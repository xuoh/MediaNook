import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/text_encoding.dart';
import '../../domain/datasources/book_speech.dart';
import '../../domain/entities/media_enums.dart';
import '../../domain/entities/media_item.dart';
import '../../domain/entities/online_source_entities.dart';
import '../../domain/entities/reflow_book.dart';
import '../audio_player/audio_playback_controller.dart';
import '../online/online_chapter_cache.dart';
import '../online/online_reader_adapters.dart';
import '../providers/app_providers.dart';
import '../stats/media_activity_tracker.dart';
import 'media_reader_opener.dart';
import 'reflow_paginator.dart';
import 'speech_chunks.dart';

export '../../domain/datasources/book_speech.dart';
export '../providers/app_providers.dart'
    show
        httpSpeechProvider,
        remoteSpeechDiscoveryProvider,
        speechOutputProvider,
        speechStoreProvider,
        systemSpeechProvider;
export 'speech_chunks.dart';

final speechPositionProvider = FutureProvider.family<SpeechAnchor?, String>((
  ref,
  mediaItemUuid,
) async {
  try {
    final pos = await ref.watch(speechStoreProvider).position(mediaItemUuid);
    if (pos != null && pos.length == 3) {
      return (chapter: pos[0], block: pos[1], offset: pos[2]);
    }
  } catch (_) {}
  return null;
});

final ttsPlaybackProvider =
    NotifierProvider<TtsPlaybackController, TtsPlaybackState>(
      TtsPlaybackController.new,
    );

class TtsPlaybackState {
  const TtsPlaybackState({
    this.entry,
    this.online,
    this.encoding,
    this.chunk,
    this.chapterTitle = '',
    this.playing = false,
    this.error,
    this.rate = 1,
    this.volume = 100,
    this.sleep = 0,
    this.focus = false,
  });
  final MediaItemWithProgress? entry;
  final OnlineWorkDetail? online;
  final TextEncoding? encoding;
  final SpeechChunk? chunk;
  final String chapterTitle;
  final bool playing, focus;
  final String? error;
  final double rate, volume;
  final int sleep;
  TtsPlaybackState update({
    SpeechChunk? chunk,
    String? title,
    bool? playing,
    bool? focus,
    String? error,
    double? rate,
    double? volume,
    int? sleep,
  }) => TtsPlaybackState(
    entry: entry,
    online: online,
    encoding: encoding,
    chunk: chunk ?? this.chunk,
    chapterTitle: title ?? chapterTitle,
    playing: playing ?? this.playing,
    focus: focus ?? this.focus,
    error: error,
    rate: rate ?? this.rate,
    volume: volume ?? this.volume,
    sleep: sleep ?? this.sleep,
  );
}

typedef _Clip = ({Uint8List? data, Object? failure});
typedef _ClipJob = ({SpeechCancellation token, Future<_Clip> result});
typedef _ChapterSpeech = ({String title, List<SpeechChunk> chunks});

class TtsPlaybackController extends Notifier<TtsPlaybackState> {
  ReflowBookHandle? _book;
  List<SpeechChunk> _chunks = [];
  final _clips = <SpeechAnchor, _ClipJob>{};
  Future<_ChapterSpeech?>? _lookahead;
  int? _lookaheadChapter;
  SpeechCancellation _token = SpeechCancellation();
  SpeechProfile _profile = const SpeechProfile();
  SpeechProfile get profile => _profile;
  SpeechDictionary _dictionary = SpeechDictionary('');
  int _chapter = 0, _index = 0, _baseReadSeconds = 0;
  SpeechAnchor _requested = (chapter: 0, block: 0, offset: 0);
  BookSpeechOutput? _player;
  TextEncoding? _encoding;
  StreamSubscription<bool>? _completion;
  StreamSubscription<String>? _errors;
  Timer? _timer;
  Future<void> _audioTail = Future.value();
  Future<void> _saveTail = Future.value();
  bool _loaded = false;
  bool _ready = false;
  bool _switchingBook = false;
  bool _rateTouched = false;
  bool _volumeTouched = false;
  int _activityToken = 0;

  @override
  TtsPlaybackState build() {
    final tracker = ref.read(mediaActivityTrackerProvider);
    listenSelf((prev, next) {
      if (next.playing && _activityToken == 0) {
        _activityToken = tracker.startPlaybackSession(MediaType.book);
      } else if (!next.playing && _activityToken != 0) {
        tracker.endSession(_activityToken);
        _activityToken = 0;
      }
    });
    ref.onDispose(() {
      if (_activityToken != 0) {
        tracker.endSession(_activityToken);
        _activityToken = 0;
      }
      _invalidate();
      _timer?.cancel();
      unawaited(_book?.close());
      unawaited(_audioTail.whenComplete(() => _player?.dispose()));
    });
    unawaited(_hydratePlaybackPrefs());
    return const TtsPlaybackState();
  }

  Future<void> _hydratePlaybackPrefs() async {
    try {
      final profile = await loadProfile();
      if (!ref.mounted) return;
      final nextRate = _rateTouched ? state.rate : profile.rate;
      final nextVolume = _volumeTouched ? state.volume : profile.volume;
      if (nextRate != state.rate || nextVolume != state.volume) {
        state = state.update(
          rate: nextRate,
          volume: nextVolume,
          error: state.error,
        );
      }
    } catch (_) {}
  }

  Future<SpeechProfile> loadProfile() async {
    if (_loaded) return _profile;
    final saved = await ref.read(speechStoreProvider).load();
    if (!_loaded) {
      _profile = saved;
      _loaded = true;
    }
    return _profile;
  }

  Future<void> configure(SpeechProfile value) async {
    final dictionary = SpeechDictionary(value.replace ? value.dictionary : '');
    if (value.engine != SpeechEngine.system) SpeechRequest.build(value, 'test');
    final merged = value.copyWith(rate: state.rate, volume: state.volume);
    await ref.read(speechStoreProvider).save(merged);
    _profile = merged;
    _loaded = true;
    _dictionary = dictionary;
    if (_book != null) await _seekAnchor(state.chunk?.anchor ?? _requested);
  }

  Future<void> offline({bool autoPlay = false}) async {
    if (!_loaded) {
      try {
        await loadProfile();
      } catch (_) {}
    }
    _profile = _profile.copyWith(engine: SpeechEngine.system);
    _loaded = true;
    if (autoPlay && state.entry != null) {
      await ref.read(audioPlaybackProvider.notifier).pause();
      if (!ref.mounted || state.entry == null) return;
      state = state.update(playing: true, focus: true);
    }
    if (_book != null) {
      await _seekAnchor(state.chunk?.anchor ?? _requested);
    } else if (autoPlay && state.entry != null) {
      await start(
        state.entry!,
        _requested,
        online: state.online,
        encoding: _encoding,
      );
    }
  }

  void _invalidate() {
    _token.cancel();
    _token = SpeechCancellation();
    for (final job in _clips.values) {
      job.token.cancel();
    }
    _clips.clear();
    _ready = false;
    _lookahead = null;
    _lookaheadChapter = null;
    unawaited(_completion?.cancel());
    _completion = null;
    unawaited(_errors?.cancel());
    _errors = null;
  }

  bool _live(SpeechCancellation token) => !token.cancelled && ref.mounted;
  Future<void> _audio(Future<void> Function() action) {
    final next = _audioTail.then((_) => action());
    _audioTail = next.catchError((_) {});
    return next;
  }

  Future<void> _quiet() => _audio(() async {
    await _player?.stop();
  });
  void _fail(Object error, SpeechCancellation token) {
    if (!_live(token)) return;
    _invalidate();
    unawaited(_quiet());
    state = state.update(playing: false, error: error.toString());
  }

  Future<void> start(
    MediaItemWithProgress entry,
    SpeechAnchor anchor, {
    OnlineWorkDetail? online,
    TextEncoding? encoding,
    bool resume = false,
  }) async {
    _invalidate();
    final token = _token;
    _timer?.cancel();
    _chunks = [];
    _requested = anchor;
    _encoding = encoding;
    _switchingBook = true;
    final old = _book;
    _book = null;
    state = TtsPlaybackState(
      entry: entry,
      online: online,
      encoding: encoding,
      playing: true,
      focus: true,
      rate: state.rate,
      volume: state.volume,
    );
    try {
      await Future.wait([
        _quiet(),
        if (old != null) old.close(),
        ref.read(audioPlaybackProvider.notifier).pause(),
      ]);
      if (!_live(token)) return;
      final loadedProfile = await loadProfile();
      if (!_live(token)) return;
      final hydratedRate = _rateTouched ? state.rate : loadedProfile.rate;
      final hydratedVolume = _volumeTouched ? state.volume : loadedProfile.volume;
      if (hydratedRate != state.rate || hydratedVolume != state.volume) {
        state = state.update(rate: hydratedRate, volume: hydratedVolume);
      }
      _dictionary = SpeechDictionary(
        _profile.replace ? _profile.dictionary : '',
      );
      if (resume) {
        await _saveTail;
        if (!_live(token)) return;
        final pos = await ref
            .read(speechStoreProvider)
            .position(entry.item.uuid);
        if (!_live(token)) return;
        if (pos != null && pos.length == 3) {
          anchor = (chapter: pos[0], block: pos[1], offset: pos[2]);
        }
      }
      final handle = online == null
          ? await ref
                .read(mediaReaderOpenerProvider)
                .openReflowBook(entry, overrideTxtEncoding: encoding)
          : OnlineReflowBookHandle(
              detail: online,
              service: ref.read(onlineSourceServiceProvider),
              cache: ref.read(onlineChapterCacheProvider),
              httpProxy: ref
                  .read(appSettingsProvider)
                  .asData
                  ?.value
                  .videoScraperSettings
                  .httpProxy,
            );
      if (!_live(token)) {
        await handle.close();
        return;
      }
      _book = handle;
      _requested = anchor;
      _baseReadSeconds = await _readExistingSeconds(entry, online);
      if (!_live(token)) return;
      _switchingBook = false;
      await _load(anchor, token);
    } catch (error) {
      if (_live(token)) _switchingBook = false;
      _fail(error, token);
    }
  }

  Future<_ChapterSpeech> _readChapter(
    ReflowBookHandle book,
    int chapter,
  ) async {
    final dictionary = _dictionary;
    final content = await book.loadChapter(chapter);
    return (
      title: content.title,
      chunks: splitSpeechChapter(content, dictionary),
    );
  }

  Future<void> _load(
    SpeechAnchor anchor,
    SpeechCancellation token, {
    bool last = false,
  }) async {
    final book = _book;
    if (book == null) return;
    var chapter = anchor.chapter.clamp(
      0,
      book.chapterCount == 0 ? 0 : book.chapterCount - 1,
    );
    while (_live(token) && chapter >= 0 && chapter < book.chapterCount) {
      final cached = _lookaheadChapter == chapter ? await _lookahead : null;
      if (!_live(token)) return;
      _lookahead = null;
      _lookaheadChapter = null;
      final content = cached ?? await _readChapter(book, chapter);
      if (!_live(token)) return;
      _chunks = content.chunks;
      _chapter = chapter;
      _index = last
          ? _chunks.length - 1
          : chapter != anchor.chapter
          ? 0
          : _chunks.indexWhere(
              (part) =>
                  part.anchor.block > anchor.block ||
                  part.anchor.block == anchor.block && part.end > anchor.offset,
            );
      if (!last &&
          chapter == anchor.chapter &&
          _index >= 0 &&
          _index < _chunks.length) {
        final chunk = _chunks[_index];
        if (chunk.anchor.block == anchor.block &&
            chunk.anchor.offset < anchor.offset) {
          final remainder = chunk.startingAt(anchor.offset, _dictionary);
          if (remainder == null) {
            _index++;
          } else {
            _chunks[_index] = remainder;
          }
        }
      }
      if (_index >= 0 && _index < _chunks.length) {
        state = state.update(title: content.title);
        await _present(token);
        return;
      }
      if (state.sleep == -1) break;
      chapter += last ? -1 : 1;
    }
    if (_live(token)) await stop();
  }

  Future<_Clip> _prepare(SpeechChunk chunk) =>
      _clips.putIfAbsent(chunk.anchor, () {
        final token = SpeechCancellation();
        return (token: token, result: _synthesize(chunk.spoken, token));
      }).result;

  Future<_Clip> _synthesize(String text, SpeechCancellation token) async {
    try {
      final backend = ref.read(
        _profile.engine == SpeechEngine.system
            ? systemSpeechProvider
            : httpSpeechProvider,
      );
      return (
        data: await backend.synthesize(text, _profile, token),
        failure: null,
      );
    } catch (error) {
      return (data: null, failure: error);
    }
  }

  Future<void> _prefetch(
    SpeechChunk current,
    int index,
    SpeechCancellation token,
  ) async {
    final next = _chunks.skip(index + 1).take(2).toList();
    for (final part in next) {
      unawaited(_prepare(part));
    }
    final book = _book;
    final chapter = current.anchor.chapter + 1;
    if (next.length == 2 ||
        state.sleep == -1 ||
        book == null ||
        chapter >= book.chapterCount) {
      return;
    }
    _lookaheadChapter = chapter;
    final upcoming = await (_lookahead ??= _readChapter(
      book,
      chapter,
    ).then<_ChapterSpeech?>((value) => value, onError: (Object _) => null));
    if (!_live(token) ||
        state.chunk != current ||
        upcoming == null ||
        state.sleep == -1) {
      return;
    }
    for (final part in upcoming.chunks.take(2 - next.length)) {
      unawaited(_prepare(part));
    }
  }

  Future<void> _present(SpeechCancellation token) async {
    try {
      final index = _index;
      final chunk = _chunks[index];
      _ready = false;
      _clips.removeWhere(
        (key, _) =>
            key.chapter < _chapter ||
            (key.chapter == _chapter &&
                key != chunk.anchor &&
                !_chunks
                    .skip(index + 1)
                    .take(2)
                    .any((part) => part.anchor == key)),
      );
      state = state.update(chunk: chunk);
      final clip = _prepare(chunk);
      unawaited(_prefetch(chunk, index, token));
      final result = await clip;
      if (!_live(token)) return;
      if (result.failure != null) throw result.failure!;
      await _audio(() async {
        if (!_live(token)) return;
        final player = _player ??= ref.read(speechOutputProvider)();
        await _completion?.cancel();
        await _errors?.cancel();
        if (!_live(token)) return;
        _errors = player.errors.listen(
          (_) => _fail(StateError('Unable to play synthesized audio'), token),
        );
        await player.open(result.data!);
        if (!_live(token)) return;
        await player.setRate(state.rate);
        await player.setVolume(state.volume);
        if (!_live(token)) return;
        _completion = player.completed.where((done) => done).take(1).listen((
          _,
        ) {
          if (_live(token) && _ready && state.chunk == chunk) {
            unawaited(_advance(token));
          }
        });
        _ready = true;
        if (state.playing) await player.play();
        if (!_live(token)) return;
        final activeEntry = state.entry!;
        final activeOnline = state.online;
        final activeBook = _book;
        final id = activeEntry.item.uuid;
        final store = ref.read(speechStoreProvider);
        final anchor = chunk.anchor;
        final chunkCount = _chunks.length;
        final chapterTitle = state.chapterTitle;
        _saveTail = _saveTail
            .then((_) async {
              await store.mark(id, anchor.chapter, anchor.block, anchor.offset);
              if (ref.mounted) {
                ref.invalidate(speechPositionProvider(id));
              }
              if (activeBook != null) {
                await _persistBookProgress(
                  entry: activeEntry,
                  online: activeOnline,
                  book: activeBook,
                  anchor: anchor,
                  chunkIndex: index,
                  chunkCount: chunkCount,
                  chapterTitle: chapterTitle,
                );
              }
            })
            .catchError((_) {});
      });
    } catch (error) {
      _fail(error, token);
    }
  }

  Future<void> _advance(SpeechCancellation token) async {
    _ready = false;
    try {
      if (_index + 1 < _chunks.length) {
        _index++;
        await _present(token);
      } else if (state.sleep == -1 || _chapter + 1 >= _book!.chapterCount) {
        await stop();
      } else {
        await _load((chapter: _chapter + 1, block: 0, offset: 0), token);
      }
    } catch (error) {
      _fail(error, token);
    }
  }

  Future<void> _seekAnchor(SpeechAnchor anchor, {bool last = false}) async {
    _invalidate();
    final token = _token;
    try {
      await _quiet();
      if (!_live(token)) return;
      await _load(anchor, token, last: last);
    } catch (error) {
      _fail(error, token);
    }
  }

  Future<void> skip(int delta) async {
    if (_chunks.isEmpty || _switchingBook) return;
    final next = _index + delta;
    if (next < 0 && _chapter > 0) {
      await _seekAnchor((
        chapter: _chapter - 1,
        block: 0,
        offset: 0,
      ), last: true);
    } else if (next >= _chunks.length && _chapter + 1 < _book!.chapterCount) {
      await _seekAnchor((chapter: _chapter + 1, block: 0, offset: 0));
    } else if (next >= 0 && next < _chunks.length) {
      await _seekAnchor(_chunks[next].anchor);
    }
  }

  Future<void> pause({bool yieldFocus = false}) async {
    if (state.entry == null) return;
    state = state.update(
      playing: false,
      focus: !yieldFocus && state.focus,
      error: state.error,
    );
    await _audio(() async {
      await _player?.pause();
    });
  }

  Future<void> play() async {
    if (state.entry == null) return;
    final token = _token;
    await ref.read(audioPlaybackProvider.notifier).pause();
    if (!_live(token)) return;
    final retry = state.error != null;
    state = state.update(playing: true, focus: true);
    if (retry && _book == null) {
      await start(
        state.entry!,
        _requested,
        online: state.online,
        encoding: _encoding,
      );
    } else if (retry) {
      await _seekAnchor(state.chunk?.anchor ?? _requested);
    } else if (_ready) {
      await _audio(() async {
        if (_live(token) && state.playing) await _player?.play();
      });
    }
  }

  Future<int> _readExistingSeconds(
    MediaItemWithProgress entry,
    OnlineWorkDetail? online,
  ) async {
    try {
      if (online != null) {
        final saved = await ref
            .read(onlineReadingProgressRepositoryProvider)
            .getProgress(
              sourceUuid: online.source.uuid,
              workKey: online.detailUrl,
            );
        if (saved != null) {
          return ReflowBookLocator.fromSaved(
            locatorJson: saved.locatorJson,
            fallbackChapter: saved.chapterIndex,
          ).readSeconds;
        }
        return 0;
      }
      final saved = await ref
          .read(readingProgressRepositoryProvider)
          .getProgress(entry.item.uuid);
      if (saved != null) {
        return ReflowBookLocator.fromSaved(
          locatorJson: saved.locatorJson,
          fallbackChapter: saved.pageIndex,
        ).readSeconds;
      }
    } catch (_) {}
    return 0;
  }

  double _computeOverallProgress(
    ReflowBookHandle book,
    int chapterIndex,
    double intraRatio,
  ) {
    final weights = book.chapterWeights;
    final totalChapters = book.chapterCount;
    if (totalChapters <= 0) return 0.0;
    if (weights.length == totalChapters) {
      var total = 0;
      var before = 0;
      for (var i = 0; i < weights.length; i++) {
        final w = weights[i] > 0 ? weights[i] : 1;
        total += w;
        if (i < chapterIndex) before += w;
      }
      if (total > 0) {
        final curWeight =
            (chapterIndex >= 0 && chapterIndex < weights.length && weights[chapterIndex] > 0)
                ? weights[chapterIndex]
                : 1;
        return ((before + curWeight * intraRatio) / total).clamp(0.0, 1.0);
      }
    }
    return ((chapterIndex + intraRatio) / totalChapters).clamp(0.0, 1.0);
  }

  Future<void> _persistBookProgress({
    required MediaItemWithProgress entry,
    required OnlineWorkDetail? online,
    required ReflowBookHandle book,
    required SpeechAnchor anchor,
    required int chunkIndex,
    required int chunkCount,
    required String chapterTitle,
  }) async {
    if (!ref.mounted || book.chapterCount <= 0) return;
    final intraRatio = chunkCount <= 1
        ? 0.0
        : (chunkIndex / (chunkCount - 1)).clamp(0.0, 1.0);
    final overallRatio = _computeOverallProgress(
      book,
      anchor.chapter,
      intraRatio,
    );
    final locatorStr = ReflowBookLocator(
      chapterIndex: anchor.chapter,
      blockIndex: anchor.block,
      charOffset: anchor.offset,
      readSeconds: _baseReadSeconds,
    ).toJsonString(readSecondsOverride: _baseReadSeconds);

    try {
      if (online != null) {
        if (online.chapters.isEmpty) return;
        final idx = anchor.chapter.clamp(0, online.chapters.length - 1);
        final ch = online.chapters[idx];
        await ref
            .read(onlineReadingProgressRepositoryProvider)
            .saveProgress(
              sourceUuid: online.source.uuid,
              workKey: online.detailUrl,
              mediaType: MediaType.book,
              workTitle: online.title,
              coverUrl: online.coverUrl,
              author: online.author,
              chapterKey: ch.url,
              chapterTitle: ch.title.isNotEmpty ? ch.title : chapterTitle,
              chapterIndex: idx,
              pageIndex: 0,
              totalPages: online.chapters.length,
              scrollFraction: intraRatio,
              progressRatio: overallRatio,
              locatorJson: locatorStr,
            );
        return;
      }
      await ref
          .read(readingProgressRepositoryProvider)
          .saveProgress(
            mediaItemUuid: entry.item.uuid,
            pageIndex: anchor.chapter,
            totalPages: book.chapterCount,
            scrollFraction: intraRatio,
            progressRatio: overallRatio,
            locatorJson: locatorStr,
          );
    } catch (_) {
      // Ignore synthetic/unregistered media item rows so playback never fails.
    }
  }

  Future<void> toggle() => state.playing ? pause() : play();
  Future<void> setRate(double rate) async {
    final clamped = rate.clamp(0.75, 2.0);
    if (state.rate == clamped) return;
    _rateTouched = true;
    _profile = _profile.copyWith(rate: clamped);
    state = state.update(rate: clamped, error: state.error);
    unawaited(
      ref
          .read(speechStoreProvider)
          .savePlaybackPrefs(rate: clamped)
          .catchError((_) {}),
    );
    await _audio(() async {
      await _player?.setRate(clamped);
    });
  }

  Future<void> setVolume(double volume) async {
    final clamped = volume.clamp(0.0, 100.0);
    if (state.volume == clamped) return;
    _volumeTouched = true;
    _profile = _profile.copyWith(volume: clamped);
    state = state.update(volume: clamped, error: state.error);
    unawaited(
      ref
          .read(speechStoreProvider)
          .savePlaybackPrefs(volume: clamped)
          .catchError((_) {}),
    );
    await _audio(() async {
      await _player?.setVolume(clamped);
    });
  }

  void setSleep(int minutes) {
    _timer?.cancel();
    state = state.update(sleep: minutes, error: state.error);
    if (minutes > 0) {
      _timer = Timer(Duration(minutes: minutes), () => unawaited(stop()));
    }
    if (minutes != -1 && _ready && state.chunk != null) {
      unawaited(_prefetch(state.chunk!, _index, _token));
    }
  }

  Future<void> stop() async {
    _invalidate();
    _timer?.cancel();
    _chunks = [];
    _switchingBook = false;
    final book = _book;
    _book = null;
    state = TtsPlaybackState(rate: state.rate, volume: state.volume);
    await Future.wait([_quiet(), if (book != null) book.close()]);
  }
}
