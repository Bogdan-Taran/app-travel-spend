import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../domain/models.dart';
import 'forms.dart';
import 'view_model.dart';
import 'widgets.dart';
import 'preferences.dart';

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
    final state = ref.watch(ledgerProvider);
    final icons = state.iconTheme == 'filled'
        ? [
            Icons.home,
            Icons.account_balance_wallet,
            Icons.bar_chart,
            Icons.people,
          ]
        : tabIcons;
    final trip = state.ledger.find(tripId),
        width = MediaQuery.sizeOf(context).width,
        index = tabs.indexOf(tab);
    final selected = index < 0 ? 0 : index;
    void go(int i) => context.go('/trips/$tripId/${tabs[i]}');
    final rail = width >= 600
        ? NavigationRail(
            extended: width >= 1024,
            minWidth: 88,
            minExtendedWidth: 224,
            backgroundColor: Theme.of(context).colorScheme.surface,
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
                  icon: Icon(icons[i]),
                  label: Text(localized(context, tabNames[i])),
                ),
            ],
          )
        : null;
    return Scaffold(
      floatingActionButton: tab == 'expenses'
          ? FloatingActionButton(
              onPressed: () => context.push('/trips/$tripId/expense/new'),
              tooltip: localized(context, 'Добавить расход'),
              backgroundColor: AppColors.brand,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add),
            )
          : null,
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
                    icon: Icon(icons[i]),
                    label: localized(context, tabNames[i]),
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
      return const Center(child: UiText('Путешествие не найдено'));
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
            tripId: trip.id,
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
          const UiText(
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
  String? currency, selectedExpense;
  Set<String> categories = {}, participants = {}, checked = {};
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
                  ('${e.text('note')} ${rowsOf(e, 'items').map((i) => '${i['comment']} ${i['note']}').join(' ')}')
                      .toLowerCase()
                      .contains(search.toLowerCase()) &&
                  (categories.isEmpty ||
                      categories.contains(e.text('category_id'))) &&
                  (currency == null || currency == e.text('currency')) &&
                  (participants.isEmpty ||
                      e.participants.any(participants.contains)) &&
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
        ActionButton(
          'Добавить расход',
          icon: Icons.add,
          onPressed: () async {
            context.push('/trips/${trip.id}/expense/new');
          },
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiText('Итого за период'),
                Text(
                  money(
                    sumExpenses(expenses),
                    trip.text('base_currency', 'RUB'),
                  ),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                if (s.ledger.of('participant', tripId: trip.id).isNotEmpty)
                  UiText(
                    'На одного участника: ${money((sumExpenses(expenses) / Decimal.fromInt(s.ledger.of('participant', tripId: trip.id).length)).toDecimal(scaleOnInfinitePrecision: 6), trip.text('base_currency', 'RUB'))}',
                  ),
                if (expenses.any((e) => e.converted == null))
                  const UiText('Итог неполный: ожидается курс'),
                if (checked.isNotEmpty)
                  UiText(
                    'Выбрано ${checked.length}: ${money(sumExpenses(expenses.where((e) => checked.contains(e.id))), trip.text('base_currency', 'RUB'))}',
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.calendar_today_outlined),
          label: Text(
            range == null
                ? 'Выбрать один день'
                : dateLabel(isoDate(range!.start)),
          ),
          onPressed: () async {
            final day = await showDatePicker(
              context: context,
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
              initialDate: range?.start ?? DateTime.now(),
            );
            if (day != null) {
              setState(() {
                range = DateTimeRange(start: day, end: day);
                checked.clear();
              });
            }
          },
        ),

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
        if (categories.isNotEmpty ||
            currency != null ||
            participants.isNotEmpty ||
            range != null)
          Wrap(
            spacing: 8,
            children: [
              InputChip(
                label: const UiText('Сбросить фильтры'),
                onDeleted: () => setState(() {
                  categories.clear();
                  currency = null;
                  participants.clear();
                  range = null;
                  checked.clear();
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
          Row(
            children: [
              if (range != null && isoDate(range!.start) == isoDate(range!.end))
                Checkbox(
                  value: checked.contains(expenses[i].id),
                  onChanged: (v) => setState(
                    () => v == true
                        ? checked.add(expenses[i].id)
                        : checked.remove(expenses[i].id),
                  ),
                ),
              Expanded(
                child: ExpenseTile(
                  expense: expenses[i],
                  trip: trip,
                  ledger: s.ledger,
                  onTap: MediaQuery.sizeOf(context).width >= 1124
                      ? () => setState(() => selectedExpense = expenses[i].id)
                      : null,
                ),
              ),
            ],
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
                    const UiText(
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
    var c = {...categories}, p = {...participants};
    var cur = currency;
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
                  'Категории',
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final cat in ledger.of(
                        'category',
                        includeArchived: true,
                      ))
                        FilterChip(
                          label: Text(cat.name),
                          selected: c.contains(cat.id),
                          onSelected: (v) => update(
                            () => v ? c.add(cat.id) : c.remove(cat.id),
                          ),
                        ),
                    ],
                  ),
                ),
                FormFieldLabel(
                  'Валюта',
                  child: DropdownButtonFormField<String>(
                    initialValue: cur,
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: UiText('Все валюты'),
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
                  'Участники',
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final person in ledger.of(
                        'participant',
                        tripId: widget.tripId,
                        includeArchived: true,
                      ))
                        FilterChip(
                          label: Text(person.name),
                          selected: p.contains(person.id),
                          onSelected: (v) => update(
                            () => v ? p.add(person.id) : p.remove(person.id),
                          ),
                        ),
                    ],
                  ),
                ),
                ActionButton(
                  'Показать расходы',
                  onPressed: () async {
                    setState(() {
                      categories = c;
                      participants = p;
                      currency = cur;
                      range = r;
                      checked.clear();
                    });
                    Navigator.pop(ctx);
                  },
                ),
                ActionButton(
                  'Сбросить',
                  secondary: true,
                  onPressed: () async {
                    setState(() {
                      categories.clear();
                      participants.clear();
                      currency = null;
                      range = null;
                      checked.clear();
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
        body: Center(child: UiText('Расход не найден')),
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
          if (rowsOf(expense, 'items').isNotEmpty) ...[
            const Heading('Чек'),
            for (final item in rowsOf(expense, 'items'))
              MenuTile(
                item['comment'].toString(),
                icon: Icons.receipt_long_outlined,
                subtitle:
                    '${money(item['amount'], expense.text('currency'))} · ${List<String>.from(item['participant_ids'] ?? []).map((id) => s.ledger.find(id)?.name ?? id).join(', ')} ${item['note'] ?? ''}',
              ),
          ],
          if (expense.participants.isNotEmpty) ...[
            const Heading('Персональные доли'),
            for (final id in expense.participants)
              MenuTile(
                s.ledger.find(id)?.name ?? id,
                icon: Icons.person_outline,
                subtitle: expense.converted == null
                    ? 'Ожидает курса'
                    : money(
                        shareFor(expense, id),
                        trip.text('base_currency', 'RUB'),
                      ),
              ),
          ],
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
                  const UiText(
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
        const UiText(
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
        if (ledger
            .of('participant', tripId: trip.id, includeArchived: true)
            .isNotEmpty) ...[
          const Heading('Расходы на путешественника'),
          for (final p in ledger.of(
            'participant',
            tripId: trip.id,
            includeArchived: true,
          ))
            MenuTile(
              p.name,
              icon: Icons.person_outline,
              subtitle:
                  'Умный итог: ${money(expenses.where((e) => range == null || e.text('expense_date').compareTo(isoDate(range!.start)) >= 0 && e.text('expense_date').compareTo(isoDate(range!.end)) <= 0).fold<Decimal>(Decimal.zero, (sum, e) => sum + shareFor(e, p.id)), base)}',
            ),
          if (ledger.of('participant', tripId: trip.id).isNotEmpty)
            UiText(
              'Приблизительно: ${money((report.total / Decimal.fromInt(ledger.of('participant', tripId: trip.id).length)).toDecimal(scaleOnInfinitePrecision: 6), base)} на человека',
            ),
        ],
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'days', label: UiText('Дни')),
            ButtonSegment(value: 'weeks', label: UiText('Недели')),
            ButtonSegment(value: 'categories', label: UiText('Категории')),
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
            ActionChip(
              label: const UiText('Один день'),
              onPressed: () async {
                final day = await showDatePicker(
                  context: context,
                  initialDate: range?.start ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime.now(),
                );
                if (day != null) {
                  setState(() => range = DateTimeRange(start: day, end: day));
                }
              },
            ),
            if (range != null)
              ActionChip(
                label: const UiText('Сбросить'),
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
