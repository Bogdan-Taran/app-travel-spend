import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/theme.dart';
import '../domain/models.dart';
import '../data/local_store.dart';
import '../data/api_client.dart';
import 'view_model.dart';
import 'widgets.dart';
import 'preferences.dart';

class CategoriesPage extends ConsumerStatefulWidget {
  const CategoriesPage({super.key});
  @override
  ConsumerState<CategoriesPage> createState() => _CategoriesPageState();
}

class _CategoriesPageState extends ConsumerState<CategoriesPage> {
  String search = '';
  bool archive = false;
  @override
  Widget build(BuildContext context) {
    final cats = ref
        .watch(ledgerProvider)
        .ledger
        .of('category', includeArchived: archive)
        .where((c) => c.name.toLowerCase().contains(search.toLowerCase()));
    return AppPage(
      title: 'Категории расходов',
      body: PageBody(
        maxWidth: 720,
        children: [
          TextField(
            decoration: const InputDecoration(
              hintText: 'Найти категорию',
              suffixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => search = v),
          ),
          SwitchListTile(
            title: const UiText('Показывать архивные'),
            value: archive,
            onChanged: (v) => setState(() => archive = v),
          ),
          for (final c in cats)
            MenuTile(
              c.name,
              icon: categoryIcon(c.text('icon')),
              subtitle: c.archived
                  ? 'В архиве'
                  : 'Доступна во всех путешествиях',
              onTap: () => context.push('/category/${c.id}'),
            ),
          ActionButton(
            'Своя категория',
            icon: Icons.add,
            onPressed: () async {
              context.push('/category/new');
            },
          ),
        ],
      ),
    );
  }
}

class SettingsPage extends ConsumerWidget {
  final String? tripId;
  final String section;
  const SettingsPage({super.key, this.tripId, this.section = 'profile'});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider),
        model = ref.read(ledgerProvider.notifier),
        trip = tripId == null ? null : s.ledger.find(tripId!);
    if (trip != null) {
      return AppPage(
        title: 'Настройки поездки',
        body: PageBody(
          maxWidth: 720,
          children: [
            Heading(
              trip.name,
              subtitle:
                  '${dateLabel(trip.text('start_date'))} — ${dateLabel(trip.text('end_date'))}',
            ),
            MenuTile(
              'Обложка путешествия',
              icon: Icons.photo_outlined,
              onTap: () => context.push('/trips/${trip.id}/cover'),
            ),
            MenuTile(
              'Название, даты и часовой пояс',
              icon: Icons.edit_outlined,
              onTap: () => context.push('/trip/${trip.id}/edit'),
            ),
            MenuTile(
              'Основная валюта',
              icon: Icons.public,
              subtitle: trip.text('base_currency', 'RUB'),
              onTap: () => context.push('/trips/${trip.id}/base-currency'),
            ),
            MenuTile(
              'Обмены валют',
              icon: Icons.currency_exchange,
              onTap: () => context.push('/trips/${trip.id}/exchanges'),
            ),
            MenuTile(
              'Мои курсы обмена',
              icon: Icons.currency_exchange,
              onTap: () => context.push('/trips/${trip.id}/rates'),
            ),
            MenuTile(
              'Участники',
              icon: Icons.people_outline,
              onTap: () => context.go('/trips/${trip.id}/participants'),
            ),
            MenuTile(
              'Категории',
              icon: Icons.sell_outlined,
              onTap: () => context.push('/categories'),
            ),
            MenuTile(
              'Синхронизация',
              icon: Icons.sync,
              onTap: () => context.push('/sync'),
            ),
            MenuTile(
              'Профиль',
              icon: Icons.account_circle_outlined,
              onTap: () => context.push('/profile'),
            ),
          ],
        ),
      );
    }
    if (section == 'about') {
      return const AppPage(
        title: 'TravelSpend',
        body: PageBody(
          maxWidth: 600,
          children: [
            Heading(
              'Расходы без границ',
              subtitle: 'Личный помощник в каждом путешествии.',
            ),
            MenuTile('Версия', icon: Icons.info_outline, subtitle: '1.0.0'),
            Notice(
              'Справочные курсы предоставляет сервер TravelSpend. Ручные курсы доступны офлайн.',
              icon: Icons.public,
            ),
            UiText(
              'Путешествия · Расходы · Участники\nFlutter · Android · iOS · Web',
            ),
          ],
        ),
      );
    }
    if (section == 'app') {
      return AppPage(
        title: 'Настройки',
        body: PageBody(
          maxWidth: 600,
          children: [
            const PreferenceControls(),
            const MenuTile(
              'Размер текста',
              icon: Icons.text_fields,
              subtitle: 'Системный · поддержка увеличения',
            ),
            MenuTile(
              'Локальное хранилище',
              icon: Icons.storage_outlined,
              subtitle:
                  '${s.ledger.of('trip', includeArchived: true).length} путешествий · ${s.ledger.of('expense').length} расходов',
            ),
            const MenuTile(
              'Фоновая синхронизация',
              icon: Icons.sync,
              subtitle: 'При возвращении в приложение и восстановлении сети',
            ),
            const Notice(
              'Переключение экранов читает локальные данные. Несохранённая очередь не очищается.',
              icon: Icons.info_outline,
            ),
          ],
        ),
      );
    }
    return AppPage(
      title: 'Профиль',
      body: PageBody(
        maxWidth: 720,
        children: [
          Heading(
            s.owner == 'guest' ? 'Вы в гостевом режиме' : model.username,
            subtitle: s.owner == 'guest'
                ? 'Данные хранятся на этом устройстве'
                : 'Ваши путешествия доступны между устройствами',
          ),
          const SyncNotice(),
          if (s.owner == 'guest')
            ActionButton(
              'Войти и синхронизировать',
              onPressed: () async {
                context.push('/login');
              },
            ),
          MenuTile(
            'Основная валюта профиля',
            icon: Icons.public,
            subtitle: s.profileCurrency,
            onTap: () async {
              final code = await chooseCurrency(
                context,
                selected: s.profileCurrency,
              );
              if (code == null) return;
              try {
                await model.setProfileCurrency(code);
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context)
                      .showSnackBar(SnackBar(content: Text(e.toString())));
                }
              }
            },
          ),
          MenuTile(
            'Категории расходов',
            icon: Icons.sell_outlined,
            onTap: () => context.push('/categories'),
          ),
          MenuTile(
            'Настройки приложения',
            icon: Icons.settings_outlined,
            onTap: () => context.push('/app-settings'),
          ),
          MenuTile(
            'Синхронизация',
            icon: Icons.sync,
            onTap: () => context.push('/sync'),
          ),
          if (s.owner != 'guest')
            MenuTile(
              'Перенести гостевые данные',
              icon: Icons.cloud_upload_outlined,
              onTap: () => context.push('/import'),
            ),
          MenuTile(
            'О приложении',
            icon: Icons.info_outline,
            onTap: () => context.push('/about'),
          ),
          if (s.owner != 'guest')
            ActionButton(
              'Выйти из аккаунта',
              secondary: true,
              onPressed: () async {
                if (await confirmAction(
                  context,
                  'Выйти из аккаунта?',
                  s.ledger.operations.isEmpty
                      ? 'Данные аккаунта останутся в локальной базе.'
                      : 'Есть неотправленные изменения. Они сохранятся и будут отправлены после входа в этот же аккаунт.',
                  'Выйти',
                )) {
                  await ref.read(ledgerProvider.notifier).logout();
                  if (context.mounted) context.go('/welcome');
                }
              },
            ),
        ],
      ),
    );
  }
}

class SyncPage extends ConsumerWidget {
  const SyncPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    return AppPage(
      title: 'Синхронизация',
      body: PageBody(
        maxWidth: 720,
        children: [
          const SyncNotice(),
          Heading('Ожидают отправки: ${s.ledger.operations.length}'),
          if (s.syncing)
            const Padding(
              padding: EdgeInsets.only(bottom: 20),
              child: LinearProgressIndicator(),
            ),
          for (final op in s.ledger.operations)
            MenuTile(
              s.ledger.find(op['id'])?.name.isNotEmpty == true
                  ? s.ledger.find(op['id'])!.name
                  : s.ledger.find(op['id'])?.text('note', 'Изменение') ??
                        'Изменение',
              icon: op['status'] == 'pending'
                  ? Icons.schedule
                  : Icons.warning_amber_rounded,
              subtitle: op['status'] == 'pending'
                  ? 'Сохранено на устройстве'
                  : op['status'] == 'conflict'
                  ? 'Конфликт изменений'
                  : 'Не удалось отправить · требуется исправление',
              onTap: op['status'] == 'pending'
                  ? null
                  : () => context.push('/conflict/${op['seq']}'),
            ),
          if (s.ledger.operations.isEmpty)
            const EmptyState(
              icon: Icons.cloud_done_outlined,
              title: 'Всё сохранено',
              description: 'Неотправленных изменений нет',
            ),
          ActionButton(
            s.syncing ? 'Синхронизируем…' : 'Синхронизировать',
            onPressed: s.syncing
                ? null
                : () async {
                    if (s.owner == 'guest') {
                      context.push('/login');
                      return;
                    }
                    await ref.read(ledgerProvider.notifier).sync();
                  },
          ),
          if (s.error?.contains('Сессия истекла') == true)
            ActionButton(
              'Войти снова',
              secondary: true,
              onPressed: () async {
                context.push('/login');
              },
            ),
          const Notice(
            'Вы можете продолжать пользоваться приложением. Изменения останутся в очереди до подтверждения сервером.',
            icon: Icons.info_outline,
          ),
        ],
      ),
    );
  }
}

class ConflictPage extends ConsumerStatefulWidget {
  final int seq;
  const ConflictPage({super.key, required this.seq});
  @override
  ConsumerState<ConflictPage> createState() => _ConflictPageState();
}

class _ConflictPageState extends ConsumerState<ConflictPage> {
  final amount = TextEditingController(),
      note = TextEditingController(),
      name = TextEditingController();
  bool initialized = false;
  @override
  void dispose() {
    amount.dispose();
    note.dispose();
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider);
    final rows = s.ledger.operations.where((o) => o['seq'] == widget.seq);
    if (rows.isEmpty) {
      return const AppPage(
        title: 'Изменения',
        body: Center(child: UiText('Изменение уже обработано')),
      );
    }
    final row = rows.first,
        op = decode(row['operation'] as String),
        data = Map<String, dynamic>.from(op['data'] as Map),
        error = row['error'] == null
            ? <String, dynamic>{}
            : decode(row['error'] as String);
    final server = error['server'] is Map
        ? Map<String, dynamic>.from(error['server'] as Map)
        : null;
    final local = s.ledger.find(row['id']);
    if (!initialized) {
      initialized = true;
      amount.text = local?.text('amount') ?? '';
      note.text = local?.text('note') ?? '';
      name.text = local?.name ?? '';
    }
    Widget version(String title, Json d) => Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 8),
            Text(
              d['amount'] != null
                  ? money(d['amount'], d['currency'] ?? 'RUB')
                  : d['name']?.toString() ?? 'Изменение',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text(d['note']?.toString() ?? d['first_name']?.toString() ?? ''),
          ],
        ),
      ),
    );
    return AppPage(
      title: 'Проверим изменения',
      body: PageBody(
        maxWidth: 600,
        children: [
          Notice(
            server != null
                ? 'Эта запись изменена на другом устройстве. Выберите актуальный вариант.'
                : error['message']?.toString() ??
                      'Проверьте поля и зависимости записи.',
            warning: true,
          ),
          version('На этом устройстве', local?.data ?? data),
          const SizedBox(height: 12),
          if (server != null) version('На сервере', server),
          const SizedBox(height: 20),
          if (row['entity'] == 'expense') ...[
            FormFieldLabel(
              'Сумма',
              child: TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ),
            FormFieldLabel(
              'Заметка',
              child: TextField(controller: note, maxLines: 3),
            ),
          ] else if (row['entity'] == 'category')
            FormFieldLabel(
              'Название категории',
              child: TextField(controller: name),
            ),
          ActionButton(
            'Оставить мой вариант',
            onPressed: () async {
              Json edited = {...data};
              if (row['entity'] == 'expense') {
                edited['amount'] = positiveDecimal(amount.text).toString();
                edited['note'] = note.text.trim();
              }
              if (row['entity'] == 'category') {
                if (name.text.trim().isEmpty) {
                  throw const AppFailure('Введите название');
                }
                edited['name'] = name.text.trim();
              }
              await ref
                  .read(ledgerProvider.notifier)
                  .resolve(row, true, edited: edited);
              if (context.mounted) context.pop();
            },
          ),
          ActionButton(
            server == null
                ? 'Отменить эту локальную операцию'
                : 'Использовать серверный вариант',
            secondary: true,
            onPressed: () async {
              if (await confirmAction(
                context,
                'Принять серверный вариант?',
                'Локальная правка этой операции будет отменена. Другие записи сохранятся.',
                'Принять',
              )) {
                await ref.read(ledgerProvider.notifier).resolve(row, false);
                if (context.mounted) context.pop();
              }
            },
          ),
        ],
      ),
    );
  }
}

class ImportPage extends ConsumerWidget {
  const ImportPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPage(
      title: 'Сохранить в аккаунте',
      body: FutureBuilder<LedgerSnapshot>(
        future: ref.read(ledgerProvider.notifier).guestLedger(),
        builder: (ctx, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final ledger = snapshot.data!;
          return PageBody(
            maxWidth: 600,
            children: [
              Heading(
                'Возьмём поездки с собой',
                subtitle:
                    'На устройстве ${ledger.of('trip', includeArchived: true).length} путешествий и ${ledger.of('expense').length} расходов. Добавим их к вашему аккаунту, сохранив облачные данные.',
              ),
              for (final trip in ledger.of('trip', includeArchived: true))
                MenuTile(
                  trip.name,
                  icon: Icons.near_me_outlined,
                  subtitle:
                      '${ledger.of('expense', tripId: trip.id).length} расходов',
                ),
              const Notice(
                'Локальные записи останутся на устройстве. Совпадающие названия категорий будут связаны с категориями аккаунта.',
                icon: Icons.info_outline,
              ),
              ActionButton(
                'Перенести в аккаунт',
                onPressed: () async {
                  if (ref.read(ledgerProvider).owner == 'guest') {
                    context.push('/login');
                    return;
                  }
                  await ref.read(ledgerProvider.notifier).importGuest();
                  if (context.mounted) context.go('/sync');
                },
              ),
              ActionButton(
                'Позже',
                secondary: true,
                onPressed: () async {
                  context.pop();
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

class RatesPage extends ConsumerStatefulWidget {
  final String tripId;
  const RatesPage({super.key, required this.tripId});
  @override
  ConsumerState<RatesPage> createState() => _RatesPageState();
}

class _RatesPageState extends ConsumerState<RatesPage> {
  String currency = 'THB';
  bool manual = true;
  final rate = TextEditingController();
  Json? quote;
  @override
  void dispose() {
    rate.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider), trip = s.ledger.find(widget.tripId);
    if (trip == null) return const SizedBox();
    final base = trip.text('base_currency', 'RUB');
    final preferences = s.ledger
        .of('exchange_preference', tripId: trip.id)
        .where((r) => r.text('currency') == currency)
        .toList();
    final pref = preferences.isEmpty ? null : preferences.first;
    return AppPage(
      title: 'Курсы обмена',
      body: PageBody(
        maxWidth: 600,
        children: [
          const Notice(
            'Ваш курс используется для новых расходов выбранной пары. История не меняется.',
            icon: Icons.info_outline,
          ),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: UiText('Автоматический')),
              ButtonSegment(value: true, label: UiText('Мой курс')),
            ],
            selected: {manual},
            onSelectionChanged: (v) => setState(() => manual = v.first),
          ),
          const SizedBox(height: 24),
          FormFieldLabel(
            'Валюта оплаты',
            child: OutlinedButton(
              onPressed: () async {
                final c = await chooseCurrency(context, selected: currency);
                if (c != null) {
                  setState(() {
                    currency = c;
                    quote = null;
                    rate.clear();
                  });
                }
              },
              child: Text('$currency · ${currencyNames[currency] ?? currency}'),
            ),
          ),
          FormFieldLabel(
            'Основная валюта',
            child: InputDecorator(
              decoration: const InputDecoration(),
              child: Text('$base · ${currencyNames[base] ?? base}'),
            ),
          ),
          if (manual) ...[
            FormFieldLabel(
              '1 $currency в $base',
              child: TextField(
                controller: rate,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  hintText: pref?.text('rate') ?? 'Например, 2,50',
                ),
              ),
            ),
            ActionButton(
              'Сохранить курс',
              onPressed: () async {
                if (currency == base) {
                  throw const AppFailure('Выберите другую валюту оплаты');
                }
                await ref
                    .read(ledgerProvider.notifier)
                    .save(
                      'exchange_preference',
                      {
                        'currency': currency,
                        'mode': 'manual',
                        'rate': positiveRate(rate.text).toString(),
                      },
                      id: pref?.id,
                      tripId: trip.id,
                    );
                if (context.mounted) context.pop();
              },
            ),
          ] else ...[
            if (quote != null)
              Heading(
                '1 $currency = ${quote!['rate']} $base',
                subtitle: '${quote!['source']} · ${quote!['rate_date']}',
              ),
            ActionButton(
              'Обновить курс',
              secondary: true,
              onPressed: () async {
                final q = await ref
                    .read(ledgerProvider.notifier)
                    .quote(currency, base, isoDate(DateTime.now()));
                if (mounted) setState(() => quote = q);
              },
            ),
            ActionButton(
              'Использовать автоматический',
              onPressed: () async {
                await ref
                    .read(ledgerProvider.notifier)
                    .save(
                      'exchange_preference',
                      {'currency': currency, 'mode': 'auto'},
                      id: pref?.id,
                      tripId: trip.id,
                    );
                if (context.mounted) context.pop();
              },
            ),
          ],
        ],
      ),
    );
  }
}

class BaseCurrencyPage extends ConsumerStatefulWidget {
  final String tripId;
  const BaseCurrencyPage({super.key, required this.tripId});
  @override
  ConsumerState<BaseCurrencyPage> createState() => _BaseCurrencyPageState();
}

class _BaseCurrencyPageState extends ConsumerState<BaseCurrencyPage> {
  String currency = 'USD';
  bool allowAuto = false;
  Json? preview;
  @override
  Widget build(BuildContext context) {
    final s = ref.watch(ledgerProvider), trip = s.ledger.find(widget.tripId);
    if (trip == null) return const SizedBox();
    return AppPage(
      title: 'Основная валюта',
      body: PageBody(
        maxWidth: 600,
        children: [
          const Heading('В чём удобнее считать?'),
          FormFieldLabel(
            'Текущая валюта',
            child: InputDecorator(
              decoration: const InputDecoration(),
              child: Text(trip.text('base_currency', 'RUB')),
            ),
          ),
          FormFieldLabel(
            'Новая валюта',
            child: OutlinedButton(
              onPressed: () async {
                final c = await chooseCurrency(context, selected: currency);
                if (c != null) {
                  setState(() {
                    currency = c;
                    preview = null;
                  });
                }
              },
              child: Text('$currency · ${currencyNames[currency] ?? currency}'),
            ),
          ),
          const Notice(
            'История пересчитается по датам расходов. Исходные суммы и валюты сохранятся. Нужны интернет и отправленная очередь.',
            warning: true,
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const UiText(
              'Разрешить автоматический пересчёт ручных курсов',
            ),
            subtitle: const UiText(
              'Новый курс заменит ручной в истории этой поездки',
            ),
            value: allowAuto,
            onChanged: (v) => setState(() {
              allowAuto = v;
              preview = null;
            }),
          ),
          if (preview == null)
            ActionButton(
              'Предварительный расчёт',
              onPressed: () async {
                final p = await ref
                    .read(ledgerProvider.notifier)
                    .previewCurrency(trip.id, currency, allowAuto);
                if (mounted) setState(() => preview = p);
              },
            )
          else ...[
            Heading('Новый итог: ${money(preview!['total'], currency)}'),
            ActionButton(
              'Подтвердить смену валюты',
              onPressed: () async {
                await ref
                    .read(ledgerProvider.notifier)
                    .commitCurrency(trip.id, preview!['preview_id']);
                if (context.mounted) context.pop();
              },
            ),
            ActionButton(
              'Оставить ${trip.text('base_currency')}',
              secondary: true,
              onPressed: () async {
                context.pop();
              },
            ),
          ],
        ],
      ),
    );
  }
}
