import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../event_discovery/city_search_field.dart';
import '../../core/network/booking_api.dart';
import '../../core/constants/app_info.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/theme/theme_mode_controller.dart';
import '../../shared/remote_bloc.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';
import '../../shared/motion.dart';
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
    return RefreshIndicator(
      onRefresh: () => perform(context, () async {
        final fresh = await context.read<BookingApi>().object('/auth/me');
        if (context.mounted) {
          context.read<AuthenticationBloc>().add(ReplaceUser(fresh));
        }
      }),
      child: ListView(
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
                      icon: const Icon(Icons.edit_outlined, size: 20),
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
              'Manage Gmail, Outlook and Zoho Mail',
              HubIcon.asset('accounts/link', size: 46),
              '/accounts',
            ),
            (
              'My Preferences',
              'Interests, city and appearance',
              HubIcon.asset('actions/settings', size: 46),
              '/settings',
            ),
            (
              'Notifications',
              'Reminders and alerts',
              HubIcon.asset('actions/notification', size: 46),
              '/notifications',
            ),
            (
              'Documents',
              'Manage your booking files',
              HubIcon(Icons.folder_outlined, size: 46),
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
                leading: const HubIcon(Icons.verified_user_outlined, size: 46),
                title: Text(
                  'Privacy & Data',
                  style: theme.textTheme.titleSmall,
                ),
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
              leading: const HubIcon(Icons.info_outline, size: 46),
              title: Text('About Tracely', style: theme.textTheme.titleSmall),
              subtitle: Text(
                'App version ${AppInfo.version}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (auth.state.error != null)
            HubNotice(auth.state.error!, error: true),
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
        title: 'Delete your Tracely account',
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
        onRefresh: bloc.refresh,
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
                  final city = await showDialog<String>(
                    context: context,
                    builder: (_) => _EventCityDialog(
                      api: context.read<BookingApi>(),
                      initial: settings['event_city'] as String? ?? '',
                    ),
                  );
                  if (city == null || !context.mounted) return;
                  await save({
                    'event_city': city.isEmpty ? null : city,
                    'event_country': 'IN',
                  });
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
        leading: _step == 0
            ? null
            : BackButton(onPressed: () => setState(() => _step--)),
        automaticallyImplyLeading: false,
        title: _OnboardingProgress(step: _step, total: 3),
        centerTitle: true,
      ),
      body: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) => FadeTransition(
                    opacity: animation,
                    child: SlideTransition(
                      position: Tween(
                        begin: const Offset(.06, 0),
                        end: Offset.zero,
                      ).animate(animation),
                      child: child,
                    ),
                  ),
                  child: ListView(
                    key: ValueKey(_step),
                    children: [
                      Text(
                        'STEP ${_step + 1} OF 3',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          'Set up Tracely\nin 3 easy steps',
                          'How will you use\nTracely?',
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
                      const SizedBox(height: 20),
                      if (_step == 0) ...[
                        Reveal(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x262A1A14),
                                  blurRadius: 24,
                                  offset: Offset(0, 10),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: const Image(
                                image: AssetImage(
                                  'assets/images/mail_onboarding.jpg',
                                ),
                                height: 180,
                                fit: BoxFit.cover,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        for (final (index, item) in const [
                          (
                            'Connect your email accounts',
                            'Gmail, Outlook and Zoho Mail, securely',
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
                        ].indexed)
                          Reveal(
                            order: index + 1,
                            child: _StepFeature(
                              number: index + 1,
                              title: item.$1,
                              subtitle: item.$2,
                              icon: item.$3,
                            ),
                          ),
                      ],
                      if (_step == 1) ...[
                        for (final (index, item) in const [
                          (
                            'personal',
                            'Manage travel, events, movies and more',
                            Icons.person_outline_rounded,
                          ),
                          (
                            'professional',
                            'Track business trips, conferences and meetings',
                            Icons.work_outline_rounded,
                          ),
                          (
                            'both',
                            'Keep personal and work plans in one place',
                            Icons.groups_outlined,
                          ),
                        ].indexed)
                          Reveal(
                            order: index,
                            child: _UsageOption(
                              title: label(item.$1),
                              subtitle: item.$2,
                              icon: item.$3,
                              selected: _usage == item.$1,
                              onTap: () => setState(() => _usage = item.$1),
                            ),
                          ),
                        const SizedBox(height: 4),
                        Reveal(
                          order: 3,
                          child: Card(
                            clipBehavior: Clip.antiAlias,
                            child: ExpansionTile(
                              shape: const Border(),
                              collapsedShape: const Border(),
                              // Room above the field for its floating label.
                              childrenPadding: const EdgeInsets.fromLTRB(
                                14,
                                10,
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
                                // Suggests cities that have events, so the
                                // saved name matches them ("Gurugram").
                                CitySearchField(
                                  api: context.read<BookingApi>(),
                                  controller: _city,
                                  country: 'IN',
                                  labelText: 'City',
                                  onSelected: () {},
                                ),
                                const SizedBox(height: 12),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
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
                                              ? scheme.onPrimary
                                              : scheme.onSurface,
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
                        ),
                      ],
                      if (_step == 2) ...[
                        Reveal(
                          child: Pressable(
                            child: _ConnectEmailCard(
                              onTap: () => context.push('/onboarding/accounts'),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Reveal(
                          order: 1,
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Color.alphaBlend(
                                scheme.tertiary.withValues(alpha: .08),
                                scheme.surface,
                              ),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.shield_outlined,
                                  color: scheme.tertiary,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    'Tracely checks your inbox for bookings. You can choose to import older bookings after connecting.',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              HubPrimaryButton(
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
              const SizedBox(height: 6),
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

/// Three-segment bar that fills as onboarding advances.
class _OnboardingProgress extends StatelessWidget {
  const _OnboardingProgress({required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'Step ${step + 1} of $total',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var index = 0; index < total; index++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: index == step ? 34 : 18,
              height: 7,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: index <= step ? scheme.primary : scheme.outlineVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _StepFeature extends StatelessWidget {
  const _StepFeature({
    required this.number,
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  final int number;
  final String title;
  final String subtitle;
  final String icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  HubIcon.asset(icon),
                  Positioned(
                    right: -5,
                    top: -5,
                    child: Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.primary,
                        border: Border.all(color: scheme.surface, width: 2),
                      ),
                      child: Center(
                        child: Text(
                          '$number',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimary,
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(subtitle, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UsageOption extends StatelessWidget {
  const _UsageOption({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: selected,
        button: true,
        child: Pressable(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            decoration: BoxDecoration(
              color: selected
                  ? Color.alphaBlend(
                      scheme.primary.withValues(alpha: .07),
                      scheme.surface,
                    )
                  : scheme.surface,
              borderRadius: BorderRadius.circular(AppRadii.card),
              border: Border.all(
                color: selected
                    ? scheme.primary
                    : scheme.outlineVariant.withValues(alpha: .6),
                width: selected ? 1.6 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: selected
                      ? scheme.primary.withValues(alpha: .18)
                      : const Color(0x122A1A14),
                  blurRadius: selected ? 18 : 10,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadii.card),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 240),
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: selected
                              ? scheme.primary
                              : Color.alphaBlend(
                                  scheme.primary.withValues(alpha: .12),
                                  scheme.surface,
                                ),
                        ),
                        child: Icon(
                          icon,
                          color: selected ? scheme.onPrimary : scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: theme.textTheme.titleSmall),
                            Text(subtitle, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        transitionBuilder: (child, animation) =>
                            ScaleTransition(scale: animation, child: child),
                        child: Icon(
                          selected
                              ? Icons.check_circle_rounded
                              : Icons.radio_button_unchecked,
                          key: ValueKey(selected),
                          color: selected ? scheme.primary : scheme.outline,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ConnectEmailCard extends StatelessWidget {
  const _ConnectEmailCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(scheme.primary, Colors.white, .15)!,
            Color.lerp(scheme.primary, Colors.black, .2)!,
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: .35),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                for (final (index, (icon, tint)) in const [
                  ('accounts/gmail', Color(0xFFEA4335)),
                  ('accounts/outlook', Color(0xFF0078D4)),
                  ('accounts/zoho', Color(0xFF089949)),
                ].indexed)
                  Transform.translate(
                    offset: Offset(index * -10, 0),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: .6),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: HubSvgIcon(icon, size: 24, color: tint),
                      ),
                    ),
                  ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Gmail, Outlook & Zoho',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        'Choose an email provider',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white.withValues(alpha: .85),
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: .22),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: HubSvgIcon(
                      'actions/plus',
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Picks the city whose events Tracely shows first, with the same city
/// suggestions as the Events page. Pops the city, '' for all cities, or null
/// when cancelled.
class _EventCityDialog extends StatefulWidget {
  const _EventCityDialog({required this.api, required this.initial});
  final BookingApi api;
  final String initial;

  @override
  State<_EventCityDialog> createState() => _EventCityDialogState();
}

class _EventCityDialogState extends State<_EventCityDialog> {
  late final _city = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _city.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Event city'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Events and reminders will show this city first.'),
        const SizedBox(height: 14),
        CitySearchField(
          api: widget.api,
          controller: _city,
          country: 'IN',
          labelText: 'City',
          onSelected: () {},
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, ''),
        child: const Text('All cities'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _city.text.trim()),
        child: const Text('Save'),
      ),
    ],
  );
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
