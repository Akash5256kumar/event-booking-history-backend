import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import 'booking_bloc.dart';
import 'travel_updates.dart';
import '../notifications/reminders_page.dart';

class BookingDetailsPage extends StatelessWidget {
  const BookingDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<BookingDetailsBloc>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Booking details'),
        actions: [
          if (bloc.state.record case final Json booking) ...[
            IconButton(
              onPressed: () async {
                final saved = await context.push<bool>(
                  '/bookings/${booking['id']}/edit',
                );
                if (saved == true && !bloc.isClosed) {
                  bloc.add(const LoadRemote());
                }
              },
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit booking',
            ),
            IconButton(
              onPressed: () => _delete(context, bloc),
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Delete booking',
            ),
          ],
        ],
      ),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        onRefresh: bloc.refresh,
        child: () {
          final booking = bloc.state.record!;
          final fields = <String, Object?>{
            'Booking date': booking['booking_date'],
            'Category': label(booking['category']),
            'Booking timezone': booking['timezone'],
            'Starts': dateLabel(booking['start_datetime']),
            if (booking['end_datetime'] != null)
              'Ends': dateLabel(booking['end_datetime']),
            'Venue': booking['venue'],
            'Address': booking['address'],
            'Location': booking['location'],
            'Destination': booking['destination'],
            if (booking['price'] != null)
              'Price': '${booking['currency']} ${booking['price']}',
            'Payment': label(booking['payment_status']),
          };
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        image: booking['subcategory'] == 'flight'
                            ? const DecorationImage(
                                image: AssetImage(
                                  'assets/images/next_trip.jpg',
                                ),
                                fit: BoxFit.cover,
                                colorFilter: ColorFilter.mode(
                                  Color(0x720E1821),
                                  BlendMode.darken,
                                ),
                              )
                            : null,
                      ),
                      padding: const EdgeInsets.fromLTRB(15, 33, 15, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (booking['provider'] case final String provider)
                            Text(
                              provider,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: booking['subcategory'] == 'flight'
                                    ? Colors.white
                                    : scheme.onPrimaryContainer,
                              ),
                            ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  booking['title'] as String,
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    color: booking['subcategory'] == 'flight'
                                        ? Colors.white
                                        : scheme.onPrimaryContainer,
                                  ),
                                ),
                              ),
                              if (booking['booking_status']
                                  case final String status)
                                HubPill(
                                  label(status),
                                  asset: switch (status) {
                                    'confirmed' => 'status/confirmed',
                                    'pending' => 'status/pending',
                                    'cancelled' => 'status/cancelled',
                                    'completed' => 'status/completed',
                                    _ => null,
                                  },
                                  accent: status == 'confirmed'
                                      ? scheme.tertiary
                                      : scheme.primary,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    if (booking['booking_reference']
                        case final String reference)
                      Padding(
                        padding: const EdgeInsets.all(13),
                        child: Row(
                          children: [
                            Text(
                              booking['subcategory'] == 'flight'
                                  ? 'PNR'
                                  : 'Reference',
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                reference,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              TravelUpdateCard(booking),
              const SizedBox(height: 12),
              Wrap(
                spacing: 9,
                runSpacing: 8,
                children: [
                  if (liveStatusUrl(booking) case final String url)
                    _BookingAction(
                      icon: 'actions/clock',
                      title: 'Live status',
                      onTap: () => openWebLink(context, url),
                    ),
                  _BookingAction(
                    icon: 'navigation/calendar',
                    title: 'Calendar',
                    onTap: () => context.go('/calendar'),
                  ),
                  if (booking['start_datetime'] != null &&
                      booking['timeline'] == 'upcoming')
                    _BookingAction(
                      icon: 'actions/reminder',
                      title: 'Set reminder',
                      onTap: () =>
                          addReminder(context, 'booking', booking['id'] as int),
                    ),
                  _BookingAction(
                    icon: 'bookings/ticket',
                    title: 'Documents',
                    onTap: () async {
                      await context.push(
                        '/documents?booking_id=${booking['id']}',
                      );
                      if (!bloc.isClosed) bloc.add(const LoadRemote());
                    },
                  ),
                  if (booking['provider_url'] case final String url)
                    _BookingAction(
                      icon: 'actions/arrow-right',
                      title: 'Provider',
                      onTap: () => openWebLink(context, url),
                    ),
                ],
              ),
              ..._ticketSections(context, booking),
              if (booking['notes'] case final String notes
                  when notes.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Card(
                  child: ListTile(
                    leading: const HubIcon(
                      Icons.sticky_note_2_outlined,
                      size: 40,
                    ),
                    title: Text('Notes', style: theme.textTheme.labelMedium),
                    subtitle: LinkedText(
                      notes,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      for (final field in fields.entries)
                        if (field.value != null)
                          ListTile(
                            dense: true,
                            title: Text(field.key),
                            trailing: FlexibleDetail(field.value.toString()),
                          ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              if (booking['needs_verification'] == true)
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton(
                      onPressed: () => perform(context, () async {
                        await bloc.review(confirm: true);
                        if (!bloc.isClosed) bloc.add(const LoadRemote());
                      }),
                      child: const Text('Confirm booking'),
                    ),
                    OutlinedButton(
                      onPressed: () => _dismiss(context, bloc),
                      child: const Text('Dismiss'),
                    ),
                  ],
                ),
              for (final section in ['sources', 'status_history', 'reminders'])
                if ((booking[section] as List? ?? []).isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(switch (section) {
                    'status_history' => 'Booking timeline',
                    'documents' => 'Attached documents',
                    _ => label(section),
                  }, style: Theme.of(context).textTheme.titleMedium),
                  for (final item in (booking[section] as List).cast<Json>())
                    ListTile(
                      title: Text(
                        (item['original_name'] ??
                                item['subject'] ??
                                item['reason'] ??
                                label(item['status']))
                            .toString(),
                      ),
                      subtitle: item['remind_at'] == null
                          ? null
                          : Text(dateLabel(item['remind_at'])),
                      onTap: item['download_url'] is String
                          ? () => openWebLink(
                              context,
                              item['download_url'] as String,
                            )
                          : null,
                    ),
                ],
            ],
          );
        },
      ),
    );
  }

  /// Passengers, key facts and ticket files pulled from the booking email.
  /// Each block appears only when the email actually had that information.
  List<Widget> _ticketSections(BuildContext context, Json booking) {
    final theme = Theme.of(context);
    final passengers = (booking['passenger_details'] as List? ?? [])
        .cast<Json>();
    final facts = <(String, String)>[
      if (booking['travel_class'] case final String value) ('Class', value),
      if (passengers.isEmpty)
        if (booking['seat'] case final String value) ('Seat', value),
      if (booking['billing_cycle'] case final String value)
        ('Billing', label(value)),
      for (final item in (booking['details'] as List? ?? []).cast<Json>())
        (item['label'].toString(), item['value'].toString()),
    ];
    final files = (booking['documents'] as List? ?? []).cast<Json>();
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(2, 18, 0, 10),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    return [
      if (passengers.isNotEmpty) ...[
        heading(passengers.length == 1 ? 'Passenger' : 'Passengers'),
        for (final passenger in passengers) _PassengerCard(passenger),
      ],
      if (facts.isNotEmpty) ...[
        heading(
          booking['category'] == 'travel' ? 'Trip details' : 'Booking details',
        ),
        _FactsGrid(facts),
      ],
      if (files.isNotEmpty) ...[
        heading('Tickets & attachments'),
        for (final file in files) _TicketFile(file),
      ],
    ];
  }

  Future<void> _delete(BuildContext context, BookingDetailsBloc bloc) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete this booking?'),
        content: const Text(
          'It will be removed from your bookings, calendar and reminders.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return;
    await perform(context, () async {
      await bloc.delete();
      if (!context.mounted) return;
      showMessage(context, 'Booking deleted.');
      Navigator.pop(context);
    });
  }

  Future<void> _dismiss(BuildContext context, BookingDetailsBloc bloc) async {
    final approved = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Dismiss this booking?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Dismiss'),
          ),
        ],
      ),
    );
    if (approved != true || !context.mounted) return;
    await perform(context, () async {
      await bloc.review(confirm: false);
      if (context.mounted) Navigator.pop(context);
    });
  }
}

class _BookingAction extends StatelessWidget {
  const _BookingAction({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final String icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        HubIcon.asset(icon, size: 42),
        const SizedBox(height: 4),
        Text(title, style: Theme.of(context).textTheme.labelSmall),
      ],
    ),
  );
}

class FlexibleDetail extends StatelessWidget {
  const FlexibleDetail(this.value, {super.key});
  final String value;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxWidth: MediaQuery.sizeOf(context).width * .52,
    ),
    child: Text(
      value,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.right,
    ),
  );
}

Future<void> openWebLink(BuildContext context, String url) async {
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !['https', 'http'].contains(uri.scheme) ||
      !uri.hasAuthority ||
      !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
    if (context.mounted) showMessage(context, 'Could not open this link.');
  }
}

Future<void> addReminder(BuildContext context, String type, int id) async {
  final offset = await pickReminderOffset(context);
  if (offset == null || !context.mounted) return;
  await perform(context, () async {
    await context.read<ReminderBloc>().schedule(type, id, offset);
    if (context.mounted) showMessage(context, 'Reminder scheduled.');
  });
}

class _PassengerCard extends StatelessWidget {
  const _PassengerCard(this.passenger);
  final Json passenger;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final about = [
      passenger['age'],
      passenger['gender'],
    ].whereType<String>().join(' • ');
    final status = passenger['status'] as String?;
    final confirmed =
        status != null &&
        RegExp(r'^(CNF|CONFIRM)', caseSensitive: false).hasMatch(status);
    final spots = [
      for (final (key, name) in const [
        ('coach', 'Coach'),
        ('seat', 'Seat'),
        ('berth', 'Berth'),
      ])
        if (passenger[key] case final String value) (name, value),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const HubIcon.asset('navigation/profile', size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (passenger['name'] as String?) ?? 'Passenger',
                          style: theme.textTheme.titleSmall,
                        ),
                        if (about.isNotEmpty)
                          Text(about, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  if (status != null)
                    HubPill(
                      status,
                      accent: confirmed
                          ? scheme.tertiary
                          : const Color(0xFFB7791F),
                    ),
                ],
              ),
              if (spots.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (final (index, (name, value)) in spots.indexed) ...[
                      if (index > 0) const SizedBox(width: 8),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          decoration: BoxDecoration(
                            color: Color.alphaBlend(
                              scheme.primary.withValues(alpha: .07),
                              scheme.surface,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            children: [
                              Text(
                                name.toUpperCase(),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  letterSpacing: .8,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                value,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: scheme.primary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Two-column grid of label/value facts.
/// Text that may contain web addresses. Each address is shown short (its site
/// name, e.g. "tickets.example.com") as a link that opens the page, instead
/// of the long raw URL; the rest stays selectable text.
class LinkedText extends StatelessWidget {
  const LinkedText(this.text, {this.style, super.key});
  final String text;
  final TextStyle? style;

  static final _url = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);

  /// Trailing punctuation that belongs to the sentence, not the address.
  static final _trailing = RegExp(r'[.,;:!?)\]]+$');

  /// [text] as it reads on screen, with each address shortened to its site.
  static String shownText(String text) => text.replaceAllMapped(_url, (match) {
    final (_, label, trailing) = _parts(match[0]!);
    return '$label$trailing';
  });

  /// (address, short label, trailing punctuation) for one URL match.
  static (String, String, String) _parts(String raw) {
    final trailing = _trailing.firstMatch(raw)?[0] ?? '';
    final url = raw.substring(0, raw.length - trailing.length);
    final host = Uri.tryParse(url)?.host ?? '';
    final label = host.isEmpty ? url : host.replaceFirst(RegExp(r'^www\.'), '');
    return (url, label, trailing);
  }

  @override
  Widget build(BuildContext context) {
    final matches = _url.allMatches(text).toList();
    if (matches.isEmpty) return SelectableText(text, style: style);
    final link = (style ?? const TextStyle()).copyWith(
      color: Theme.of(context).colorScheme.primary,
      decoration: TextDecoration.underline,
      decorationColor: Theme.of(context).colorScheme.primary,
    );
    final spans = <InlineSpan>[];
    var at = 0;
    for (final match in matches) {
      final (url, label, trailing) = _parts(match[0]!);
      if (match.start > at) {
        spans.add(TextSpan(text: text.substring(at, match.start)));
      }
      spans.add(
        WidgetSpan(
          alignment: PlaceholderAlignment.baseline,
          baseline: TextBaseline.alphabetic,
          child: InkWell(
            onTap: () => openWebLink(context, url),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    label,
                    style: link,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  Icons.open_in_new_rounded,
                  size: (style?.fontSize ?? 14) * 0.95,
                  color: link.color,
                ),
              ],
            ),
          ),
        ),
      );
      if (trailing.isNotEmpty) spans.add(TextSpan(text: trailing));
      at = match.end;
    }
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return Text.rich(TextSpan(style: style, children: spans));
  }
}

class _FactsGrid extends StatelessWidget {
  const _FactsGrid(this.facts);
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final half = (constraints.maxWidth - 16) / 2;
            return Wrap(
              spacing: 16,
              children: [
                for (final (name, value) in facts)
                  SizedBox(
                    // Long values (policies, addresses) take the full row;
                    // links count by what is shown, not the full address.
                    width: LinkedText.shownText(value).length > 28
                        ? constraints.maxWidth
                        : half,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 2),
                          LinkedText(value, style: theme.textTheme.titleSmall),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// An e-ticket, boarding pass or QR image kept from the email. Images are
/// previewed inline so a QR code can be scanned straight from the app.
class _TicketFile extends StatelessWidget {
  const _TicketFile(this.file);
  final Json file;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final url = file['download_url'] as String?;
    final image = (file['mime_type'] as String? ?? '').startsWith('image/');
    final name = (file['original_name'] as String?) ?? 'Attachment';
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: url == null ? null : () => openWebLink(context, url),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (image && url != null)
                ColoredBox(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Image.network(
                      url,
                      height: 220,
                      fit: BoxFit.contain,
                      semanticLabel: name,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ListTile(
                leading: HubIcon(
                  image
                      ? Icons.qr_code_2_rounded
                      : Icons.picture_as_pdf_outlined,
                  size: 42,
                ),
                title: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                subtitle: Text(
                  label(file['document_type']),
                  style: theme.textTheme.bodySmall,
                ),
                trailing: const HubSvgIcon('actions/download', size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
