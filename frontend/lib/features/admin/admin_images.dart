import 'package:cached_network_image/cached_network_image.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:image_picker/image_picker.dart';
import '../../app/data/api_service.dart';
import '../../app/theme/charmpion_theme.dart';
import 'admin_ui.dart';

final _uploadedPath = RegExp(r'^/uploads/[a-f0-9]{32}\.(jpg|png|webp)$');

/// Accepts a photo uploaded to the shop or an http(s) address.
String? validateImage(String? value, {bool required = false}) {
  final url = (value ?? '').trim();
  if (url.isEmpty) {
    return required ? 'Hãy chọn ảnh hoặc dán đường dẫn ảnh.' : null;
  }
  if (_uploadedPath.hasMatch(url)) return null;
  final uri = Uri.tryParse(url);
  // Release builds of the Android app only load https images.
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
      ? null
      : 'Nhập đường dẫn ảnh bắt đầu bằng https://';
}

/// Lets the admin pick a photo on the device, then uploads it. Returns the
/// stored path, or null when the admin closes the picker.
Future<String?> pickAndUploadImage() async {
  final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 85);
  if (file == null) return null;
  return Get.find<ApiService>().uploadImage(file);
}

String uploadError(Object error) => error is DioException
    ? adminError(error)
    : 'Không mở được ảnh này. Hãy chọn ảnh JPG, PNG hoặc WebP.';

class AdminImage extends StatelessWidget {
  const AdminImage(this.url, {super.key, this.fit = BoxFit.cover});
  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
        imageUrl: mediaUrl(url),
        fit: fit,
        placeholder: (_, __) =>
            const ColoredBox(color: CharmpionPalette.heaven),
        errorWidget: (_, __, ___) => const ColoredBox(
            color: CharmpionPalette.heaven,
            child: Center(child: Icon(Icons.broken_image_outlined))),
      );
}

/// One image: a preview, a button to upload from the device, and a field
/// for pasting an address instead.
class AdminImageField extends StatefulWidget {
  const AdminImageField(
      {super.key,
      required this.controller,
      this.label = 'Ảnh',
      this.required = false,
      this.aspectRatio = 1,
      this.enabled = true});
  final TextEditingController controller;
  final String label;
  final bool required, enabled;
  final double aspectRatio;

  @override
  State<AdminImageField> createState() => _AdminImageFieldState();
}

class _AdminImageFieldState extends State<AdminImageField> {
  bool uploading = false;
  String? error;

  Future<void> _upload() async {
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      final url = await pickAndUploadImage();
      // The page may have closed while the photo was uploading.
      if (url != null && mounted) widget.controller.text = url;
    } catch (e) {
      error = uploadError(e);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.label, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: widget.controller,
          builder: (context, value, _) {
            final url = value.text.trim();
            if (validateImage(url) != null || url.isEmpty) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      maxHeight: 180, maxWidth: 180 * widget.aspectRatio),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: AspectRatio(
                        aspectRatio: widget.aspectRatio,
                        child: AdminImage(url)),
                  ),
                ),
              ),
            );
          },
        ),
        FilledButton.tonalIcon(
          onPressed: uploading || !widget.enabled ? null : _upload,
          icon: uploading
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_photo_alternate_outlined),
          label: Text(uploading ? 'Đang tải ảnh lên…' : 'Chọn ảnh từ máy'),
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(error!,
                style: const TextStyle(color: CharmpionPalette.cherry)),
          ),
        const SizedBox(height: 8),
        TextFormField(
          controller: widget.controller,
          enabled: widget.enabled && !uploading,
          maxLength: 500,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(
            labelText: 'Hoặc dán đường dẫn ảnh',
            border: const OutlineInputBorder(),
            filled: true,
            fillColor: Colors.white,
            suffixIcon: IconButton(
              tooltip: 'Bỏ ảnh',
              icon: const Icon(Icons.close),
              onPressed: widget.enabled ? widget.controller.clear : null,
            ),
          ),
          validator: (value) => uploading
              ? 'Ảnh đang tải lên, vui lòng đợi.'
              : validateImage(value, required: widget.required),
        ),
      ]);
}

/// Extra product photos: thumbnails that can be removed, and a tile to add
/// one more from the device.
class AdminGalleryField extends StatefulWidget {
  const AdminGalleryField(
      {super.key,
      required this.images,
      required this.onChanged,
      this.max = 8,
      this.enabled = true});
  final List<String> images;
  final ValueChanged<List<String>> onChanged;
  final int max;
  final bool enabled;

  @override
  State<AdminGalleryField> createState() => _AdminGalleryFieldState();
}

class _AdminGalleryFieldState extends State<AdminGalleryField> {
  bool uploading = false;
  String? error;

  Future<void> _add() async {
    setState(() {
      uploading = true;
      error = null;
    });
    try {
      final url = await pickAndUploadImage();
      if (url != null && mounted) widget.onChanged([...widget.images, url]);
    } catch (e) {
      error = uploadError(e);
    } finally {
      if (mounted) setState(() => uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Ảnh khác (${widget.images.length}/${widget.max})',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (index, url) in widget.images.indexed)
            SizedBox.square(
              dimension: 84,
              child: Stack(fit: StackFit.expand, children: [
                ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: AdminImage(url)),
                Positioned(
                  top: 2,
                  right: 2,
                  child: IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Bỏ ảnh này',
                    iconSize: 16,
                    onPressed: widget.enabled
                        ? () => widget
                            .onChanged([...widget.images]..removeAt(index))
                        : null,
                    icon: const Icon(Icons.close),
                  ),
                ),
              ]),
            ),
          if (widget.images.length < widget.max)
            SizedBox.square(
              dimension: 84,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                    padding: EdgeInsets.zero,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                onPressed: uploading || !widget.enabled ? null : _add,
                child: uploading
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.add_photo_alternate_outlined),
                        SizedBox(height: 4),
                        Text('Thêm ảnh', style: TextStyle(fontSize: 12)),
                      ]),
              ),
            ),
        ]),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(error!,
                style: const TextStyle(color: CharmpionPalette.cherry)),
          ),
        // Lets the surrounding form refuse to save while a photo uploads.
        FormField<void>(
          validator: (_) =>
              uploading ? 'Ảnh đang tải lên, vui lòng đợi.' : null,
          builder: (state) => state.hasError
              ? Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(state.errorText!,
                      style: const TextStyle(color: CharmpionPalette.cherry)),
                )
              : const SizedBox.shrink(),
        ),
      ]);
}
