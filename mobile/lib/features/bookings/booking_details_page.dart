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
              const SizedBox(height: 12),
              Wrap(
                spacing: 9,
                runSpacing: 8,
                children: [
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
              for (final section in [
                'documents',
                'sources',
                'status_history',
                'reminders',
              ])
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
