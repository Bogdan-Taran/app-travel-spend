import 'dart:convert';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/rendering.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import 'view_model.dart';
import 'widgets.dart';
import 'preferences.dart';

const coverCatalog = {
  'thailand': 'Таиланд · тропики',
  'eiffel': 'Франция · Эйфелева башня',
  'taj-mahal': 'Индия · Тадж-Махал',
  'new-york': 'США · Нью-Йорк',
  'sahara': 'Сахара',
  'alps': 'Альпы',
  'japan': 'Япония · Фудзи',
  'patagonia': 'Патагония',
  'bali': 'Бали',
  'cape-town': 'Кейптаун',
};
String coverAsset(String id) =>
    id == 'thailand' ? 'assets/images/tropical.png' : 'assets/images/$id.jpg';

class CoverPage extends ConsumerWidget {
  final String tripId;
  const CoverPage({super.key, required this.tripId});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(ledgerProvider);
    final model = ref.read(ledgerProvider.notifier);
    final trip = state.ledger.find(tripId);
    if (trip == null) return const SizedBox();
    return AppPage(
      title: 'Обложка путешествия',
      body: PageBody(
        maxWidth: 600,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Tropical(
              tripId: tripId,
              height: 240,
              child: const SizedBox.expand(),
            ),
          ),
          const SizedBox(height: 20),
          ActionButton(
            'Выбрать из галереи',
            onPressed: () async {
              final file = await ImagePicker().pickImage(
                source: ImageSource.gallery,
                maxWidth: 1600,
                maxHeight: 1600,
                imageQuality: 80,
              );
              if (file == null) return;
              final bytes = await file.readAsBytes();
              if (bytes.length > 2 * 1024 * 1024) {
                throw const FormatException('Фото должно быть до 2 МБ');
              }
              final codec = await ui.instantiateImageCodec(bytes);
              final frame = await codec.getNextFrame();
              final size = frame.image.width > frame.image.height
                  ? frame.image.width
                  : frame.image.height;
              frame.image.dispose();
              codec.dispose();
              if (size > 1600) {
                throw const FormatException(
                  'Фото должно быть до 1600 пикселей',
                );
              }
              if (!context.mounted) return;
              final cropped = await showDialog<Uint8List>(
                context: context,
                builder: (ctx) => _CoverCropDialog(bytes: bytes),
              );
              if (cropped != null) {
                await model.setCoverPhoto(tripId, base64Encode(cropped));
              }
            },
          ),
          const Heading('Каталог обложек'),
          for (final entry in coverCatalog.entries)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () async {
                  await model.setCoverPreset(tripId, entry.key);
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 16 / 7,
                      child: Image.asset(
                        coverAsset(entry.key),
                        fit: BoxFit.cover,
                      ),
                    ),
                    ListTile(
                      title: Text(entry.value),
                      trailing: Icon(
                        trip.text('cover_id') == entry.key
                            ? Icons.check_circle
                            : Icons.chevron_right,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          ActionButton(
            'Убрать фотографию',
            secondary: true,
            onPressed: () async {
              await model.setCoverPreset(tripId, null);
            },
          ),
        ],
      ),
    );
  }
}

class _CoverCropDialog extends StatefulWidget {
  final Uint8List bytes;
  const _CoverCropDialog({required this.bytes});

  @override
  State<_CoverCropDialog> createState() => _CoverCropDialogState();
}

class _CoverCropDialogState extends State<_CoverCropDialog> {
  final _preview = GlobalKey();
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final boundary =
          _preview.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: 960 / boundary.size.width,
      );
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        if (data == null) throw StateError('Не удалось обработать фото');
        if (mounted) Navigator.pop(context, data.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(localized(context, 'Не удалось обработать фото')),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const UiText('Предпросмотр обложки'),
    content: SizedBox(
      width: 480,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const UiText('Перемещайте и масштабируйте фото'),
          const SizedBox(height: 12),
          RepaintBoundary(
            key: _preview,
            child: AspectRatio(
              aspectRatio: 16 / 7,
              child: InteractiveViewer(
                minScale: 1,
                maxScale: 4,
                child: SizedBox.expand(
                  child: Image.memory(widget.bytes, fit: BoxFit.cover),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const UiText('Отмена'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const UiText('Использовать'),
      ),
    ],
  );
}
