import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';

class NotificationBloc extends RemoteBloc {
  NotificationBloc(BookingApi api) : super(api, '/notifications');
}

class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<NotificationBloc>();
    final state = bloc.state;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          IconButton(
            onPressed: () => context.push('/reminders'),
            icon: const HubSvgIcon('actions/reminder'),
            tooltip: 'Reminders',
          ),
          if (state.rows.any((item) => item['read_at'] == null))
            TextButton(
              onPressed: () => perform(context, () async {
                await bloc.api.request(
                  '/notifications/read-all',
                  method: 'POST',
                );
                if (!bloc.isClosed) bloc.add(const LoadRemote());
              }),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: RemoteView(
        state: state,
        retry: () => bloc.add(const LoadRemote()),
        child: () => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (state.rows.isEmpty)
              const EmptyMessage(
                'You’re all caught up',
                'Booking updates, sync alerts and reminders will appear here.',
              ),
            for (final item in state.rows)
              ListTile(
                leading: Icon(
                  item['read_at'] == null
                      ? Icons.notifications_active
                      : Icons.notifications_none,
                ),
                title: Text(item['title'] as String),
                subtitle: Text(item['body'] as String),
                onTap: () => perform(context, () async {
                  if (item['read_at'] == null) {
                    await bloc.api.request(
                      '/notifications/${item['id']}/read',
                      method: 'PUT',
                    );
                    if (!bloc.isClosed) bloc.add(const LoadRemote());
                  }
                  final data = item['data'] as Json?;
                  final route = data?['route'];
                  if (context.mounted && route is String) {
                    final path = notificationPath(route);
                    if (path != null && path != '/notifications') {
                      await context.push(path);
                    }
                  }
                }),
              ),
            if (state.page < state.lastPage)
              TextButton(
                onPressed: state.loading
                    ? null
                    : () => bloc.add(const LoadRemote(append: true)),
                child: const Text('Load more'),
              ),
          ],
        ),
      ),
    );
  }
}

String? notificationPath(String route) {
  if (RegExp(r'^/accounts(/[0-9]+)?$').hasMatch(route)) return '/accounts';
  if (RegExp(r'^/(bookings|events)/[0-9]+$').hasMatch(route) ||
      route == '/notifications') {
    return route;
  }
  return null;
}
