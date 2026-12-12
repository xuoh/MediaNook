import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/online/source_health.dart';
import '../../../core/l10n/app_localizations.dart';
import '../../../domain/entities/online_source_entities.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import 'modern_ui.dart';

Future<OnlineRuleSource?> showSourceHealth(
  BuildContext context,
  List<OnlineRuleSource> sources,
) {
  final l = AppLocalizations.of(context);
  var order = 0;
  return showModernModalDialog<OnlineRuleSource>(
    context: context,
    builder: (ctx) => Consumer(
      builder: (_, ref, child) {
        final snapshot = ref.watch(sourceHealthProvider);
        final values = snapshot.asData?.value ?? const {};
        return StatefulBuilder(
          builder: (context, refresh) {
            final stats = {
              for (final s in sources)
                s.uuid: [
                  for (final kind in HealthEvent.values)
                    SourceHealth.from(values[healthKey(s.uuid, kind)]),
                ],
            };
            final sorted = [...sources];
            int rank(OnlineRuleSource s) {
              final results = stats[s.uuid]!;
              final rate = results[order == 2 ? 1 : 0].percent;
              return order == 0
                  ? results.first.latencyMs ?? 0x7fffffff
                  : 100 - (rate ?? -1);
            }

            sorted.sort((a, b) {
              final diff = rank(a).compareTo(rank(b));
              return diff == 0 ? a.name.compareTo(b.name) : diff;
            });
            String metric(String title, SourceHealth stats) =>
                '$title  ${stats.count == 0 ? "—" : "${stats.percent}% (${stats.hits}/${stats.count})"}';
            return ModernModalDialog(
              title: l.healthTitle,
              subtitle: l.healthNotes,
              icon: AppIcons.history,
              maxWidth: 680,
              content: SizedBox(
                height: 380,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ModernDropdownPill<int>(
                      value: order,
                      compact: true,
                      leadingIcon: AppIcons.sort,
                      options: [
                        ModernOption(value: 0, label: l.healthSpeed),
                        ModernOption(value: 1, label: l.healthRequests),
                        ModernOption(value: 2, label: l.healthPlayback),
                      ],
                      onChanged: (value) => refresh(() => order = value),
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: snapshot.isLoading
                          ? const Center(child: ProgressRing())
                          : ListView.separated(
                              itemCount: sorted.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 10),
                              itemBuilder: (_, i) {
                                final s = sorted[i];
                                final data = stats[s.uuid]!;
                                final ms = data.first.latencyMs;
                                return Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: context.palette.borderSubtle,
                                    ),
                                    borderRadius: AppRadii.mdAll,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${s.name} · ${ms == null ? "—" : "$ms ms"}',
                                              style: const TextStyle(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(height: 6),
                                            Wrap(
                                              runSpacing: 4,
                                              spacing: 16,
                                              children: [
                                                Text(
                                                  metric(
                                                    l.healthRequests,
                                                    data[0],
                                                  ),
                                                ),
                                                Text(
                                                  metric(
                                                    l.healthPlayback,
                                                    data[1],
                                                  ),
                                                ),
                                                Text(
                                                  metric(
                                                    l.healthProbe,
                                                    data[2],
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      ModernIconButton(
                                        icon: AppIcons.forward,
                                        tooltip: l.healthSelect,
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(s),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
              actions: [
                ModernPillButton(
                  label: l.close,
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            );
          },
        );
      },
    ),
  );
}
