import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:decimal/decimal.dart';
import 'package:timezone/timezone.dart' as tz;

import '../core/theme.dart';
import '../domain/models.dart';
import 'view_model.dart';
import 'widgets.dart';

const zones = {
  'Asia/Bangkok': 'Бангкок · UTC+7',
  'Asia/Tomsk': 'Томск · UTC+7',
  'Europe/Moscow': 'Москва · UTC+3',
  'Europe/Paris': 'Париж',
  'Asia/Tokyo': 'Токио · UTC+9',
  'Asia/Dubai': 'Дубай · UTC+4',
  'Asia/Shanghai': 'Пекин · UTC+8',
  'America/New_York': 'Нью-Йорк',
  'UTC': 'UTC',
};
DateTime tripToday(TravelRecord trip) {
  try {
    return tz.TZDateTime.now(tz.getLocation(trip.text('timezone', 'UTC')));
  } catch (_) {
    return DateTime.now().toUtc();
  }
}

class TripForm extends ConsumerStatefulWidget {
  final String? id;
  const TripForm({super.key, this.id});
  @override
  ConsumerState<TripForm> createState() => _TripFormState();
}

class _TripFormState extends ConsumerState<TripForm> {
  final form = GlobalKey<FormState>(), name = TextEditingController();
  DateTime start = DateTime.now(),
      end = DateTime.now().add(const Duration(days: 7));
  String currency = 'RUB', zone = 'Asia/Bangkok';
  bool initialized = false;
  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final record = widget.id == null ? null : s.ledger.find(widget.id!);
    if (!initialized) {
      initialized = true;
      if (record != null) {
        name.text = record.name;
        start = DateTime.parse(record.text('start_date'));
        end = DateTime.parse(record.text('end_date'));
        currency = record.text('base_currency');
        zone = record.text('timezone');
      } else {
        currency = s.profileCurrency;
      }
    }
    return AppPage(
      title: record == null ? 'Новое путешествие' : 'Изменить путешествие',
      body: PageBody(
        maxWidth: 600,
        children: [
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormFieldLabel(
                  'Название',
                  child: TextFormField(
                    controller: name,
                    maxLength: 200,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(
                      hintText: 'Например, Тай и Филиппины',
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Назовите путешествие'
                        : null,
                  ),
                ),
                Row(
                  children: [
                    Expanded(
                      child: FormFieldLabel(
                        'Начало',
                        child: OutlinedButton(
                          onPressed: () async {
                            final value = await showDatePicker(
                              context: context,
                              initialDate: start,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (value != null) {
                              setState(() {
                                start = value;
                                if (end.isBefore(start)) end = start;
                              });
                            }
                          },
                          child: Text(dateLabel(isoDate(start))),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FormFieldLabel(
                        'Окончание',
                        child: OutlinedButton(
                          onPressed: () async {
                            final value = await showDatePicker(
                              context: context,
                              initialDate: end.isBefore(start) ? start : end,
                              firstDate: start,
                              lastDate: DateTime(2100),
                            );
                            if (value != null) setState(() => end = value);
                          },
                          child: Text(dateLabel(isoDate(end))),
                        ),
                      ),
                    ),
                  ],
                ),
                if (record == null)
                  FormFieldLabel(
                    'Основная валюта',
                    child: OutlinedButton(
                      onPressed: () async {
                        final value = await chooseCurrency(
                          context,
                          selected: currency,
                        );
                        if (value != null) setState(() => currency = value);
                      },
                      child: Text(
                        '$currency · ${currencyNames[currency] ?? currency}',
                      ),
                    ),
                  ),
                FormFieldLabel(
                  'Часовой пояс',
                  child: DropdownButtonFormField<String>(
                    initialValue: zone,
                    items: {...zones, if (!zones.containsKey(zone)) zone: zone}
                        .entries
                        .map(
                          (e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => zone = v!),
                  ),
                ),
                const Notice(
                  'После создания добавьте участников. Для них не нужны аккаунты.',
                  icon: Icons.info_outline,
                ),
                const SizedBox(height: 20),
                ActionButton(
                  record == null
                      ? 'Создать путешествие'
                      : 'Сохранить изменения',
                  onPressed: () async {
                    if (!form.currentState!.validate()) return;
                    final id = await ref.read(ledgerProvider.notifier).save(
                      'trip',
                      {
                        'name': name.text.trim(),
                        'start_date': isoDate(start),
                        'end_date': isoDate(end),
                        'timezone': zone,
                        if (record == null) 'base_currency': currency,
                      },
                      id: record?.id,
                    );
                    if (context.mounted) context.go('/trips/$id/overview');
                  },
                ),
                if (record != null) ...[
                  MenuTile(
                    'Основная валюта',
                    icon: Icons.public,
                    subtitle: '$currency · изменить с пересчётом',
                    onTap: () =>
                        context.push('/trips/${record.id}/base-currency'),
                  ),
                  ActionButton(
                    record.archived
                        ? 'Вернуть из архива'
                        : 'Архивировать путешествие',
                    secondary: true,
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        record.archived
                            ? 'Вернуть путешествие?'
                            : 'Завершить путешествие?',
                        'Все расходы и заметки сохранятся.',
                        record.archived ? 'Вернуть' : 'В архив',
                      )) {
                        await ref.read(ledgerProvider.notifier).save('trip', {
                          'archived': !record.archived,
                        }, id: record.id);
                        if (context.mounted) context.go('/trips');
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ExpenseForm extends ConsumerStatefulWidget {
  final String tripId;
  final String? id;
  const ExpenseForm({super.key, required this.tripId, this.id});
  @override
  ConsumerState<ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<ExpenseForm> {
  final form = GlobalKey<FormState>();
  final amount = TextEditingController(),
      rate = TextEditingController(),
      note = TextEditingController();
  String currency = 'RUB';
  String? category;
  DateTime date = DateTime.now();
  Set<String> participants = {};
  bool manual = false, initialized = false, dirty = false, loadingDraft = true;
  Json? quote;
  Timer? draftTimer;
  TravelRecord? original;
  @override
  void initState() {
    super.initState();
    Future.microtask(_initialize);
  }

  Future<void> _initialize() async {
    final model = ref.read(ledgerProvider.notifier),
        s = ref.read(ledgerProvider),
        trip = s.ledger.find(widget.tripId)!;
    original = widget.id == null ? null : s.ledger.find(widget.id!);
    final old = original;
    currency =
        old?.text('currency') ??
        await model.readPreference('last_currency:${trip.id}') ??
        trip.text('last_currency', trip.text('base_currency', 'RUB'));
    amount.text = old?.text('amount') ?? '';
    rate.text = old?.text('rate') ?? '';
    note.text = old?.text('note') ?? '';
    category = old?.text('category_id');
    date = old == null
        ? tripToday(trip)
        : DateTime.parse(old.text('expense_date'));
    participants =
        old?.participants.toSet() ??
        s.ledger.of('participant', tripId: trip.id).map((p) => p.id).toSet();
    manual = old?.text('rate_mode') == 'manual';
    if (old == null) {
      final prefs = s.ledger
          .of('exchange_preference', tripId: trip.id)
          .where((e) => e.text('currency') == currency);
      if (prefs.isNotEmpty) {
        manual = prefs.first.text('mode') == 'manual';
        rate.text = prefs.first.text('rate');
      }
    }
    final draft = await model.readPreference(
      'draft:${widget.tripId}:${widget.id ?? 'new'}',
    );
    if (draft != null) {
      final d = Map<String, dynamic>.from(jsonDecode(draft) as Map);
      amount.text = d['amount'];
      note.text = d['note'];
      rate.text = d['rate'];
      currency = d['currency'];
      category = d['category'];
      date = DateTime.parse(d['date']);
      participants = Set<String>.from(d['participants']);
      manual = d['manual'];
      dirty = true;
    }
    if (!manual && currency != trip.text('base_currency', 'RUB')) {
      final cached = await model.readPreference(
        'quote:$currency:${trip.text('base_currency', 'RUB')}:${isoDate(date)}',
      );
      if (cached != null) {
        final q = Map<String, dynamic>.from(jsonDecode(cached) as Map);
        if (DateTime.parse(q['expires_at']).isAfter(DateTime.now().toUtc())) {
          quote = q;
          rate.text = q['rate'];
        }
      }
    }
    if (mounted) {
      setState(() {
        initialized = true;
        loadingDraft = false;
      });
    }
  }

  void changed({bool clearQuote = false}) {
    dirty = true;
    if (clearQuote) quote = null;
    draftTimer?.cancel();
    draftTimer = Timer(const Duration(milliseconds: 350), () async {
      await ref
          .read(ledgerProvider.notifier)
          .writePreference(
            'draft:${widget.tripId}:${widget.id ?? 'new'}',
            jsonEncode({
              'amount': amount.text,
              'rate': rate.text,
              'note': note.text,
              'currency': currency,
              'category': category,
              'date': isoDate(date),
              'participants': participants.toList(),
              'manual': manual,
            }),
          );
    });
    setState(() {});
  }

  @override
  void dispose() {
    draftTimer?.cancel();
    amount.dispose();
    rate.dispose();
    note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider), trip = s.ledger.find(widget.tripId);
    if (trip == null) {
      return const AppPage(
        title: 'Путешествие',
        body: Center(child: Text('Путешествие не найдено')),
      );
    }
    if (loadingDraft) {
      return const AppPage(
        title: 'Расход',
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final categories = s.ledger
            .of('category', includeArchived: true)
            .where((r) => !r.archived || r.id == category)
            .toList(),
        people = s.ledger
            .of('participant', tripId: trip.id, includeArchived: true)
            .where((p) => !p.archived || participants.contains(p.id))
            .toList();
    final base = trip.text('base_currency', 'RUB');
    String? estimate;
    try {
      if (amount.text.isNotEmpty &&
          (currency == base || rate.text.isNotEmpty)) {
        estimate = money(
          convertedAmount(
            normalizeDecimal(amount.text),
            currency == base ? '1' : normalizeDecimal(rate.text),
            currencyPrecision(base),
          ),
          base,
        );
      }
    } catch (_) {}
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await confirmAction(
          context,
          'Выйти из формы?',
          'Черновик сохранён на этом устройстве.',
          'Выйти',
        )) {
          setState(() => dirty = false);
          if (mounted) this.context.pop();
        }
      },
      child: AppPage(
        title: widget.id == null ? 'Новый расход' : 'Изменить расход',
        body: PageBody(
          maxWidth: 600,
          children: [
            Text(trip.name, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 24),
            Form(
              key: form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: amount,
                          style: Theme.of(context).textTheme.displaySmall,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'[0-9.,]'),
                            ),
                          ],
                          decoration: const InputDecoration(
                            hintText: '0',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                          ),
                          onChanged: (_) => changed(),
                          validator: (v) {
                            try {
                              positiveDecimal(v!);
                              return null;
                            } catch (_) {
                              return 'Сумма должна быть больше нуля';
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      OutlinedButton(
                        onPressed: () async {
                          final value = await chooseCurrency(
                            context,
                            selected: currency,
                          );
                          if (value != null) {
                            currency = value;
                            rate.clear();
                            changed();
                          }
                        },
                        child: Text(currency),
                      ),
                    ],
                  ),
                  Text(
                    estimate == null
                        ? 'Итог будет дополнен после получения курса'
                        : '≈ $estimate',
                    style: TextStyle(
                      color: estimate == null
                          ? AppColors.warning
                          : AppColors.muted,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 24),
                  FormFieldLabel(
                    'Категория',
                    child: DropdownButtonFormField<String>(
                      initialValue: categories.any((c) => c.id == category)
                          ? category
                          : null,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        hintText: 'Выберите категорию',
                      ),
                      items: categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        category = v;
                        changed();
                      },
                      validator: (v) => v == null ? 'Выберите категорию' : null,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () async {
                        await context.push('/category/new');
                        if (mounted) setState(() {});
                      },
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Своя категория'),
                    ),
                  ),
                  FormFieldLabel(
                    'Дата',
                    child: OutlinedButton(
                      onPressed: () async {
                        final value = await showDatePicker(
                          context: context,
                          initialDate: date.isAfter(tripToday(trip))
                              ? tripToday(trip)
                              : date,
                          firstDate: DateTime(2000),
                          lastDate: DateTime.parse(isoDate(tripToday(trip))),
                        );
                        if (value != null) {
                          date = value;
                          changed(clearQuote: true);
                        }
                      },
                      child: Row(
                        children: [
                          Expanded(child: Text(dateLabel(isoDate(date)))),
                          const Icon(Icons.calendar_today_outlined, size: 20),
                        ],
                      ),
                    ),
                  ),
                  FormFieldLabel(
                    'Участники',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (people.isEmpty)
                          const Text(
                            'Пока нет участников. Их можно добавить в поездке.',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (people.isNotEmpty)
                              FilterChip(
                                label: const Text('Все'),
                                selected: people.every(
                                  (p) => participants.contains(p.id),
                                ),
                                onSelected: (_) {
                                  participants = people
                                      .map((p) => p.id)
                                      .toSet();
                                  changed();
                                },
                              ),
                            for (final p in people)
                              FilterChip(
                                label: Text(p.name),
                                selected: participants.contains(p.id),
                                labelStyle: TextStyle(
                                  color: participants.contains(p.id)
                                      ? Colors.white
                                      : AppColors.ink,
                                ),
                                checkmarkColor: Colors.white,
                                onSelected: (v) {
                                  v
                                      ? participants.add(p.id)
                                      : participants.remove(p.id);
                                  changed();
                                },
                              ),
                          ],
                        ),
                        if (people.isNotEmpty && participants.isEmpty)
                          const Text(
                            'Выберите хотя бы одного участника',
                            style: TextStyle(
                              color: AppColors.danger,
                              fontSize: 12,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (currency != base) ...[
                    FormFieldLabel(
                      'Курс',
                      child: SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Авто')),
                          ButtonSegment(value: true, label: Text('Мой курс')),
                        ],
                        selected: {manual},
                        onSelectionChanged: (v) {
                          manual = v.first;
                          changed();
                        },
                      ),
                    ),
                    if (manual)
                      FormFieldLabel(
                        '1 $currency в $base',
                        child: TextFormField(
                          controller: rate,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          onChanged: (_) => changed(),
                          validator: (v) {
                            try {
                              positiveRate(v!);
                              return null;
                            } catch (_) {
                              return 'Укажите положительный курс';
                            }
                          },
                        ),
                      )
                    else ...[
                      if (quote != null)
                        Notice(
                          '1 $currency = ${quote!['rate']} $base · ${quote!['source']} · ${quote!['rate_date']}',
                        ),
                      ActionButton(
                        'Загрузить автоматический курс',
                        secondary: true,
                        onPressed: () async {
                          final q = await ref
                              .read(ledgerProvider.notifier)
                              .quote(currency, base, isoDate(date));
                          if (mounted) {
                            setState(() {
                              quote = q;
                              rate.text = q['rate'];
                              dirty = true;
                            });
                          }
                        },
                      ),
                      if (quote == null)
                        const Notice(
                          'Без курса расход сохранится. В итогах будет показана известная часть суммы.',
                          warning: true,
                        ),
                    ],
                  ],
                  FormFieldLabel(
                    'Заметка',
                    child: TextFormField(
                      controller: note,
                      maxLength: 2000,
                      minLines: 2,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        hintText: 'Что купили, сколько билетов…',
                      ),
                      onChanged: (_) => changed(),
                    ),
                  ),
                  ActionButton(
                    widget.id == null
                        ? 'Сохранить расход'
                        : 'Сохранить изменения',
                    onPressed: () async {
                      if (!form.currentState!.validate() ||
                          people.isNotEmpty && participants.isEmpty) {
                        return;
                      }
                      if (isoDate(date).compareTo(isoDate(tripToday(trip))) >
                          0) {
                        throw const FormatException(
                          'Дата расхода не может быть в будущем',
                        );
                      }
                      final parsed = positiveDecimal(amount.text);
                      if (parsed.scale > currencyPrecision(currency)) {
                        throw FormatException(
                          'В валюте $currency допустимо знаков после запятой: ${currencyPrecision(currency)}',
                        );
                      }
                      final normalized = parsed.toString();
                      final sameFinancial =
                          original != null &&
                          normalized ==
                              Decimal.parse(original!.text('amount'))
                                  .toString() &&
                          currency == original!.text('currency') &&
                          isoDate(date) == original!.text('expense_date') &&
                          manual == (original!.text('rate_mode') == 'manual') &&
                          (!manual ||
                              normalizeDecimal(rate.text) ==
                                  normalizeDecimal(original!.text('rate')));
                      final hasQuote =
                          quote != null &&
                          DateTime.parse(quote!['expires_at'])
                              .isAfter(DateTime.now().toUtc());
                      final data = <String, dynamic>{
                        if (!sameFinancial) ...{
                          'amount': normalized,
                          'currency': currency,
                          'rate_mode': currency == base
                              ? 'pending'
                              : manual
                              ? 'manual'
                              : hasQuote
                              ? 'auto'
                              : 'pending',
                          if (currency != base && manual)
                            'rate': positiveRate(rate.text).toString(),
                          if (currency != base && !manual && hasQuote)
                            'quote_id': quote!['id'],
                        },
                        'category_id': category,
                        'expense_date': isoDate(date),
                        'note': note.text.trim(),
                        if (original == null ||
                            participants.length !=
                                original!.participants.length ||
                            !participants.containsAll(original!.participants))
                          'participant_ids': participants.toList(),
                      };
                      draftTimer?.cancel();
                      await ref
                          .read(ledgerProvider.notifier)
                          .save(
                            'expense',
                            data,
                            id: widget.id,
                            tripId: trip.id,
                          );
                      await ref
                          .read(ledgerProvider.notifier)
                          .removePreference(
                            'draft:${widget.tripId}:${widget.id ?? 'new'}',
                          );
                      if (mounted) {
                        setState(() => dirty = false);
                        this.context.go('/trips/${trip.id}/expenses');
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class EntityForm extends ConsumerStatefulWidget {
  final String entity;
  final String? tripId, id;
  const EntityForm({super.key, required this.entity, this.tripId, this.id});
  @override
  ConsumerState<EntityForm> createState() => _EntityFormState();
}

class _EntityFormState extends ConsumerState<EntityForm> {
  final form = GlobalKey<FormState>(),
      name = TextEditingController(),
      last = TextEditingController();
  String icon = 'tag', color = '#D6007D';
  bool initialized = false;
  @override
  void dispose() {
    name.dispose();
    last.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ledger = ref.watch(ledgerProvider).ledger,
        record = widget.id == null ? null : ledger.find(widget.id!);
    final participant = widget.entity == 'participant';
    if (!initialized) {
      initialized = true;
      name.text = participant
          ? record?.text('first_name') ?? ''
          : record?.name ?? '';
      last.text = record?.text('last_name') ?? '';
      icon = record?.text('icon', 'tag') ?? 'tag';
      color = record?.text('color', '#D6007D') ?? '#D6007D';
    }
    return AppPage(
      title: participant
          ? (record == null ? 'Новый участник' : 'Изменить участника')
          : (record == null ? 'Новая категория' : 'Изменить категорию'),
      body: PageBody(
        maxWidth: 600,
        children: [
          Heading(participant ? 'Кто едет с вами?' : 'Своя категория'),
          Form(
            key: form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FormFieldLabel(
                  participant ? 'Имя' : 'Название',
                  child: TextFormField(
                    controller: name,
                    maxLength: 100,
                    textCapitalization: TextCapitalization.words,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Обязательное поле';
                      }
                      if (!participant &&
                          ledger
                              .of('category', includeArchived: true)
                              .any(
                                (c) =>
                                    c.id != record?.id &&
                                    c.name.toLowerCase() ==
                                        v.trim().toLowerCase(),
                              )) {
                        return 'Такая категория уже есть';
                      }
                      return null;
                    },
                  ),
                ),
                if (participant)
                  FormFieldLabel(
                    'Фамилия',
                    child: TextFormField(
                      controller: last,
                      maxLength: 100,
                      textCapitalization: TextCapitalization.words,
                      validator: (v) => v == null || v.trim().isEmpty
                          ? 'Укажите фамилию'
                          : null,
                    ),
                  )
                else ...[
                  const Heading('Значок'),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final key in [
                        'plane',
                        'bed',
                        'food',
                        'car',
                        'activity',
                        'star',
                        'tag',
                        'globe',
                      ])
                        ChoiceChip(
                          label: Icon(
                            categoryIcon(key),
                            color: icon == key ? Colors.white : AppColors.ink,
                          ),
                          selected: icon == key,
                          onSelected: (_) => setState(() => icon = key),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  const Heading('Цвет'),
                  Wrap(
                    spacing: 12,
                    children: [
                      for (final c in [
                        '#D6007D',
                        '#087F78',
                        '#3B5FD5',
                        '#93520A',
                        '#142238',
                      ])
                        IconButton.filled(
                          tooltip: c,
                          style: IconButton.styleFrom(
                            backgroundColor: Color(
                              int.parse('FF${c.substring(1)}', radix: 16),
                            ),
                          ),
                          onPressed: () => setState(() => color = c),
                          icon: Icon(
                            color == c ? Icons.check : Icons.circle,
                            color: color == c
                                ? Colors.white
                                : Colors.transparent,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                ],
                Notice(
                  participant
                      ? 'Участники выбираются плашками в расходах. Приглашения и пароль не нужны.'
                      : 'Категория доступна во всех ваших путешествиях.',
                  icon: Icons.info_outline,
                ),
                ActionButton(
                  record == null
                      ? (participant
                            ? 'Добавить участника'
                            : 'Создать категорию')
                      : 'Сохранить',
                  onPressed: () async {
                    if (!form.currentState!.validate()) return;
                    await ref
                        .read(ledgerProvider.notifier)
                        .save(
                          widget.entity,
                          participant
                              ? {
                                  'first_name': name.text.trim(),
                                  'last_name': last.text.trim(),
                                }
                              : {
                                  'name': name.text.trim(),
                                  'icon': icon,
                                  'color': color,
                                },
                          id: record?.id,
                          tripId: widget.tripId,
                        );
                    if (context.mounted) context.pop();
                  },
                ),
                if (record != null)
                  ActionButton(
                    record.archived ? 'Вернуть из архива' : 'Архивировать',
                    secondary: true,
                    onPressed: () async {
                      if (await confirmAction(
                        context,
                        '${record.archived ? 'Вернуть' : 'Архивировать'} ${participant ? 'участника' : 'категорию'}?',
                        'История расходов сохранится.',
                        record.archived ? 'Вернуть' : 'Архивировать',
                      )) {
                        await ref
                            .read(ledgerProvider.notifier)
                            .save(
                              widget.entity,
                              {'archived': !record.archived},
                              id: record.id,
                              tripId: widget.tripId,
                            );
                        if (context.mounted) context.pop();
                      }
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
