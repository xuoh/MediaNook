part of 'video_player_page.dart';

typedef _Season = ({int number, String? name});
typedef _Slot = ({int index, _Season season, int number});

class _EpisodePanel extends StatefulWidget {
  const _EpisodePanel({
    required this.close,
    required this.playlist,
    required this.current,
    required this.autoplay,
    required this.fractions,
    required this.select,
    required this.position,
    required this.duration,
    required this.decoration,
  });
  final List<VideoPlaylistItem> playlist;
  final int current;
  final VoidCallback close;
  final Widget autoplay;
  final Future<Map<String, double>> fractions;
  final ValueChanged<int> select;
  final ValueNotifier<Duration> position, duration;
  final WidgetStateProperty<BoxDecoration> decoration;
  @override
  State<_EpisodePanel> createState() => _EpisodePanelState();
}

class _EpisodePanelState extends State<_EpisodePanel> {
  final _text = TextEditingController();
  final _list = ScrollController();
  final _tabs = ScrollController();
  late List<_Slot> _slots;
  late List<_Season> _seasons;
  late _Season _season;
  String _query = '';
  bool _grid = false;
  bool get _compact => _grid && _query.isEmpty;
  static const _height = 62.0;
  static const _cellHeight = 54.0;

  @override
  void initState() {
    super.initState();
    _index();
  }

  @override
  void didUpdateWidget(_EpisodePanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playlist != widget.playlist ||
        oldWidget.current != widget.current) {
      _index();
    }
  }

  void _index() {
    _slots = List.generate(widget.playlist.length, (index) {
      final item = widget.playlist[index];
      final parsed = parseSeasonAndEpisode(
        item.isOnline ? item.title : item.badge ?? item.title,
      );
      final name = item.seasonName?.trim();
      final season = (
        number: item.season ?? (parsed.isSpecial ? 0 : parsed.season ?? 1),
        name: name == null || name.isEmpty ? null : name,
      );
      return (
        index: index,
        season: season,
        number:
            item.episode ??
            parsed.episode ??
            (item.onlineChapter?.index ?? index) + 1,
      );
    });
    _seasons = _slots.map((e) => e.season).toSet().toList();
    _locate();
  }

  void _locate() {
    _season = _slots[widget.current].season;
    _query = '';
    _text.clear();
    final position = _slots
        .where((e) => e.season == _season)
        .toList()
        .indexWhere((e) => e.index == widget.current);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_list.hasClients) {
        final extent = _compact ? _cellHeight : _height;
        final row = _compact ? position ~/ 4 : position;
        _list.jumpTo(
          (row * extent - (_list.position.viewportDimension - extent) / 2)
              .clamp(0.0, _list.position.maxScrollExtent),
        );
      }
      if (_tabs.hasClients) {
        _tabs.jumpTo(
          (_seasons.indexOf(_season) * 100.0).clamp(
            0.0,
            _tabs.position.maxScrollExtent,
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _list.dispose();
    _tabs.dispose();
    super.dispose();
  }

  String _label(_Season season, AppLocalizations l) =>
      season.name ??
      (season.number == 0
          ? l.videoSpecialsTab
          : l.videoSeasonTab(season.number));

  void _search(String value) {
    setState(() => _query = value.trim().toLowerCase());
    if (_list.hasClients) _list.jumpTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final numeric = int.tryParse(_query);
    final playing = _slots[widget.current];
    final now = _seasons.length > 1
        ? '${_label(playing.season, l)} · ${playing.number.toString().padLeft(2, '0')}'
        : '${widget.current + 1} / ${widget.playlist.length}';
    final visible = _slots.where((slot) {
      if (_query.isEmpty) return slot.season == _season;
      final item = widget.playlist[slot.index];
      if (numeric != null) return slot.number == numeric;
      return '${item.badge ?? ''} ${item.title} ${_label(slot.season, l)}'
          .toLowerCase()
          .contains(_query);
    }).toList();
    return _FloatingSurface(
      key: const Key('vp_episode_panel'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: LayoutBuilder(
          builder: (context, box) {
            final tiny = box.maxHeight < 265;
            final accent = context.palette.accentOnDark;
            return Column(
              children: [
                Row(
                  children: [
                    Text(
                      l.vpEpisodePicker,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        now,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: accent,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    _CinemaIconBtn(
                      key: const Key('vp_episode_close'),
                      icon: AppIcons.close,
                      tooltip: l.close,
                      onPressed: widget.close,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextBox(
                        key: const Key('vp_episode_search'),
                        controller: _text,
                        placeholder: l.vpEpisodeSearch,
                        decoration: widget.decoration,
                        style: const TextStyle(color: Colors.white),
                        placeholderStyle: const TextStyle(
                          color: Color(0x99FFFFFF),
                        ),
                        prefix: const Padding(
                          padding: EdgeInsets.only(left: 8),
                          child: Icon(
                            AppIcons.search,
                            color: Color(0xCCFFFFFF),
                            size: 16,
                          ),
                        ),
                        suffix: _query.isEmpty
                            ? null
                            : _CinemaIconBtn(
                                icon: AppIcons.close,
                                tooltip: l.clear,
                                onPressed: () {
                                  _text.clear();
                                  _search('');
                                },
                                size: 26,
                                iconSize: 14,
                              ),
                        onChanged: _search,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (_query.isEmpty)
                      _CinemaIconBtn(
                        key: const Key('vp_episode_layout'),
                        icon: _grid ? AppIcons.list : AppIcons.grid,
                        tooltip: _grid
                            ? l.videoLayoutCardsTooltip
                            : l.videoLayoutCompactTooltip,
                        onPressed: () => setState(() {
                          _grid = !_grid;
                          if (_slots[widget.current].season == _season) {
                            _locate();
                          } else if (_list.hasClients) {
                            _list.jumpTo(0);
                          }
                        }),
                      ),
                    _CinemaIconBtn(
                      key: const Key('vp_episode_locate'),
                      icon: AppIcons.target,
                      tooltip: l.vpLocateCurrent,
                      onPressed: () => setState(_locate),
                    ),
                  ],
                ),
                if (_seasons.length > 1 && _query.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(
                      height: 32,
                      child: ListView.builder(
                        controller: _tabs,
                        scrollDirection: Axis.horizontal,
                        itemExtent: 100,
                        itemCount: _seasons.length,
                        itemBuilder: (context, index) {
                          final season = _seasons[index];
                          final active = season == _season;
                          return HoverButton(
                            onPressed: () {
                              setState(() => _season = season);
                              if (_list.hasClients) _list.jumpTo(0);
                            },
                            builder: (context, states) {
                              final highlighted =
                                  active ||
                                  states.contains(WidgetState.hovered) ||
                                  states.contains(WidgetState.focused);
                              return Container(
                                alignment: Alignment.center,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  border: Border(
                                    bottom: BorderSide(
                                      width: 2,
                                      color: active
                                          ? accent
                                          : Colors.transparent,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  _label(season, l),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: highlighted
                                        ? accent
                                        : const Color(0xC0FFFFFF),
                                    fontWeight: active
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                    fontSize: 13,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
                Expanded(
                  child: visible.isEmpty
                      ? Center(
                          child: Text(
                            l.vpNoEpisodeMatches,
                            style: const TextStyle(color: Color(0xBBFFFFFF)),
                          ),
                        )
                      : FutureBuilder<Map<String, double>>(
                          future: widget.fractions,
                          builder: (context, snapshot) {
                            Widget tile(BuildContext context, int index) {
                              final slot = visible[index];
                              final entry = widget.playlist[slot.index];
                              final current = slot.index == widget.current;
                              final key = entry.onlineChapter == null
                                  ? entry.chapterUuid
                                  : VideoEpisodeFractions.key(
                                      entry.onlineChapter!.url,
                                    );
                              final saved = snapshot.data?[key] ?? 0.0;
                              final previous = index > 0
                                  ? visible[index - 1]
                                  : null;
                              final gap =
                                  _query.isEmpty &&
                                      previous != null &&
                                      slot.season.number > 0 &&
                                      slot.season.name == null &&
                                      !entry.isOnline &&
                                      entry.episode != null &&
                                      slot.number > previous.number + 1
                                  ? l.vpMissingEpisodes(
                                      previous.number + 2 == slot.number
                                          ? '${slot.number - 1}'
                                          : '${previous.number + 1}–${slot.number - 1}',
                                    )
                                  : null;
                              Widget row(double fraction) => _EpisodeRow(
                                key: ValueKey('vp_episode_${slot.index}'),
                                selected: current,
                                compact: _compact,
                                number: slot.number,
                                title: entry.title,
                                subtitle:
                                    gap ??
                                    (_query.isNotEmpty
                                        ? _label(slot.season, l)
                                        : null),
                                warning: gap != null,
                                fraction: fraction,
                                onTap: () => widget.select(slot.index),
                              );
                              if (!current) return row(saved);
                              return AnimatedBuilder(
                                animation: Listenable.merge([
                                  widget.position,
                                  widget.duration,
                                ]),
                                builder: (context, _) {
                                  final ms =
                                      widget.duration.value.inMilliseconds;
                                  return row(
                                    ms > 0
                                        ? (widget
                                                      .position
                                                      .value
                                                      .inMilliseconds /
                                                  ms)
                                              .clamp(0.0, 1.0)
                                        : saved,
                                  );
                                },
                              );
                            }

                            if (_compact) {
                              return GridView.builder(
                                controller: _list,
                                itemCount: visible.length,
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 4,
                                      mainAxisExtent: _cellHeight,
                                      crossAxisSpacing: 5,
                                    ),
                                itemBuilder: tile,
                              );
                            }
                            return ListView.builder(
                              controller: _list,
                              itemCount: visible.length,
                              itemExtent: _height,
                              itemBuilder: tile,
                            );
                          },
                        ),
                ),
                if (!tiny) ...[
                  Container(height: 1, color: const Color(0x1FFFFFFF)),
                  const SizedBox(height: 6),
                  widget.autoplay,
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    super.key,
    required this.number,
    required this.compact,
    required this.selected,
    required this.title,
    required this.fraction,
    required this.onTap,
    required this.subtitle,
    required this.warning,
  });
  final int number;
  final bool compact, selected, warning;
  final String title;
  final String? subtitle;
  final double fraction;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final accent = context.palette.accentOnDark;
    final done = fraction >= .98;
    final status = selected
        ? l.vpPlayingNow
        : done
        ? l.vpSeen
        : fraction > 0
        ? '${(fraction * 100).round()}%'
        : '';
    final numberLabel = number.toString().padLeft(2, '0');
    final numberText = Text(
      numberLabel,
      maxLines: 1,
      style: TextStyle(
        fontFeatures: const [FontFeature.tabularFigures()],
        color: selected
            ? accent
            : done
            ? const Color(0xA8FFFFFF)
            : Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: compact ? 15 : 13,
      ),
    );
    final tip = [title, if (status.isNotEmpty) status, ?subtitle].join(' · ');
    return Tooltip(
      message: tip,
      child: Semantics(
        selected: selected,
        button: true,
        child: HoverButton(
          onPressed: onTap,
          builder: (context, states) {
            final hover =
                states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.focused);
            return AnimatedContainer(
              duration: AppDurations.fast,
              margin: const EdgeInsets.symmetric(vertical: 3),
              decoration: BoxDecoration(
                color: selected
                    ? accent.withValues(alpha: .14)
                    : hover
                    ? const Color(0x20FFFFFF)
                    : compact
                    ? const Color(0x0FFFFFFF)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: warning
                      ? const Color(0xFFFFC775)
                      : selected
                      ? accent.withValues(alpha: .55)
                      : Colors.transparent,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (compact) ...[
                    numberText,
                    if (selected || done)
                      Positioned(
                        right: 4,
                        top: 4,
                        child: Icon(
                          selected ? AppIcons.play : AppIcons.check,
                          color: accent,
                          size: 11,
                        ),
                      ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 32,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? accent.withValues(alpha: .14)
                                  : const Color(0x10FFFFFF),
                              borderRadius: AppRadii.smAll,
                            ),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: numberText,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: selected ? accent : Colors.white,
                                  ),
                                ),
                                if (subtitle != null)
                                  Text(
                                    subtitle!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: warning
                                          ? const Color(0xFFFFC775)
                                          : const Color(0xAAFFFFFF),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (status.isNotEmpty) ...[
                            const SizedBox(width: 6),
                            if (selected || done)
                              Icon(
                                selected ? AppIcons.play : AppIcons.check,
                                color: selected
                                    ? accent
                                    : const Color(0xBBFFFFFF),
                                size: 12,
                              ),
                            const SizedBox(width: 4),
                            Text(
                              status,
                              style: TextStyle(
                                fontSize: 11,
                                color: selected
                                    ? accent
                                    : const Color(0xBBFFFFFF),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  if (fraction > 0 && !done)
                    Positioned(
                      bottom: 3,
                      left: compact ? 7 : 56,
                      right: 8,
                      child: Container(
                        height: 2,
                        color: const Color(0x20FFFFFF),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: fraction,
                          child: ColoredBox(
                            color: accent,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
