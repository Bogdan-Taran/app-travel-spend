import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:decimal/decimal.dart';

import '../domain/models.dart';
import 'forms.dart';
import 'view_model.dart';
import 'widgets.dart';

class ExchangePage extends ConsumerWidget {
  final String tripId;
  const ExchangePage({super.key, required this.tripId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ledger = ref.watch(ledgerProvider).ledger, trip = ledger.find(tripId);
    if (trip == null) return const SizedBox();
    return AppPage(
      title: 'Обмены валют',
      body: PageBody(
        maxWidth: 720,
        children: [
          const Notice('Обмены не входят в расходы путешествия.'),
          ActionButton(
            'Новый обмен',
            icon: Icons.add,
            onPressed: () async {
              await showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ExchangeEditor(trip: trip),
              );
            },
          ),
          for (final exchange in ledger.of('exchange', tripId: tripId))
            MenuTile(
              '${exchange.text('from_amount')} ${exchange.text('from_currency')} → ${exchange.text('to_amount')} ${exchange.text('to_currency')}',
              icon: Icons.currency_exchange,
              subtitle:
                  '${dateLabel(exchange.text('exchange_date'))} · Остаток ${exchangeRemaining(ledger, exchange)} ${exchange.text('to_currency')}',
              onTap: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => ExchangeEditor(trip: trip, exchange: exchange),
              ),
            ),
        ],
      ),
    );
  }
}

Decimal exchangeRemaining(
  LedgerSnapshot ledger,
  TravelRecord exchange, {
  String? exclude,
}) {
  var used = Decimal.zero;
  for (final expense in ledger.of(
    'expense',
    tripId: exchange.text('trip_id'),
  )) {
    if (expense.id == exclude) continue;
    for (final part in rowsOf(expense, 'exchange_parts')) {
      if (part['exchange_id'] == exchange.id) {
        used += Decimal.parse(part['amount'].toString());
      }
    }
  }
  return (Decimal.tryParse(exchange.text('to_amount')) ?? Decimal.zero) - used;
}

class ExchangeEditor extends ConsumerStatefulWidget {
  final TravelRecord trip;
  final TravelRecord? exchange;
  const ExchangeEditor({super.key, required this.trip, this.exchange});
  @override
  ConsumerState<ExchangeEditor> createState() => _ExchangeEditorState();
}

class _ExchangeEditorState extends ConsumerState<ExchangeEditor> {
  late String from, to;
  late DateTime date;
  late TextEditingController spent, received, baseRate, note;
  @override
  void initState() {
    super.initState();
    final e = widget.exchange;
    from = e?.text('from_currency') ?? widget.trip.text('base_currency', 'RUB');
    to = e?.text('to_currency') ?? 'THB';
    date = e == null
        ? tripToday(widget.trip)
        : DateTime.parse(e.text('exchange_date'));
    spent = TextEditingController(text: e?.text('from_amount'));
    received = TextEditingController(text: e?.text('to_amount'));
    baseRate = TextEditingController(text: e?.text('base_rate'));
    note = TextEditingController(text: e?.text('note'));
  }

  @override
  void dispose() {
    for (final c in [spent, received, baseRate, note]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        24,
        24,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(
            widget.exchange == null ? 'Новый обмен' : 'Редактировать обмен',
          ),
          OutlinedButton(
            onPressed: () async {
              final day = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime(2000),
                lastDate: tripToday(widget.trip),
              );
              if (day != null) setState(() => date = day);
            },
            child: Text(dateLabel(isoDate(date))),
          ),
          FormFieldLabel(
            'Отдаю',
            child: OutlinedButton(
              onPressed: () async {
                final v = await chooseCurrency(context, selected: from);
                if (v != null) setState(() => from = v);
              },
              child: Text(from),
            ),
          ),
          TextField(
            controller: spent,
            maxLength: 19,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Отдано'),
          ),
          FormFieldLabel(
            'Получаю',
            child: OutlinedButton(
              onPressed: () async {
                final v = await chooseCurrency(context, selected: to);
                if (v != null) setState(() => to = v);
              },
              child: Text(to),
            ),
          ),
          TextField(
            controller: received,
            maxLength: 19,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Получено'),
          ),
          if (from != widget.trip.text('base_currency'))
            TextField(
              controller: baseRate,
              maxLength: 31,
              decoration: InputDecoration(
                labelText: '1 $from в ${widget.trip.text('base_currency')}',
              ),
            ),
          TextField(
            controller: note,
            maxLength: 2000,
            decoration: const InputDecoration(labelText: 'Комментарий'),
          ),
          ActionButton(
            'Сохранить обмен',
            onPressed: () async {
              if (from == to) {
                throw const FormatException('Выберите разные валюты');
              }
              final a = positiveDecimal(spent.text),
                  b = positiveDecimal(received.text);
              if (a.scale > currencyPrecision(from) ||
                  b.scale > currencyPrecision(to)) {
                throw const FormatException('Проверьте точность валют');
              }
              await ref
                  .read(ledgerProvider.notifier)
                  .save(
                    'exchange',
                    {
                      'exchange_date': isoDate(date),
                      'from_currency': from,
                      'to_currency': to,
                      'from_amount': a.toString(),
                      'to_amount': b.toString(),
                      if (baseRate.text.trim().isNotEmpty &&
                          from != widget.trip.text('base_currency'))
                        'base_rate': positiveRate(baseRate.text).toString(),
                      'note': note.text.trim(),
                    },
                    tripId: widget.trip.id,
                    id: widget.exchange?.id,
                  );
              if (context.mounted) Navigator.pop(context);
            },
          ),
          if (widget.exchange != null)
            ActionButton(
              'Архивировать',
              secondary: true,
              onPressed: () async {
                await ref
                    .read(ledgerProvider.notifier)
                    .save(
                      'exchange',
                      {'archived': true},
                      tripId: widget.trip.id,
                      id: widget.exchange!.id,
                    );
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
    ),
  );
}
