import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../domain/models.dart';
import 'forms.dart';
import 'view_model.dart';
import 'widgets.dart';

const tabs = ['overview', 'expenses', 'analytics', 'participants'];
const tabNames = ['Обзор', 'Расходы', 'Аналитика', 'Участники'];
const tabIcons = [
  Icons.home_outlined,
  Icons.account_balance_wallet_outlined,
  Icons.bar_chart_outlined,
  Icons.people_outline,
];

class TripShell extends ConsumerWidget {
  final String tripId, tab;
  final Widget child;
  const TripShell({
    super.key,
    required this.tripId,
    required this.tab,
    required this.child,
  });
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(ledgerProvider).ledger.find(tripId),
        width = MediaQuery.sizeOf(context).width,
        index = tabs.indexOf(tab);
    final selected = index < 0 ? 0 : index;
    void go(int i) => context.go('/trips/$tripId/${tabs[i]}');
    final rail = width >= 600
        ? NavigationRail(
            extended: width >= 1024,
            minWidth: 88,
            minExtendedWidth: 224,
            backgroundColor: Colors.white,
            selectedIndex: selected,
            onDestinationSelected: go,
            leading: Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 24),
              child: IconButton(
                tooltip: 'Мои путешествия',
                icon: const Icon(
                  Icons.near_me_outlined,
                  color: AppColors.brand,
                ),
                onPressed: () => context.go('/trips'),
              ),
            ),
            trailing: Expanded(
              child: Align(
                alignment: Alignment.bottomCenter,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: IconButton(
                    tooltip: 'Профиль',
                    icon: const Icon(Icons.account_circle_outlined),
                    onPressed: () => context.push('/profile'),
                  ),
                ),
              ),
            ),
            destinations: [
              for (var i = 0; i < tabs.length; i++)
                NavigationRailDestination(
                  icon: Icon(tabIcons[i]),
                  label: Text(tabNames[i]),
                ),
            ],
          )
        : null;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Мои путешествия',
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/trips'),
        ),
        title: Text(
          trip?.name ?? 'Путешествие',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Синхронизация',
            icon: const Icon(Icons.sync),
            onPressed: () => context.push('/sync'),
          ),
          IconButton(
            tooltip: 'Настройки поездки',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/trips/$tripId/settings'),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Row(
          children: [
            ?rail,
            Expanded(child: child),
          ],
        ),
      ),
      bottomNavigationBar: width < 600
          ? NavigationBar(
              height: 80 + (MediaQuery.textScalerOf(context).scale(1) - 1) * 32,
              selectedIndex: selected,
              onDestinationSelected: go,
              destinations: [
                for (var i = 0; i < tabs.length; i++)
                  NavigationDestination(
                    icon: Icon(tabIcons[i]),
                    label: tabNames[i],
                  ),
              ],
            )
          : null,
    );
  }
}

ExpenseReport tripReport(
  TravelRecord trip,
  List<TravelRecord> expenses, {
  DateTime? from,
  DateTime? to,
}) {
  var start = DateTime.parse(trip.text('start_date')),
      end = DateTime.parse(trip.text('end_date'));
  final today = DateTime.parse(isoDate(tripToday(trip)));
  for (final e in expenses) {
    final d = DateTime.parse(e.text('expense_date'));
    if (d.isBefore(start)) start = d;
    if (d.isAfter(end)) end = d;
  }
  if (end.isAfter(today)) end = today;
  return ExpenseReport.calculate(
    expenses,
    start: from ?? start,
    end: to ?? end,
  );
}

class TotalCard extends StatelessWidget {
  final ExpenseReport report;
  final String currency;
  final String? subtitle;
  const TotalCard({
    super.key,
    required this.report,
    required this.currency,
    this.subtitle,
  });
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(22),
    decoration: BoxDecoration(
      color: AppColors.ink,
      borderRadius: BorderRadius.circular(22),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          report.pending > 0
              ? 'Известная часть расходов'
              : 'Расходы за путешествие',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
        const SizedBox(height: 8),
        Text(
          money(report.total, currency),
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          subtitle ?? 'Среднее за день ${money(report.average, currency)}',
          style: const TextStyle(fontSize: 12, color: Colors.white70),
        ),
      ],
    ),
  );
}

class TripOverview extends ConsumerWidget {
  final String tripId;
  const TripOverview({super.key, required this.tripId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider), trip = s.ledger.find(tripId);
    if (trip == null) {
      return const Center(child: Text('Путешествие не найдено'));
    }
    final expenses = s.ledger.of('expense', tripId: tripId),
        today = isoDate(tripToday(trip)),
        todays = expenses
            .where((e) => e.text('expense_date') == today)
            .toList(),
        people = s.ledger.of('participant', tripId: tripId);
    final report = tripReport(trip, expenses);
    return PageBody(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Tropical(
            minHeight: 210,
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Brand(),
                  const SizedBox(height: 24),
                  Text(
                    trip.name,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  Text(
                    '${dateLabel(trip.text('start_date'))} — ${dateLabel(trip.text('end_date'))}',
                    style: const TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        TotalCard(
          report: report,
          currency: trip.text('base_currency', 'RUB'),
          subtitle:
              'Сегодня ${money(todays.fold<Decimal>(Decimal.zero, (v, e) => v + (e.converted ?? Decimal.zero)), trip.text('base_currency', 'RUB'))}',
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            Chip(
              label: Text(
                countLabel(
                  people.length,
                  'участник',
                  'участника',
                  'участников',
                ),
              ),
            ),
            Chip(
              label: Text(
                countLabel(expenses.length, 'расход', 'расхода', 'расходов'),
              ),
            ),
          ],
        ),
        const SyncNotice(),
        if (report.provisional > 0)
          Notice(
            'Итог предварительный: ${report.provisional} расходов по неподтверждённому курсу',
            warning: true,
          ),
        if (report.pending > 0)
          Notice(
            'Итог неполный: ${report.pending} расходов ожидают курса',
            warning: true,
          ),
        const Heading('Сегодня'),
        if (todays.isEmpty)
          const Text(
            'Сегодня пока без расходов',
            style: TextStyle(color: AppColors.muted),
          ),
        for (final e in todays)
          ExpenseTile(expense: e, trip: trip, ledger: s.ledger),
        const SizedBox(height: 24),
        ActionButton(
          'Добавить расход',
          icon: Icons.add,
          onPressed: () async {
            context.push('/trips/$tripId/expense/new');
          },
        ),
        MenuTile(
          'Все расходы',
          icon: Icons.account_balance_wallet_outlined,
          subtitle: 'Поиск и фильтры по покупкам',
          onTap: () => context.go('/trips/$tripId/expenses'),
        ),
      ],
    );
  }
}

class ExpenseTile extends StatelessWidget {
  final TravelRecord expense, trip;
  final LedgerSnapshot ledger;
  final VoidCallback? onTap;
  const ExpenseTile({
    super.key,
    required this.expense,
    required this.trip,
    required this.ledger,
    this.onTap,
  });
  @override
  Widget build(BuildContext context) {
    final category = ledger.find(expense.text('category_id'));
    final names = expense.participants
        .map((id) => ledger.find(id)?.text('first_name') ?? '')
        .where((n) => n.isNotEmpty)
        .join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap:
              onTap ??
              () => context.push('/trips/${trip.id}/expense/${expense.id}'),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                    color: AppColors.blush,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    categoryIcon(category?.text('icon') ?? ''),
                    color: recordColor(category),
                    size: 22,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        expense.text('note').isEmpty
                            ? category?.name ?? 'Расход'
                            : expense.text('note'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${category?.name ?? 'Категория'}${names.isEmpty ? '' : ' · $names'}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 130),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(expense.text('amount'), expense.text('currency')),
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        expense.converted == null
                            ? 'Ожидает курса'
                            : money(
                                expense.converted!,
                                trip.text('base_currency', 'RUB'),
                              ),
                        style: TextStyle(
                          fontSize: 12,
                          color: expense.converted == null
                              ? AppColors.warning
                              : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ExpensesPage extends ConsumerStatefulWidget {
  final String tripId;
  const ExpensesPage({super.key, required this.tripId});
  @override
  ConsumerState<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends ConsumerState<ExpensesPage> {
  String search = '';
  String? category, currency, participant, selectedExpense;
  DateTimeRange? range;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider), trip = s.ledger.find(widget.tripId);
    if (trip == null) return const SizedBox();
    final expenses =
        s.ledger
            .of('expense', tripId: trip.id)
            .where(
              (e) =>
                  e.text('note').toLowerCase().contains(search.toLowerCase()) &&
                  (category == null || category == e.text('category_id')) &&
                  (currency == null || currency == e.text('currency')) &&
                  (participant == null ||
                      e.participants.contains(participant)) &&
                  (range == null ||
                      e.text('expense_date').compareTo(isoDate(range!.start)) >=
                              0 &&
                          e
                                  .text('expense_date')
                                  .compareTo(isoDate(range!.end)) <=
                              0),
            )
            .toList()
          ..sort(
            (a, b) => b.text('expense_date').compareTo(a.text('expense_date')),
          );
    final list = PageBody(
      children: [
        const Heading('Расходы'),
        Row(
          children: [
            Expanded(
              child: TextField(
                decoration: const InputDecoration(
                  hintText: 'Поиск по заметке',
                  suffixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => search = v),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: 'Фильтры',
              onPressed: () => filters(context, s.ledger),
              icon: const Icon(Icons.filter_list),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (category != null ||
            currency != null ||
            participant != null ||
            range != null)
          Wrap(
            spacing: 8,
            children: [
              InputChip(
                label: const Text('Сбросить фильтры'),
                onDeleted: () => setState(() {
                  category = null;
                  currency = null;
                  participant = null;
                  range = null;
                }),
              ),
            ],
          ),
        const SyncNotice(),
        if (expenses.isEmpty)
          EmptyState(
            icon: search.isEmpty
                ? Icons.account_balance_wallet_outlined
                : Icons.search,
            title: search.isEmpty ? 'Пока без расходов' : 'Ничего не найдено',
            description: search.isEmpty
                ? 'Добавьте первую покупку.\nДаже без интернета.'
                : 'Измените поиск или сбросьте фильтры.',
          ),
        for (var i = 0; i < expenses.length; i++) ...[
          if (i == 0 ||
              expenses[i - 1].text('expense_date') !=
                  expenses[i].text('expense_date'))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                dateLabel(expenses[i].text('expense_date')),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ExpenseTile(
            expense: expenses[i],
            trip: trip,
            ledger: s.ledger,
            onTap: MediaQuery.sizeOf(context).width >= 1124
                ? () => setState(() => selectedExpense = expenses[i].id)
                : null,
          ),
        ],
        const SizedBox(height: 16),
        ActionButton(
          'Добавить расход',
          icon: Icons.add,
          onPressed: () async {
            context.push('/trips/${trip.id}/expense/new');
          },
        ),
      ],
    );
    return LayoutBuilder(
      builder: (ctx, box) {
        if (box.maxWidth < 900) return list;
        final selected =
            expenses.where((e) => e.id == selectedExpense).firstOrNull ??
            expenses.firstOrNull;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 2, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: PageBody(
                children: [
                  const Heading('Детали расхода'),
                  if (selected == null)
                    const Text(
                      'Выберите расход в списке',
                      style: TextStyle(color: AppColors.muted),
                    )
                  else ...[
                    Text(
                      money(selected.text('amount'), selected.text('currency')),
                      style: Theme.of(ctx).textTheme.headlineMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      selected.converted == null
                          ? 'Ожидает курса'
                          : money(
                              selected.converted!,
                              trip.text('base_currency', 'RUB'),
                            ),
                    ),
                    const SizedBox(height: 24),
                    MenuTile(
                      s.ledger.find(selected.text('category_id'))?.name ??
                          'Категория',
                      icon: Icons.sell_outlined,
                    ),
                    MenuTile(
                      dateLabel(selected.text('expense_date')),
                      icon: Icons.calendar_today_outlined,
                    ),
                    const Heading('Участники'),
                    Wrap(
                      spacing: 8,
                      children: [
                        for (final id in selected.participants)
                          Chip(
                            label: Text(s.ledger.find(id)?.name ?? 'Участник'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(selected.text('note')),
                    const SizedBox(height: 24),
                    ActionButton(
                      'Изменить расход',
                      onPressed: () async {
                        context.push(
                          '/trips/${trip.id}/expense/${selected.id}/edit',
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> filters(BuildContext context, LedgerSnapshot ledger) async {
    var c = category, p = participant, cur = currency;
    var r = range;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, update) => SafeArea(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              24,
              0,
              24,
              24 + MediaQuery.viewInsetsOf(ctx).bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Heading('Фильтры расходов'),
                FormFieldLabel(
                  'Период',
                  child: OutlinedButton(
                    onPressed: () async {
                      final value = await showDateRangePicker(
                        context: ctx,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                        initialDateRange: r,
                      );
                      if (value != null) update(() => r = value);
                    },
                    child: Text(
                      r == null
                          ? 'Вся поездка'
                          : '${dateLabel(isoDate(r!.start))} — ${dateLabel(isoDate(r!.end))}',
                    ),
                  ),
                ),
                FormFieldLabel(
                  'Категория',
                  child: DropdownButtonFormField<String>(
                    initialValue: c,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Все категории'),
                      ),
                      for (final cat in ledger.of(
                        'category',
                        includeArchived: true,
                      ))
                        DropdownMenuItem(value: cat.id, child: Text(cat.name)),
                    ],
                    onChanged: (v) => update(() => c = v),
                  ),
                ),
                FormFieldLabel(
                  'Валюта',
                  child: DropdownButtonFormField<String>(
                    initialValue: cur,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Все валюты'),
                      ),
                      for (final code
                          in ledger
                              .of('expense', tripId: widget.tripId)
                              .map((e) => e.text('currency'))
                              .toSet())
                        DropdownMenuItem(value: code, child: Text(code)),
                    ],
                    onChanged: (v) => update(() => cur = v),
                  ),
                ),
                FormFieldLabel(
                  'Участник',
                  child: DropdownButtonFormField<String>(
                    initialValue: p,
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text('Все участники'),
                      ),
                      for (final person in ledger.of(
                        'participant',
                        tripId: widget.tripId,
                        includeArchived: true,
                      ))
                        DropdownMenuItem(
                          value: person.id,
                          child: Text(person.name),
                        ),
                    ],
                    onChanged: (v) => update(() => p = v),
                  ),
                ),
                ActionButton(
                  'Показать расходы',
                  onPressed: () async {
                    setState(() {
                      category = c;
                      participant = p;
                      currency = cur;
                      range = r;
                    });
                    Navigator.pop(ctx);
                  },
                ),
                ActionButton(
                  'Сбросить',
                  secondary: true,
                  onPressed: () async {
                    setState(() {
                      category = null;
                      participant = null;
                      currency = null;
                      range = null;
                    });
                    Navigator.pop(ctx);
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class ExpenseDetail extends ConsumerWidget {
  final String tripId, id;
  const ExpenseDetail({super.key, required this.tripId, required this.id});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider),
        expense = s.ledger.find(id),
        trip = s.ledger.find(tripId);
    if (expense == null || trip == null) {
      return const AppPage(
        title: 'Детали расхода',
        body: Center(child: Text('Расход не найден')),
      );
    }
    final category = s.ledger.find(expense.text('category_id'));
    return AppPage(
      title: 'Детали расхода',
      body: PageBody(
        maxWidth: 600,
        children: [
          Text(trip.name, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 24),
          Text(
            money(expense.text('amount'), expense.text('currency')),
            style: Theme.of(context).textTheme.displaySmall,
          ),
          const SizedBox(height: 12),
          Text(
            expense.converted == null
                ? 'Для полного итога нужен курс'
                : money(expense.converted!, trip.text('base_currency', 'RUB')),
            style: const TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 24),
          const SyncNotice(),
          MenuTile(
            category?.name ?? 'Категория',
            icon: categoryIcon(category?.text('icon') ?? ''),
            subtitle: 'Категория',
          ),
          MenuTile(
            dateLabel(expense.text('expense_date')),
            icon: Icons.calendar_today_outlined,
            subtitle: 'Дата учёта',
          ),
          const Heading('Участники'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final person in expense.participants)
                Chip(label: Text(s.ledger.find(person)?.name ?? 'Участник')),
            ],
          ),
          const SizedBox(height: 24),
          if (expense.text('rate').isNotEmpty)
            MenuTile(
              '1 ${expense.text('currency')} = ${expense.text('rate')} ${trip.text('base_currency', 'RUB')}',
              icon: Icons.public,
              subtitle: expense.text('rate_mode') == 'manual'
                  ? 'Мой курс · зафиксирован'
                  : 'Автоматический курс',
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Заметка',
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    expense.text('note').isEmpty
                        ? 'Без заметки'
                        : expense.text('note'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          ActionButton(
            'Изменить расход',
            onPressed: () async {
              context.push('/trips/$tripId/expense/$id/edit');
            },
          ),
          ActionButton(
            'Удалить расход',
            secondary: true,
            onPressed: () async {
              if (await confirmAction(
                context,
                'Удалить расход?',
                'Расход исчезнет из отчётов после удаления.',
                'Удалить расход',
              )) {
                await ref
                    .read(ledgerProvider.notifier)
                    .save('expense', {}, id: id, tripId: tripId, delete: true);
                if (context.mounted) context.go('/trips/$tripId/expenses');
              }
            },
          ),
        ],
      ),
    );
  }
}

class ParticipantsPage extends ConsumerWidget {
  final String tripId;
  const ParticipantsPage({super.key, required this.tripId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider),
        people = s.ledger.of('participant', tripId: tripId),
        expenses = s.ledger.of('expense', tripId: tripId);
    return PageBody(
      children: [
        Heading(
          'Участники путешествия',
          subtitle: 'Отмечайте, к кому относится каждая покупка.',
        ),
        for (final p in people)
          MenuTile(
            p.name,
            icon: Icons.person_outline,
            subtitle:
                'Связанных расходов: ${expenses.where((e) => e.participants.contains(p.id)).length}',
            onTap: () => context.push('/trips/$tripId/participant/${p.id}'),
          ),
        if (people.isEmpty)
          const EmptyState(
            icon: Icons.people_outline,
            title: 'Кто едет с вами?',
            description: 'Добавьте участников по имени и фамилии',
          ),
        ActionButton(
          'Добавить участника',
          icon: Icons.add,
          onPressed: () async {
            context.push('/trips/$tripId/participant/new');
          },
        ),
        const Notice(
          'Для участников не нужны аккаунты. Доступ к поездке остаётся только у вас.',
          icon: Icons.info_outline,
        ),
        const Heading('Связанные расходы'),
        const Text(
          'Суммы относятся к полным покупкам. Доли и долги не рассчитываются.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 16),
        for (final p in people)
          MenuTile(
            p.name,
            icon: Icons.bar_chart_outlined,
            subtitle: money(
              expenses
                  .where((e) => e.participants.contains(p.id))
                  .fold<Decimal>(
                    Decimal.zero,
                    (v, e) => v + (e.converted ?? Decimal.zero),
                  ),
              s.ledger.find(tripId)?.text('base_currency', 'RUB') ?? 'RUB',
            ),
          ),
      ],
    );
  }
}

class AnalyticsPage extends ConsumerStatefulWidget {
  final String tripId;
  const AnalyticsPage({super.key, required this.tripId});
  @override
  ConsumerState<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends ConsumerState<AnalyticsPage> {
  String mode = 'days';
  DateTimeRange? range;
  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider).ledger,
        trip = ledger.find(widget.tripId);
    if (trip == null) return const SizedBox();
    final expenses = ledger.of('expense', tripId: trip.id),
        report = tripReport(trip, expenses, from: range?.start, to: range?.end),
        base = trip.text('base_currency', 'RUB');
    final buckets = mode == 'categories'
        ? report.categories
        : mode == 'weeks'
        ? report.weeks
        : report.days;
    final entries = buckets.entries.toList()
      ..sort(
        (a, b) => mode == 'categories'
            ? b.value.compareTo(a.value)
            : a.key.compareTo(b.key),
      );
    final maximum = entries.fold(
      Decimal.one,
      (v, e) => e.value > v ? e.value : v,
    );
    return PageBody(
      children: [
        const Heading('Аналитика'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'days', label: Text('Дни')),
            ButtonSegment(value: 'weeks', label: Text('Недели')),
            ButtonSegment(value: 'categories', label: Text('Категории')),
          ],
          selected: {mode},
          onSelectionChanged: (v) => setState(() => mode = v.first),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          children: [
            ActionChip(
              label: Text(range == null ? 'Вся поездка' : 'Выбранный период'),
              onPressed: () async {
                final value = await showDateRangePicker(
                  context: context,
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                  initialDateRange: range,
                );
                if (value != null) setState(() => range = value);
              },
            ),
            if (range != null)
              ActionChip(
                label: const Text('Сбросить'),
                onPressed: () => setState(() => range = null),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (report.provisional > 0)
          Notice(
            'Итог предварительный: ${report.provisional} расходов по неподтверждённому курсу',
            warning: true,
          ),
        if (report.pending > 0)
          Notice(
            'Итог неполный: ${report.pending} расходов ожидают курса',
            warning: true,
          ),
        TotalCard(report: report, currency: base),
        const SizedBox(height: 24),
        Heading(
          mode == 'categories'
              ? 'Структура расходов'
              : mode == 'weeks'
              ? 'По неделям'
              : 'Расходы по дням',
        ),
        if (expenses.isEmpty)
          EmptyState(
            icon: Icons.bar_chart_outlined,
            title: 'Здесь появится аналитика',
            description:
                'Добавьте расходы, и мы покажем\nструктуру вашего путешествия.',
            action: ActionButton(
              'Добавить расход',
              onPressed: () async {
                context.push('/trips/${trip.id}/expense/new');
              },
            ),
          ),
        if (entries.isNotEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  for (final e in entries) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            mode == 'categories'
                                ? ledger.find(e.key)?.name ?? 'Категория'
                                : dateLabel(e.key),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          money(e.value, base),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      label:
                          '${mode == 'categories' ? ledger.find(e.key)?.name : e.key}: ${money(e.value, base)}',
                      child: LinearProgressIndicator(
                        value: (e.value / maximum).toDouble(),
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(8),
                        backgroundColor: AppColors.blush,
                      ),
                    ),
                    const SizedBox(height: 20),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 16),
        if (report.days.isNotEmpty)
          MenuTile(
            'Самый затратный день',
            icon: Icons.bar_chart_outlined,
            subtitle: () {
              final d = report.days.entries.reduce(
                (a, b) => a.value > b.value ? a : b,
              );
              return '${dateLabel(d.key)} · ${money(d.value, base)}';
            }(),
          ),
        for (final e in expenses.where((e) => e.converted == null))
          MenuTile(
            '${money(e.text('amount'), e.text('currency'))} без пересчёта',
            icon: Icons.public,
            subtitle: e.text('note'),
            onTap: () => context.push('/trips/${trip.id}/expense/${e.id}/edit'),
          ),
      ],
    );
  }
}
