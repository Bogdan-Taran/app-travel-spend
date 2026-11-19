import 'package:decimal/decimal.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../core/theme.dart';
import '../domain/models.dart';
import 'view_model.dart';

const currencyNames = {
  'RUB': 'Российский рубль',
  'USD': 'Доллар США',
  'EUR': 'Евро',
  'THB': 'Тайский бат',
  'GBP': 'Фунт стерлингов',
  'CNY': 'Китайский юань',
  'JPY': 'Японская иена',
  'VND': 'Вьетнамский донг',
  'IDR': 'Индонезийская рупия',
  'TRY': 'Турецкая лира',
  'AED': 'Дирхам ОАЭ',
  'GEL': 'Грузинский лари',
  'KZT': 'Казахстанский тенге',
  'KRW': 'Южнокорейская вона',
  'INR': 'Индийская рупия',
  'CHF': 'Швейцарский франк',
  'AUD': 'Австралийский доллар',
  'CAD': 'Канадский доллар',
  'SGD': 'Сингапурский доллар',
};
String money(Object value, [String currency = 'RUB']) {
  final d = value is Decimal
      ? value
      : Decimal.tryParse(value.toString()) ?? Decimal.zero;
  final parts = d
      .round(scale: currencyPrecision(currency))
      .toString()
      .split('.');
  final integer = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (m) => ' ',
  );
  return '$integer${parts.length > 1 ? ',${parts[1].padRight(currencyPrecision(currency), '0')}' : ''} ${currency == 'RUB' ? '₽' : currency}';
}

String dateLabel(String value) =>
    DateFormat('d MMMM yyyy', 'ru').format(DateTime.parse(value));
String isoDate(DateTime date) => DateFormat('yyyy-MM-dd').format(date);
IconData categoryIcon(String key) => switch (key) {
  'plane' || 'flight' => Icons.near_me_outlined,
  'bed' || 'hotel' => Icons.bed_outlined,
  'food' || 'restaurant' => Icons.restaurant_outlined,
  'car' || 'transport' => Icons.directions_car_outlined,
  'activity' => Icons.scuba_diving_outlined,
  'star' => Icons.celebration_outlined,
  'tag' => Icons.sell_outlined,
  _ => Icons.public,
};
Color recordColor(TravelRecord? record) {
  final c = record?.text('color') ?? '';
  return RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(c)
      ? Color(int.parse('FF${c.substring(1)}', radix: 16))
      : AppColors.brand;
}

class PageBody extends StatelessWidget {
  final List<Widget> children;
  final double maxWidth;
  final bool shrinkWrap;
  final EdgeInsets? padding;
  const PageBody({
    super.key,
    required this.children,
    this.maxWidth = 1120,
    this.shrinkWrap = false,
    this.padding,
  });
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          shrinkWrap: shrinkWrap,
          physics: shrinkWrap ? const NeverScrollableScrollPhysics() : null,
          padding:
              padding ??
              EdgeInsets.all(
                box.maxWidth < 360
                    ? 16
                    : box.maxWidth < 390
                    ? 20
                    : 24,
              ),
          children: children,
        ),
      ),
    ),
  );
}

class AppPage extends StatelessWidget {
  final String title;
  final Widget body;
  final List<Widget>? actions;
  final Widget? bottom;
  const AppPage({
    super.key,
    required this.title,
    required this.body,
    this.actions,
    this.bottom,
  });
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(title),
      leading: IconButton(
        tooltip: 'Назад',
        icon: const Icon(Icons.arrow_back),
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/trips'),
      ),
      actions: actions,
    ),
    body: SafeArea(top: false, child: body),
    bottomNavigationBar: bottom,
  );
}

class Heading extends StatelessWidget {
  final String title;
  final String? subtitle;
  const Heading(this.title, {super.key, this.subtitle});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.headlineMedium),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: const TextStyle(color: AppColors.muted, height: 1.6),
          ),
        ],
      ],
    ),
  );
}

class Notice extends StatelessWidget {
  final String text;
  final bool warning, error;
  final IconData? icon;
  const Notice(
    this.text, {
    super.key,
    this.warning = false,
    this.error = false,
    this.icon,
  });
  @override
  Widget build(BuildContext context) {
    final color = error
        ? AppColors.danger
        : warning
        ? AppColors.warning
        : AppColors.teal;
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: error
            ? AppColors.dangerBg
            : warning
            ? AppColors.warningBg
            : AppColors.successBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            icon ??
                (error || warning
                    ? Icons.warning_amber_rounded
                    : Icons.cloud_outlined),
            size: 20,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12, color: color, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

class SyncNotice extends ConsumerWidget {
  const SyncNotice({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(ledgerProvider);
    return InkWell(
      onTap: () => context.push('/sync'),
      child: Notice(
        s.syncing
            ? 'Синхронизируем изменения…'
            : s.error ??
                  (s.owner == 'guest'
                      ? 'Гостевой режим · сохранено на этом устройстве'
                      : s.offline
                      ? 'Без интернета. Всё сохраняется на устройстве'
                      : s.ledger.operations.isEmpty
                      ? 'Все изменения синхронизированы'
                      : 'Ожидают синхронизации: ${s.ledger.operations.length}'),
        warning: s.error != null,
        icon: s.offline || s.owner == 'guest'
            ? Icons.cloud_off_outlined
            : Icons.cloud_outlined,
      ),
    );
  }
}

class ActionButton extends StatefulWidget {
  final String label;
  final Future<void> Function()? onPressed;
  final bool secondary;
  final IconData? icon;
  const ActionButton(
    this.label, {
    super.key,
    required this.onPressed,
    this.secondary = false,
    this.icon,
  });
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false;
  String? error;
  @override
  Widget build(BuildContext context) {
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (busy)
          const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        else if (widget.icon != null)
          Icon(widget.icon, size: 18),
        if (busy || widget.icon != null) const SizedBox(width: 8),
        Flexible(child: Text(widget.label, textAlign: TextAlign.center)),
      ],
    );
    Future<void> press() async {
      setState(() {
        busy = true;
        error = null;
      });
      try {
        await widget.onPressed!();
      } catch (e) {
        if (mounted) {
          setState(
            () => error = e
                .toString()
                .replaceFirst('Bad state: ', '')
                .replaceFirst('FormatException: ', ''),
          );
        }
      } finally {
        if (mounted) setState(() => busy = false);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error != null) Notice(error!, error: true),
          widget.secondary
              ? OutlinedButton(
                  onPressed: busy || widget.onPressed == null ? null : press,
                  child: child,
                )
              : FilledButton(
                  onPressed: busy || widget.onPressed == null ? null : press,
                  child: child,
                ),
        ],
      ),
    );
  }
}

class MenuTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;
  final Widget? trailing;
  const MenuTile(
    this.title, {
    super.key,
    required this.icon,
    this.subtitle,
    this.onTap,
    this.trailing,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 5),
        leading: Icon(icon, color: AppColors.brand),
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: subtitle == null
            ? null
            : Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
        trailing:
            trailing ??
            (onTap == null
                ? null
                : const Icon(Icons.chevron_right, color: AppColors.muted)),
        onTap: onTap,
      ),
    ),
  );
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title, description;
  final Widget? action;
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.action,
  });
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 48),
    child: Column(
      children: [
        Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: AppColors.blush,
            borderRadius: BorderRadius.circular(32),
          ),
          child: Icon(icon, size: 38, color: AppColors.brand),
        ),
        const SizedBox(height: 24),
        Text(
          title,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 12),
        Text(
          description,
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.muted, height: 1.6),
        ),
        const SizedBox(height: 24),
        ?action,
      ],
    ),
  );
}

class Tropical extends StatelessWidget {
  final Widget child;
  final double? height;
  final double minHeight;
  const Tropical({
    super.key,
    required this.child,
    this.height,
    this.minHeight = 0,
  });
  @override
  Widget build(BuildContext context) => Container(
    height: height,
    constraints: BoxConstraints(minHeight: minHeight),
    decoration: const BoxDecoration(
      image: DecorationImage(
        image: AssetImage('assets/images/tropical.png'),
        fit: BoxFit.cover,
      ),
    ),
    child: Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x60142238), Color(0x10142238)],
        ),
      ),
      child: child,
    ),
  );
}

class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) => const Row(
    children: [
      Icon(Icons.near_me_outlined, color: Colors.white, size: 26),
      SizedBox(width: 10),
      Text(
        'TravelSpend',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: Colors.white,
        ),
      ),
    ],
  );
}

class FormFieldLabel extends StatelessWidget {
  final String label;
  final Widget child;
  const FormFieldLabel(this.label, {super.key, required this.child});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            color: AppColors.muted,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 6),
        child,
      ],
    ),
  );
}

Future<bool> confirmAction(
  BuildContext context,
  String title,
  String description,
  String action,
) => showModalBottomSheet<bool>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (ctx) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Heading(title, subtitle: description),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
        ],
      ),
    ),
  ),
).then((v) => v ?? false);
Future<String?> chooseCurrency(
  BuildContext context, {
  String selected = 'RUB',
  List<String>? codes,
}) => showModalBottomSheet<String>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (ctx) => _CurrencyPicker(
    selected: selected,
    codes:
        codes ??
        (CurrencyCatalog.codes.isEmpty
            ? currencyNames.keys.toList()
            : {...currencyNames.keys, ...CurrencyCatalog.codes}.toList()),
  ),
);

class _CurrencyPicker extends StatefulWidget {
  final String selected;
  final List<String> codes;
  const _CurrencyPicker({required this.selected, required this.codes});
  @override
  State<_CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<_CurrencyPicker> {
  String query = '';
  @override
  Widget build(BuildContext context) => SafeArea(
    child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .72,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          children: [
            const Heading('Валюта расхода'),
            TextField(
              autofocus: false,
              decoration: const InputDecoration(
                hintText: 'Код или название',
                suffixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => query = v.toLowerCase()),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                children: [
                  for (final code in widget.codes.where(
                    (c) => '$c ${currencyNames[c] ?? CurrencyCatalog.name(c)}'
                        .toLowerCase()
                        .contains(query),
                  ))
                    ListTile(
                      leading: Icon(
                        code == widget.selected ? Icons.check : Icons.public,
                        color: AppColors.brand,
                      ),
                      title: Text(
                        '$code · ${currencyNames[code] ?? CurrencyCatalog.name(code)}',
                      ),
                      onTap: () => Navigator.pop(context, code),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

String countLabel(int count, String one, String few, String many) {
  final tens = count % 100, units = count % 10;
  return '$count ${tens >= 11 && tens <= 14
      ? many
      : units == 1
      ? one
      : units >= 2 && units <= 4
      ? few
      : many}';
}
