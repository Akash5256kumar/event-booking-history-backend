import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import 'booking_bloc.dart';
import '../notifications/reminders_page.dart';

class BookingDetailsPage extends StatelessWidget {
  const BookingDetailsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<BookingDetailsBloc>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Booking details')),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        child: () {
          final booking = bloc.state.record!;
          final fields = <String, Object?>{
            'Provider': booking['provider'],
            'Reference': booking['booking_reference'],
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
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const BrandMark(),
                      const SizedBox(height: 14),
                      Text(
                        booking['title'] as String,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(height: 10),
                      HubPill(
                        label(booking['booking_status']),
                        accent: booking['booking_status'] == 'confirmed'
                            ? scheme.tertiary
                            : scheme.primary,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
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
              if (booking['provider_url'] case final String url)
                OutlinedButton(
                  onPressed: () => openWebLink(context, url),
                  child: const Text('Open provider'),
                ),
              if (booking['start_datetime'] != null &&
                  booking['timeline'] == 'upcoming')
                OutlinedButton(
                  onPressed: () =>
                      addReminder(context, 'booking', booking['id'] as int),
                  child: const Text('Set reminder'),
                ),
              OutlinedButton.icon(
                onPressed: () async {
                  await context.push('/documents?booking_id=${booking['id']}');
                  if (!bloc.isClosed) bloc.add(const LoadRemote());
                },
                icon: const Icon(Icons.attach_file),
                label: const Text('Manage booking documents'),
              ),
              for (final section in [
                'documents',
                'sources',
                'status_history',
                'reminders',
              ])
                if ((booking[section] as List? ?? []).isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    label(section),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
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
