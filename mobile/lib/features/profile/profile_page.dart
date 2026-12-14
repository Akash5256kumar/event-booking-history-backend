import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../core/constants/app_info.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/remote_view.dart';
import '../authentication/authentication_bloc.dart';

class ProfileBloc extends RemoteBloc {
  ProfileBloc(BookingApi api) : super(api, '/profile');

  Future<Json> update(Json fields) =>
      api.object(endpoint, method: 'PUT', data: fields);

  Future<Json> export() => api.object('$endpoint/export');

  Future<void> delete(Json fields) async {
    await api.request(endpoint, method: 'DELETE', data: fields);
    await api.clear();
  }
}

class SettingsBloc extends RemoteBloc {
  SettingsBloc(BookingApi api) : super(api, '/preferences');

  Future<List<Json>> categories() => api.list('/events/categories');

  Future<void> save(Json fields) async {
    await api.request(endpoint, method: 'PUT', data: fields);
    if (!isClosed) add(const LoadRemote());
  }
}

class OnboardingBloc extends RemoteBloc {
  OnboardingBloc(BookingApi api) : super(api, '/preferences');

  Future<Json> finish({
    required String city,
    required String usage,
    required List<String> interests,
  }) async {
    if (city.isNotEmpty) {
      await api.request('/profile', method: 'PUT', data: {'city': city});
    }
    await api.request(
      endpoint,
      method: 'PUT',
      data: {
        'usage_type': usage,
        'interests': interests,
        'onboarding_completed': true,
        if (city.isNotEmpty) ...{'event_city': city, 'event_country': 'IN'},
      },
    );
    return api.object('/auth/me');
  }
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthenticationBloc>();
    final user = auth.state.user!;
    final profile = user['profile'] as Json?;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile and settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            user['name'] as String,
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          Text(user['email'] as String),
          const SizedBox(height: 12),
          if (user['email_verified'] != true)
            FilledButton.tonal(
              onPressed: () => _verify(context),
              child: const Text('Verify email'),
            ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('Edit profile'),
            subtitle: Text(profile?['city'] as String? ?? ''),
            onTap: () => _edit(context, user),
          ),
          ListTile(
            leading: const Icon(Icons.link),
            title: const Text('Connected accounts'),
            onTap: () => context.push('/accounts'),
          ),
          ListTile(
            leading: const Icon(Icons.tune),
            title: const Text('Preferences'),
            onTap: () => context.push('/settings'),
          ),
          ListTile(
            leading: const Icon(Icons.folder_outlined),
            title: const Text('Documents'),
            onTap: () => context.push('/documents'),
          ),
          ListTile(
            leading: const Icon(Icons.no_accounts_outlined),
            title: const Text('Delete account'),
            onTap: () => _delete(context, user),
          ),
          ListTile(
            leading: const Icon(Icons.file_download_outlined),
            title: const Text('Export account data'),
            onTap: () => _export(context),
          ),
          ListTile(
            title: const Text('App version'),
            subtitle: Text(AppInfo.version),
          ),
          if (auth.state.error != null) Text(auth.state.error!),
          TextButton(
            onPressed: auth.state.loading ? null : () => auth.add(EndSession()),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  Future<void> _export(BuildContext context) => perform(context, () async {
    final data = await context.read<ProfileBloc>().export();
    if (!context.mounted) return;
    final output = const JsonEncoder.withIndent('  ').convert(data);
    final saved = await FilePicker.saveFile(
      fileName: 'booking-hub-export.json',
      bytes: Uint8List.fromList(utf8.encode(output)),
    );
    if (saved != null && context.mounted) {
      showMessage(context, 'Account export saved.');
    }
  });

  Future<void> _verify(BuildContext context) async {
    final api = context.read<BookingApi>();
    final code = await showDialog<Json>(
      context: context,
      builder: (_) => _InputDialog(
        title: 'Verify email',
        fields: const {'code': 'Six-digit code'},
        extra: TextButton(
          onPressed: () => perform(context, () async {
            await api.request('/auth/email/send-code', method: 'POST');
            if (context.mounted) {
              showMessage(context, 'Verification code requested.');
            }
          }),
          child: const Text('Send a new code'),
        ),
      ),
    ).then((value) => value?['code'] as String?);
    if (!context.mounted || code == null) return;
    await perform(context, () async {
      final user = await api.object(
        '/auth/email/verify',
        method: 'POST',
        data: {'code': code},
      );
      if (context.mounted) {
        context.read<AuthenticationBloc>().add(ReplaceUser(user));
      }
    });
  }

  Future<void> _edit(BuildContext context, Json user) async {
    final profile = user['profile'] as Json?;
    final data = await showDialog<Json>(
      context: context,
      builder: (_) => _InputDialog(
        title: 'Edit profile',
        fields: const {
          'name': 'Name',
          'city': 'City',
          'organization': 'Organization',
          'job_title': 'Job title',
        },
        initial: {'name': user['name'], ...?profile},
      ),
    );
    if (!context.mounted || data == null) return;
    await perform(context, () async {
      final updated = await context.read<ProfileBloc>().update(data);
      if (context.mounted) {
        context.read<AuthenticationBloc>().add(ReplaceUser(updated));
      }
    });
  }

  Future<void> _delete(BuildContext context, Json user) async {
    final data = await showDialog<Json>(
      context: context,
      builder: (_) => _InputDialog(
        title: 'Delete your Booking Hub account',
        description:
            'This permanently removes your account and imported data. Type DELETE to confirm.',
        fields: {
          'confirm': 'Confirmation',
          if (user['has_password'] == true) 'password': 'Current password',
        },
      ),
    );
    if (!context.mounted || data == null) return;
    await perform(context, () async {
      await context.read<ProfileBloc>().delete(data);
      if (context.mounted) {
        context.read<AuthenticationBloc>().add(RestoreSession());
      }
    });
  }
}

class PreferencesPage extends StatelessWidget {
  const PreferencesPage({this.theme, super.key});

  final ThemeModeController? theme;

  @override
  Widget build(BuildContext context) {
    final bloc = context.watch<SettingsBloc>();
    return Scaffold(
      appBar: AppBar(title: const Text('Preferences')),
      body: RemoteView(
        state: bloc.state,
        retry: () => bloc.add(const LoadRemote()),
        child: () {
          final settings = bloc.state.record!;
          final notifications = (settings['notifications'] as Json?) ?? {};
          Future<void> save(Json fields) =>
              perform(context, () => bloc.save(fields));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (theme case final controller?)
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: controller,
                  builder: (_, mode, _) => ListTile(
                    title: const Text('Appearance'),
                    trailing: DropdownButton<ThemeMode>(
                      value: mode,
                      items: [
                        for (final option in ThemeMode.values)
                          DropdownMenuItem(
                            value: option,
                            child: Text(label(option.name)),
                          ),
                      ],
                      onChanged: (option) async {
                        if (option != null) await controller.setMode(option);
                      },
                    ),
                  ),
                ),
              ListTile(
                title: const Text('Event city'),
                subtitle: Text(
                  settings['event_city'] as String? ?? 'All cities',
                ),
                trailing: const Icon(Icons.edit),
                onTap: () async {
                  final data = await showDialog<Json>(
                    context: context,
                    builder: (_) => _InputDialog(
                      title: 'Event city',
                      fields: const {'event_city': 'City'},
                      initial: settings,
                    ),
                  );
                  if (data != null && context.mounted) await save(data);
                },
              ),
              ListTile(
                title: const Text('Event interests'),
                subtitle: Text(
                  (settings['interests'] as List? ?? []).map(label).join(', '),
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => perform(context, () async {
                  final categories = await bloc.categories();
                  if (!context.mounted) return;
                  final selected = (settings['interests'] as List? ?? [])
                      .cast<String>()
                      .toSet();
                  final interests = await showDialog<List<String>>(
                    context: context,
                    builder: (dialog) => StatefulBuilder(
                      builder: (context, update) => AlertDialog(
                        title: const Text('Event interests'),
                        content: SingleChildScrollView(
                          child: Wrap(
                            spacing: 8,
                            children: [
                              for (final category in categories)
                                FilterChip(
                                  label: Text(category['name'] as String),
                                  selected: selected.contains(category['slug']),
                                  onSelected: (enabled) => update(() {
                                    final slug = category['slug'] as String;
                                    if (enabled) {
                                      selected.add(slug);
                                    } else {
                                      selected.remove(slug);
                                    }
                                  }),
                                ),
                            ],
                          ),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(dialog),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () =>
                                Navigator.pop(dialog, selected.toList()),
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    ),
                  );
                  if (interests != null && context.mounted) {
                    await bloc.save({'interests': interests});
                  }
                }),
              ),
              const SizedBox(height: 12),
              Text(
                'Notification preferences',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              for (final entry in notifications.entries)
                SwitchListTile(
                  title: Text(label(entry.key)),
                  value: entry.value == true,
                  onChanged: (enabled) => save({
                    'notifications': {entry.key: enabled},
                  }),
                ),
            ],
          );
        },
      ),
    );
  }
}

class OnboardingPage extends StatefulWidget {
  const OnboardingPage({super.key});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _city = TextEditingController();
  final _interests = <String>{};
  int _step = 0;
  String _usage = 'personal';
  bool _busy = false;

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Get started')),
    body: Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LinearProgressIndicator(value: (_step + 1) / 7),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              children: [
                Text(
                  [
                    'Welcome to Booking Hub',
                    'Your profile',
                    'How will you use it?',
                    'Choose your interests',
                    'Connect your email',
                    'Your email permissions',
                    'You’re ready to go',
                  ][_step],
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 14),
                if (_step == 0)
                  const Text(
                    'Keep reservations, tickets and upcoming events in one place.',
                  ),
                if (_step == 1)
                  TextField(
                    controller: _city,
                    decoration: const InputDecoration(
                      labelText: 'Your city (optional)',
                    ),
                  ),
                if (_step == 2)
                  for (final value in ['personal', 'professional', 'both'])
                    ChoiceChip(
                      label: Text(label(value)),
                      selected: _usage == value,
                      onSelected: (_) => setState(() => _usage = value),
                    ),
                if (_step == 3)
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final interest in [
                        'concerts',
                        'entertainment',
                        'music',
                        'sports',
                        'business',
                        'technology',
                        'education',
                        'workshops',
                        'conferences',
                        'food',
                        'lifestyle',
                      ])
                        FilterChip(
                          label: Text(label(interest)),
                          selected: _interests.contains(interest),
                          onSelected: (value) => setState(() {
                            if (value) {
                              _interests.add(interest);
                            } else {
                              _interests.remove(interest);
                            }
                          }),
                        ),
                    ],
                  ),
                if (_step == 4) ...[
                  const Text(
                    'Connect Gmail or Outlook now, or do it later from Connected accounts.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => context.push('/accounts'),
                    child: const Text('Connect email accounts'),
                  ),
                ],
                if (_step == 5)
                  const Text(
                    'Booking Hub reads eligible new messages after you connect. You can pause syncing or disconnect access in settings.',
                  ),
                if (_step == 6)
                  const Text('Finish setup to open your booking dashboard.'),
              ],
            ),
          ),
          FilledButton(
            onPressed: _busy
                ? null
                : () {
                    if (_step < 6) {
                      setState(() => _step++);
                    } else {
                      _finish();
                    }
                  },
            child: Text(_step < 6 ? 'Continue' : 'Finish setup'),
          ),
          if (_step > 0)
            TextButton(
              onPressed: _busy ? null : () => setState(() => _step--),
              child: const Text('Back'),
            ),
        ],
      ),
    ),
  );

  Future<void> _finish() async {
    setState(() => _busy = true);
    final bloc = context.read<OnboardingBloc>();
    await perform(context, () async {
      final user = await bloc.finish(
        city: _city.text.trim(),
        usage: _usage,
        interests: _interests.toList(),
      );
      if (mounted) {
        context.read<AuthenticationBloc>().add(ReplaceUser(user));
        context.go('/home');
      }
    });
    if (mounted) setState(() => _busy = false);
  }
}

class _InputDialog extends StatefulWidget {
  const _InputDialog({
    required this.title,
    required this.fields,
    this.initial = const {},
    this.description,
    this.extra,
  });
  final String title;
  final Map<String, String> fields;
  final Json initial;
  final String? description;
  final Widget? extra;

  @override
  State<_InputDialog> createState() => _InputDialogState();
}

class _InputDialogState extends State<_InputDialog> {
  late final _controllers = {
    for (final key in widget.fields.keys)
      key: TextEditingController(text: widget.initial[key] as String? ?? ''),
  };

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.description case final description?) Text(description),
          for (final field in widget.fields.entries)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: TextField(
                controller: _controllers[field.key],
                obscureText: field.key == 'password',
                decoration: InputDecoration(labelText: field.value),
              ),
            ),
        ],
      ),
    ),
    actions: [
      ?widget.extra,
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, <String, dynamic>{
          for (final entry in _controllers.entries)
            entry.key: entry.key == 'password'
                ? entry.value.text
                : entry.value.text.trim(),
        }),
        child: const Text('Continue'),
      ),
    ],
  );
}
