import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../../core/constants/app_icons.dart';
import '../../core/entities/wire_enums.dart';
import '../../core/network/booking_api.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
import '../../shared/remote_view.dart';

/// Add a booking or event by hand, or edit an existing one. Every field is
/// optional; documents picked here are only attached, never read by the AI.
class BookingFormPage extends StatefulWidget {
  const BookingFormPage({required this.api, this.bookingId, super.key});

  final BookingApi api;

  /// Booking to edit; null adds a new one.
  final int? bookingId;

  @override
  State<BookingFormPage> createState() => _BookingFormPageState();
}

class _BookingFormPageState extends State<BookingFormPage> {
  static const _maxFileBytes = 10 * 1024 * 1024;
  static const _types = [
    (BookingCategory.travel, 'Travel'),
    (BookingCategory.accommodation, 'Stay'),
    (BookingCategory.entertainment, 'Event'),
    (BookingCategory.sports, 'Sports'),
    (BookingCategory.professional, 'Work'),
    (BookingCategory.subscription, 'Subscription'),
    (BookingCategory.other, 'Other'),
  ];
  static const _payments = [
    ('paid', 'Paid'),
    ('pending', 'Pending'),
    ('unknown', 'Not sure'),
  ];

  final _title = TextEditingController();
  final _provider = TextEditingController();
  final _reference = TextEditingController();
  final _venue = TextEditingController();
  final _destination = TextEditingController();
  final _address = TextEditingController();
  final _price = TextEditingController();
  final _currency = TextEditingController(text: 'INR');
  final _notes = TextEditingController();

  BookingCategory? _category;
  DateTime? _start;
  DateTime? _end;
  String _payment = 'unknown';

  /// Column the place is stored in: older detected bookings may only have a
  /// `location`, which is then edited in place.
  String _placeKey = 'venue';
  final _files = <_PickedFile>[];
  List<Json> _attached = const [];
  bool _loading = false;
  bool _saving = false;
  String? _loadError;

  bool get _editing => widget.bookingId != null;

  @override
  void initState() {
    super.initState();
    if (_editing) _load();
  }

  @override
  void dispose() {
    for (final controller in [
      _title,
      _provider,
      _reference,
      _venue,
      _destination,
      _address,
      _price,
      _currency,
      _notes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final booking = await widget.api.object('/bookings/${widget.bookingId}');
      if (!mounted) return;
      String text(String key) => (booking[key] as String?) ?? '';
      setState(() {
        _title.text = text('title');
        _provider.text = text('provider');
        _reference.text = text('booking_reference');
        _placeKey = booking['venue'] == null && booking['location'] != null
            ? 'location'
            : 'venue';
        _venue.text = text(_placeKey);
        _destination.text = text('destination');
        _address.text = text('address');
        _price.text = booking['price']?.toString() ?? '';
        _currency.text = (booking['currency'] as String?) ?? 'INR';
        _notes.text = text('notes');
        _category = BookingCategory.fromWire(booking['category'] as String?);
        _start = DateTime.tryParse(text('start_datetime'))?.toLocal();
        _end = DateTime.tryParse(text('end_datetime'))?.toLocal();
        _payment = _payments.any((p) => p.$1 == booking['payment_status'])
            ? booking['payment_status'] as String
            : 'unknown';
        _attached = (booking['documents'] as List? ?? []).cast<Json>();
      });
    } on ApiFailure catch (error) {
      if (mounted) setState(() => _loadError = error.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          icon: const HubSvgIcon('actions/close'),
          tooltip: 'Close',
        ),
        title: Text(_editing ? 'Edit booking' : 'New booking'),
      ),
      bottomNavigationBar: _loading || _loadError != null
          ? null
          : SafeArea(
              minimum: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: HubPrimaryButton(
                onPressed: _saving ? null : _save,
                trailingArrow: false,
                child: Text(
                  _saving
                      ? 'Saving…'
                      : _editing
                      ? 'Save changes'
                      : 'Save booking',
                ),
              ),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_loadError!, textAlign: TextAlign.center),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : GestureDetector(
              onTap: () => FocusScope.of(context).unfocus(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                children: [
                  Reveal(
                    child: HubHeader(
                      _editing
                          ? 'Update the\ndetails'
                          : 'Add a booking\nor event',
                      'Every field is optional. Add what you know, the rest can wait.',
                    ),
                  ),
                  const SizedBox(height: 20),
                  Reveal(order: 1, child: _typePicker(theme)),
                  const SizedBox(height: 16),
                  Reveal(
                    order: 2,
                    child: _Section(
                      icon: Icons.edit_note_rounded,
                      title: 'Details',
                      children: [
                        _field(
                          _title,
                          'Title',
                          hint: 'Flight to Goa, Coldplay concert…',
                          capitalize: true,
                        ),
                        _field(
                          _provider,
                          'Booked with',
                          hint: 'IndiGo, PVR, Taj Hotels…',
                          capitalize: true,
                        ),
                        _field(
                          _reference,
                          'Booking reference / PNR',
                          hint: 'ABC123',
                          upper: true,
                        ),
                      ],
                    ),
                  ),
                  Reveal(
                    order: 3,
                    child: _Section(
                      icon: Icons.schedule_rounded,
                      title: 'When',
                      children: [
                        _DateTimeTile(
                          label: 'Starts',
                          value: _start,
                          onChanged: (value) => setState(() {
                            _start = value;
                            if (value != null &&
                                _end != null &&
                                _end!.isBefore(value)) {
                              _end = null;
                            }
                          }),
                        ),
                        const SizedBox(height: 10),
                        _DateTimeTile(
                          label: 'Ends',
                          value: _end,
                          firstDate: _start,
                          onChanged: (value) => setState(() => _end = value),
                        ),
                      ],
                    ),
                  ),
                  Reveal(
                    order: 4,
                    child: _Section(
                      icon: Icons.place_outlined,
                      title: 'Where',
                      children: [
                        _field(
                          _venue,
                          'Venue or location',
                          hint: 'Terminal 2, PVR Select City…',
                          capitalize: true,
                        ),
                        _field(
                          _destination,
                          'Destination',
                          hint: 'Goa',
                          capitalize: true,
                        ),
                        _field(_address, 'Address', capitalize: true, lines: 2),
                      ],
                    ),
                  ),
                  Reveal(
                    order: 5,
                    child: _Section(
                      icon: Icons.payments_outlined,
                      title: 'Payment',
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: _field(
                                _price,
                                'Amount',
                                hint: '0.00',
                                keyboard: const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: _field(
                                _currency,
                                'Currency',
                                upper: true,
                                maxLength: 3,
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final (value, name) in _payments)
                              ChoiceChip(
                                label: Text(name),
                                selected: _payment == value,
                                labelStyle: TextStyle(
                                  color: _payment == value
                                      ? theme.colorScheme.onPrimary
                                      : theme.colorScheme.onSurface,
                                ),
                                onSelected: (_) =>
                                    setState(() => _payment = value),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Reveal(
                    order: 6,
                    child: _Section(
                      icon: Icons.sticky_note_2_outlined,
                      title: 'Notes',
                      children: [
                        _field(
                          _notes,
                          'Notes',
                          hint: 'Seat numbers, who is coming, anything useful',
                          capitalize: true,
                          lines: 3,
                        ),
                      ],
                    ),
                  ),
                  Reveal(order: 7, child: _documents(theme)),
                ],
              ),
            ),
    );
  }

  Widget _typePicker(ThemeData theme) {
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('What is it?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 10),
        SizedBox(
          height: 92,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: _types.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final (category, name) = _types[index];
              final selected = _category == category;
              return Pressable(
                child: Semantics(
                  selected: selected,
                  button: true,
                  label: name,
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _category = selected ? null : category),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      width: 84,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        gradient: selected
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Color.lerp(scheme.primary, Colors.white, .2)!,
                                  scheme.primary,
                                ],
                              )
                            : null,
                        color: selected
                            ? null
                            : Color.alphaBlend(
                                scheme.primary.withValues(alpha: .05),
                                scheme.surface,
                              ),
                        border: Border.all(
                          color: selected
                              ? Colors.transparent
                              : scheme.outlineVariant,
                        ),
                        boxShadow: [
                          if (selected)
                            BoxShadow(
                              color: scheme.primary.withValues(alpha: .3),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            AppIcons.bookingCategory(category),
                            size: 28,
                            color: selected ? scheme.onPrimary : scheme.primary,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: selected
                                  ? scheme.onPrimary
                                  : scheme.onSurface,
                              fontWeight: selected ? FontWeight.w700 : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _documents(ThemeData theme) {
    final scheme = theme.colorScheme;
    return _Section(
      icon: Icons.attach_file_rounded,
      title: 'Tickets & documents',
      subtitle: 'PDF or photos up to 10 MB each.',
      children: [
        for (final document in _attached)
          _FileRow(
            name: (document['original_name'] as String?) ?? 'Document',
            image: (document['mime_type'] as String? ?? '').startsWith(
              'image/',
            ),
            badge: 'Attached',
          ),
        for (final (index, file) in _files.indexed)
          _FileRow(
            name: file.name,
            image: file.image,
            badge: _formatSize(file.bytes.length),
            onRemove: () => setState(() => _files.removeAt(index)),
          ),
        Row(
          children: [
            for (final (icon, name, action)
                in <(IconData, String, Future<void> Function())>[
                  (Icons.photo_camera_outlined, 'Camera', _fromCamera),
                  (Icons.photo_library_outlined, 'Gallery', _fromGallery),
                  (Icons.description_outlined, 'Files', _fromFiles),
                ]) ...[
              if (name != 'Camera') const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _saving ? null : action,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    side: BorderSide(color: scheme.outlineVariant),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: scheme.primary),
                      const SizedBox(height: 4),
                      Text(name, style: theme.textTheme.labelMedium),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? hint,
    bool capitalize = false,
    bool upper = false,
    int lines = 1,
    int? maxLength,
    TextInputType? keyboard,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      controller: controller,
      minLines: lines,
      maxLines: lines == 1 ? 1 : lines + 2,
      maxLength: maxLength,
      keyboardType: keyboard ?? (lines > 1 ? TextInputType.multiline : null),
      textCapitalization: upper
          ? TextCapitalization.characters
          : capitalize
          ? TextCapitalization.sentences
          : TextCapitalization.none,
      textInputAction: lines > 1 ? null : TextInputAction.next,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        counterText: '',
      ),
    ),
  );

  Future<void> _fromCamera() async {
    final photo = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      maxWidth: 2400,
    );
    if (photo == null) return;
    await _add(photo.name, await photo.readAsBytes());
  }

  Future<void> _fromGallery() async {
    final photos = await ImagePicker().pickMultiImage(
      imageQuality: 85,
      maxWidth: 2400,
    );
    for (final photo in photos) {
      await _add(photo.name, await photo.readAsBytes());
    }
  }

  Future<void> _fromFiles() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png', 'webp', 'heic'],
    );
    for (final file in picked) {
      await _add(file.name, await file.readAsBytes());
    }
  }

  Future<void> _add(String name, Uint8List bytes) async {
    if (!mounted) return;
    if (bytes.length > _maxFileBytes) {
      showMessage(context, '$name is over 10 MB.');
      return;
    }
    setState(() => _files.add(_PickedFile(name, bytes)));
  }

  /// Fields sent to the API. New bookings send only what was filled in; an
  /// edit sends every field so that clearing one removes it.
  Json _payload() {
    String? value(TextEditingController controller) {
      final text = controller.text.trim();
      return text.isEmpty ? null : text;
    }

    final price = value(_price)?.replaceAll(',', '');
    final all = <String, Object?>{
      'category': _category?.wire,
      'title': value(_title),
      'provider': value(_provider),
      'booking_reference': value(_reference),
      'start_datetime': _start?.toUtc().toIso8601String(),
      'end_datetime': _end?.toUtc().toIso8601String(),
      _placeKey: value(_venue),
      'destination': value(_destination),
      'address': value(_address),
      'price': price,
      'currency': price == null ? null : value(_currency),
      'payment_status': _payment,
      'notes': value(_notes),
    };
    if (_editing) return all;
    return {
      for (final entry in all.entries)
        if (entry.value != null) entry.key: entry.value,
    };
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final price = _price.text.trim().replaceAll(',', '');
    if (price.isNotEmpty && double.tryParse(price) == null) {
      showMessage(context, 'Enter the amount as a number, like 1250.50.');
      return;
    }
    if (price.isNotEmpty &&
        !RegExp(r'^[A-Za-z]{3}$').hasMatch(_currency.text.trim())) {
      showMessage(context, 'Use a 3-letter currency code, like INR.');
      return;
    }
    setState(() => _saving = true);
    try {
      final booking = await widget.api.object(
        _editing ? '/bookings/${widget.bookingId}' : '/bookings',
        method: _editing ? 'PATCH' : 'POST',
        data: _payload(),
      );
      final id = booking['id'] as int;
      var failed = 0;
      for (final file in List.of(_files)) {
        try {
          await widget.api.request(
            '/documents/upload',
            method: 'POST',
            data: FormData.fromMap({
              'file': MultipartFile.fromBytes(file.bytes, filename: file.name),
              'booking_id': id,
              'extract': '0',
            }),
          );
          _files.remove(file);
        } on ApiFailure {
          failed++;
        }
      }
      if (!mounted) return;
      if (failed > 0) {
        showMessage(
          context,
          failed == 1
              ? 'Saved, but 1 document could not be uploaded.'
              : 'Saved, but $failed documents could not be uploaded.',
        );
      } else {
        showMessage(context, _editing ? 'Booking updated.' : 'Booking added.');
      }
      if (_editing) {
        context.pop(true);
      } else {
        context.pushReplacement('/bookings/$id');
      }
    } on ApiFailure catch (error) {
      if (mounted) showMessage(context, error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  static String _formatSize(int bytes) => bytes < 1024 * 1024
      ? '${(bytes / 1024).ceil()} KB'
      : '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

class _PickedFile {
  _PickedFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  bool get image => !name.toLowerCase().endsWith('.pdf');
}

/// A titled card that groups related fields.
class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.children,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  HubIcon(icon, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleSmall),
                        if (subtitle != null)
                          Text(subtitle!, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              ...children,
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tap to pick a date, then a time; the × clears it.
class _DateTimeTile extends StatelessWidget {
  const _DateTimeTile({
    required this.label,
    required this.value,
    required this.onChanged,
    this.firstDate,
  });

  final String label;
  final DateTime? value;
  final DateTime? firstDate;
  final ValueChanged<DateTime?> onChanged;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final initial = value ?? firstDate ?? now;
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 10),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(value ?? firstDate ?? now),
    );
    if (time == null) return;
    onChanged(
      DateTime(date.year, date.month, date.day, time.hour, time.minute),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final set = value != null;
    return Material(
      color: Color.alphaBlend(
        scheme.primary.withValues(alpha: set ? .08 : .03),
        scheme.surface,
      ),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _pick(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
          child: Row(
            children: [
              Icon(
                Icons.event_outlined,
                color: set ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      set
                          ? DateFormat('EEE, d MMM y • h:mm a').format(value!)
                          : 'Add date & time',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: set ? scheme.onSurface : scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (set)
                IconButton(
                  onPressed: () => onChanged(null),
                  icon: const Icon(Icons.close_rounded, size: 20),
                  tooltip: 'Clear $label',
                )
              else
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: HubSvgIcon('actions/chevron-right', size: 20),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FileRow extends StatelessWidget {
  const _FileRow({
    required this.name,
    required this.image,
    required this.badge,
    this.onRemove,
  });

  final String name;
  final bool image;
  final String badge;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            HubIcon(
              image ? Icons.image_outlined : Icons.picture_as_pdf_outlined,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(badge, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            if (onRemove != null)
              IconButton(
                onPressed: onRemove,
                icon: const Icon(Icons.close_rounded, size: 20),
                tooltip: 'Remove $name',
              ),
          ],
        ),
      ),
    );
  }
}
