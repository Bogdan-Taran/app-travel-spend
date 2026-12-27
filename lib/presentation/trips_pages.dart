import 'package:flutter/material.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import 'view_model.dart';
import 'widgets.dart';
import 'preferences.dart';

class TripsPage extends ConsumerStatefulWidget {
  const TripsPage({super.key});
  @override
  ConsumerState<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends ConsumerState<TripsPage> {
  bool archived = false;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final trips = s.ledger
        .of('trip', includeArchived: true)
        .where((t) => t.archived == archived)
        .toList();
    return Scaffold(
      body: SafeArea(
        top: false,
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Tropical(
                minHeight: 232,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Expanded(child: Brand()),
                            IconButton(
                              tooltip: 'Профиль',
                              onPressed: () => context.push('/profile'),
                              icon: const Icon(
                                Icons.account_circle_outlined,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                        const UiText(
                          'Мои путешествия',
                          style: TextStyle(
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                        const UiText(
                          'Все расходы в одном месте',
                          style: TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1120),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(
                              value: false,
                              label: UiText('Активные'),
                            ),
                            ButtonSegment(value: true, label: UiText('Архив')),
                          ],
                          selected: {archived},
                          onSelectionChanged: (v) =>
                              setState(() => archived = v.first),
                        ),
                        const SizedBox(height: 20),
                        const SyncNotice(),
                        if (!s.ready) const LinearProgressIndicator(),
                        if (s.owner != 'guest' && s.ledger.records.isNotEmpty)
                          MenuTile(
                            'Перенести гостевые путешествия',
                            icon: Icons.cloud_upload_outlined,
                            subtitle: 'Добавить локальные записи в аккаунт',
                            onTap: () => context.push('/import'),
                          ),
                        if (trips.isEmpty && s.ready)
                          EmptyState(
                            icon: Icons.near_me_outlined,
                            title: archived
                                ? 'В архиве пока пусто'
                                : 'Куда отправимся?',
                            description: archived
                                ? 'Завершённые поездки останутся здесь'
                                : 'Создайте путешествие, чтобы начать\nзаписывать расходы.',
                            action: archived
                                ? null
                                : ActionButton(
                                    'Новое путешествие',
                                    icon: Icons.add,
                                    onPressed: () async {
                                      context.push('/trip/new');
                                    },
                                  ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.all(24),
              sliver: SliverLayoutBuilder(
                builder: (ctx, box) {
                  final width = box.crossAxisExtent;
                  final count = width >= 1024
                      ? 3
                      : width >= 600
                      ? 2
                      : 1;
                  return SliverGrid(
                    delegate: SliverChildBuilderDelegate((ctx, i) {
                      final trip = trips[i];
                      final expenses = s.ledger.of('expense', tripId: trip.id);
                      final total = expenses.fold(
                        Decimal.zero,
                        (v, e) => v + (e.converted ?? Decimal.zero),
                      );
                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => context.go('/trips/${trip.id}/overview'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: Tropical(
                                  tripId: trip.id,
                                  child: const SizedBox.expand(),
                                ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      trip.name,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${dateLabel(trip.text('start_date'))} — ${dateLabel(trip.text('end_date'))}',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      money(
                                        total,
                                        trip.text('base_currency', 'RUB'),
                                      ),
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge,
                                    ),
                                    if (expenses.any(
                                      (e) => e.converted == null,
                                    ))
                                      const UiText(
                                        'Итог неполный · есть расходы без курса',
                                        style: TextStyle(
                                          color: AppColors.warning,
                                          fontSize: 12,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }, childCount: trips.length),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: count,
                      mainAxisExtent: 276,
                      crossAxisSpacing: 20,
                      mainAxisSpacing: 20,
                    ),
                  );
                },
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 80)),
          ],
        ),
      ),
      floatingActionButton: trips.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => context.push('/trip/new'),
              icon: const Icon(Icons.add),
              label: const UiText('Новое путешествие'),
            ),
    );
  }
}
