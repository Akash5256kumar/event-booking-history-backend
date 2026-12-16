import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../core/network/booking_api.dart';
import 'hub_widgets.dart';
import 'remote_bloc.dart';

class RemoteView extends StatelessWidget {
  const RemoteView({
    required this.state,
    required this.retry,
    required this.child,
    this.onRefresh,
    super.key,
  });
  final RemoteState state;
  final VoidCallback retry;
  final Widget Function() child;

  /// Enables pull-to-refresh on the loaded content (a vertical scroll view).
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    if (state.loading && state.data == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state.error != null && state.data == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(state.error!, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: retry, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    final refresh = onRefresh;
    return refresh == null
        ? child()
        : RefreshIndicator(onRefresh: refresh, child: child());
  }
}

String dateLabel(Object? value) {
  final date = value is String ? DateTime.tryParse(value) : null;
  return date == null
      ? 'Date to be confirmed'
      : DateFormat('EEE, d MMM • h:mm a').format(date.toLocal());
}

/// Short relative age such as "now", "5m", "3h", "2d" or "15 Dec".
String timeAgo(Object? value) {
  final created = value is String ? DateTime.tryParse(value) : null;
  if (created == null) return '';
  final elapsed = DateTime.now().difference(created.toLocal());
  if (elapsed.inMinutes < 1) return 'now';
  if (elapsed.inHours < 1) return '${elapsed.inMinutes}m';
  if (elapsed.inDays < 1) return '${elapsed.inHours}h';
  if (elapsed.inDays < 7) return '${elapsed.inDays}d';
  return DateFormat('d MMM').format(created.toLocal());
}

String label(Object? value) {
  final text = value?.toString().replaceAll('_', ' ') ?? '';
  return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
}

void showMessage(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<void> perform(
  BuildContext context,
  Future<void> Function() action,
) async {
  try {
    await action();
  } on ApiFailure catch (error) {
    if (context.mounted) showMessage(context, error.message);
  }
}

class EmptyMessage extends StatelessWidget {
  const EmptyMessage(this.title, this.description, {super.key});
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Row(
          children: [
            const HubIcon(Icons.inbox_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.labelLarge),
                  const SizedBox(height: 2),
                  Text(description, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
