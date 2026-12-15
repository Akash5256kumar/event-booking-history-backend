import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/booking_api.dart';
import '../../core/constants/app_info.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/hub_widgets.dart';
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
    final theme = Theme.of(context);
    final name = user['name'] as String;
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Center(
          child: Stack(
            alignment: Alignment.bottomRight,
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Text(
                  initials,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    color: theme.colorScheme.primary,
                  ),
                ),
              ),
              Transform.translate(
                offset: const Offset(8, 4),
                child: Material(
                  color: theme.colorScheme.surface,
                  shape: CircleBorder(
                    side: BorderSide(color: theme.colorScheme.outlineVariant),
                  ),
                  child: IconButton(
                    onPressed: () => _edit(context, user),
                    icon: const Icon(Icons.edit_outlined, size: 15),
                    tooltip: 'Edit profile',
                    visualDensity: VisualDensity.compact,
                    constraints: const BoxConstraints.tightFor(
                      width: 32,
                      height: 32,
                    ),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 9),
        Text(
          name,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleLarge,
        ),
        Text(
          user['email'] as String,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        if (user['email_verified'] != true)
          TextButton(
            onPressed: () => _verify(context),
            child: const Text('Verify email'),
          ),
        for (final item in const [
          (
            'Connected Accounts',
            'Manage Gmail and Outlook',
            HubIcon.asset('accounts/link', size: 40),
            '/accounts',
          ),
          (
            'My Preferences',
            'Interests, city and appearance',
            HubIcon.asset('actions/settings', size: 40),
            '/settings',
          ),
          (
            'Notifications',
            'Reminders and alerts',
            HubIcon.asset('actions/notification', size: 40),
            '/notifications',
          ),
          (
            'Documents',
            'Manage your booking files',
            HubIcon(Icons.folder_outlined, size: 40),
            '/documents',
          ),
        ])
          _ProfileRow(
            title: item.$1,
            subtitle: item.$2,
            icon: item.$3,
            onTap: () => context.push(item.$4),
          ),
        Padding(
          padding: const EdgeInsets.only(bottom: 9),
          child: Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              leading: const HubIcon(Icons.verified_user_outlined, size: 40),
              title: Text('Privacy & Data', style: theme.textTheme.titleSmall),
              subtitle: Text(
                'Manage your account data',
                style: theme.textTheme.bodySmall,
              ),
              children: [
                ListTile(
                  title: const Text('Export account data'),
                  onTap: () => _export(context),
                ),
                ListTile(
                  title: const Text('Delete account'),
                  onTap: () => _delete(context, user),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 5,
            ),
            leading: const HubIcon(Icons.info_outline, size: 40),
            title: Text(
              'About SolutionBowl',
              style: theme.textTheme.titleSmall,
            ),
            subtitle: Text(
              'App version ${AppInfo.version}',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (auth.state.error != null) HubNotice(auth.state.error!, error: true),
        TextButton(
          onPressed: auth.state.loading ? null : () => auth.add(EndSession()),
          child: const Text('Sign out'),
        ),
      ],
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

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });
  final String title;
  final String subtitle;
  final Widget icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        leading: icon,
        title: Text(title, style: Theme.of(context).textTheme.titleSmall),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        trailing: const HubSvgIcon('actions/chevron-right'),
        onTap: onTap,
      ),
    ),
  );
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
                                  labelStyle: TextStyle(
                                    color: selected.contains(category['slug'])
                                        ? Theme.of(
                                            context,
                                          ).colorScheme.onPrimary
                                        : Theme.of(
                                            context,
                                          ).colorScheme.onSurface,
                                  ),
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
  const OnboardingPage({this.emailStep = false, super.key});

  final bool emailStep;

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage> {
  final _city = TextEditingController();
  final _interests = <String>{};
  late int _step = widget.emailStep ? 2 : 0;
  String _usage = 'personal';
  bool _busy = false;

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        automaticallyImplyLeading: false,
        leading: _step > 0
            ? BackButton(onPressed: () => setState(() => _step--))
            : null,
        title: const BrandMark(size: 32),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    Text(
                      [
                        'Set up SolutionBowl\nin 3 easy steps',
                        'How will you use\nSolutionBowl?',
                        'Connect your\nemail accounts',
                      ][_step],
                      style: theme.textTheme.headlineLarge,
                    ),
                    const SizedBox(height: 5),
                    Text(
                      [
                        'Your bookings, tickets and events, organised for you.',
                        'Choose what fits you best. You can change it later.',
                        'Track new bookings automatically from your email.',
                      ][_step],
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 18),
                    if (_step == 0) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: const Image(
                          image: AssetImage(
                            'assets/images/mail_onboarding.jpg',
                          ),
                          height: 180,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 18),
                      for (final item in const [
                        (
                          'Connect your email accounts',
                          'Gmail and Outlook, securely',
                          'accounts/email',
                        ),
                        (
                          'Detect new bookings',
                          'Flights, hotels, tickets and more',
                          'bookings/ticket',
                        ),
                        (
                          'Discover events',
                          'Find events and set reminders',
                          'navigation/events',
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Card(
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              leading: HubIcon.asset(item.$3),
                              title: Text(
                                item.$1,
                                style: theme.textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                item.$2,
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                        ),
                    ],
                    if (_step == 1) ...[
                      for (final item in [
                        (
                          'personal',
                          'Manage travel, events, movies and more',
                          Icons.person_outline,
                        ),
                        (
                          'professional',
                          'Track business trips, conferences and meetings',
                          Icons.work_outline,
                        ),
                        (
                          'both',
                          'Keep personal and work plans in one place',
                          Icons.groups_outlined,
                        ),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Card(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                AppRadii.card,
                              ),
                              side: BorderSide(
                                color: _usage == item.$1
                                    ? scheme.primary
                                    : scheme.outlineVariant,
                              ),
                            ),
                            color: _usage == item.$1
                                ? scheme.primaryContainer
                                : scheme.surface,
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 5,
                              ),
                              leading: HubIcon(item.$3),
                              title: Text(
                                label(item.$1),
                                style: theme.textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                item.$2,
                                style: theme.textTheme.bodySmall,
                              ),
                              trailing: Icon(
                                _usage == item.$1
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                                color: _usage == item.$1
                                    ? scheme.primary
                                    : scheme.outline,
                              ),
                              onTap: () => setState(() => _usage = item.$1),
                              selected: _usage == item.$1,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Card(
                        clipBehavior: Clip.antiAlias,
                        child: ExpansionTile(
                          shape: const Border(),
                          collapsedShape: const Border(),
                          childrenPadding: const EdgeInsets.fromLTRB(
                            14,
                            0,
                            14,
                            14,
                          ),
                          leading: const HubIcon(Icons.place_outlined),
                          title: Text(
                            'City and interests',
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            'Optional, for better event picks',
                            style: theme.textTheme.bodySmall,
                          ),
                          children: [
                            TextField(
                              controller: _city,
                              decoration: const InputDecoration(
                                labelText: 'City',
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 6,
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
                                    labelStyle: TextStyle(
                                      color: _interests.contains(interest)
                                          ? Theme.of(
                                              context,
                                            ).colorScheme.onPrimary
                                          : Theme.of(
                                              context,
                                            ).colorScheme.onSurface,
                                    ),
                                    onSelected: (selected) => setState(() {
                                      if (selected) {
                                        _interests.add(interest);
                                      } else {
                                        _interests.remove(interest);
                                      }
                                    }),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    if (_step == 2) ...[
                      Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          leading: const HubIcon.asset('accounts/email'),
                          title: Text(
                            'Gmail and Outlook',
                            style: theme.textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            'Choose an email provider',
                            style: theme.textTheme.bodySmall,
                          ),
                          trailing: HubSvgIcon(
                            'actions/plus',
                            color: scheme.primary,
                          ),
                          onTap: () => context.push('/onboarding/accounts'),
                        ),
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 4,
                        ),
                        leading: const Icon(Icons.shield_outlined),
                        subtitle: Text(
                          'SolutionBowl checks your inbox for bookings. You can choose to import older bookings after connecting.',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () {
                        if (_step < 2) {
                          setState(() => _step++);
                        } else {
                          _finish();
                        }
                      },
                child: Text(['Get Started', 'Continue', 'Finish setup'][_step]),
              ),
              if (_step == 2)
                TextButton(
                  onPressed: _busy ? null : _finish,
                  child: const Text('Skip for now'),
                ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var step = 0; step < 3; step++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(
                        Icons.circle,
                        size: 7,
                        color: step == _step
                            ? scheme.primary
                            : scheme.outlineVariant,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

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
