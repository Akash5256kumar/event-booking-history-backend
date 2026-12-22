import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../shared/hub_button.dart';
import '../../shared/hub_widgets.dart';

/// First-launch carousel shown once before sign-in.
class IntroPage extends StatefulWidget {
  const IntroPage({required this.onDone, super.key});

  /// Persists that the intro was seen and moves on to sign-in.
  final VoidCallback onDone;

  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> {
  static const _slides = [
    (
      visual: _TicketVisual(),
      title: 'All your bookings\n& events in one place',
      body:
          'Flights, stays, shows and tickets, gathered for you in one calm wallet.',
    ),
    (
      visual: _InboxVisual(),
      title: 'Found in your\ninbox, for you',
      body: 'We read only booking emails and keep just the ticket details.',
    ),
    (
      visual: _ReminderVisual(),
      title: 'Never miss\nthe moment',
      body: 'A gentle reminder on the day, and again before it starts.',
    ),
  ];

  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.nextPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final last = _page == _slides.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 12, 0),
              child: SizedBox(
                height: 48,
                child: Row(
                  children: [
                    const BrandMark(size: 30),
                    const Spacer(),
                    AnimatedOpacity(
                      opacity: last ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: TextButton(
                        onPressed: last ? null : widget.onDone,
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.onSurfaceVariant,
                        ),
                        child: const Text('Skip'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (page) => setState(() => _page = page),
                children: [
                  for (final slide in _slides)
                    _Slide(
                      visual: slide.visual,
                      title: slide.title,
                      body: slide.body,
                    ),
                ],
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var page = 0; page < _slides.length; page++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOut,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: page == _page ? 22 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: page == _page
                          ? scheme.primary
                          : scheme.outlineVariant,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: HubPrimaryButton(
                onPressed: _next,
                child: Text(last ? 'Get Started' : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One intro slide: an illustration panel above a headline and one line.
class _Slide extends StatelessWidget {
  const _Slide({required this.visual, required this.title, required this.body});

  final Widget visual;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(32),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.alphaBlend(
                      scheme.primary.withValues(alpha: .09),
                      scheme.surface,
                    ),
                    Color.alphaBlend(
                      scheme.primary.withValues(alpha: .02),
                      scheme.surface,
                    ),
                  ],
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Center(
                  child: FittedBox(
                    child: SizedBox(width: 300, child: visual),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            title,
            style: theme.textTheme.headlineLarge?.copyWith(
              height: 1.15,
              letterSpacing: -.5,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            body,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

/// White card with a soft shadow, used by every illustration.
class _Card extends StatelessWidget {
  const _Card({required this.child, this.padding = 16});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    return Container(
      padding: EdgeInsets.all(padding),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: light ? const Color(0x1A16131B) : Colors.black38,
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Rounded icon tile with a 10% category tint behind the icon.
class _IconTile extends StatelessWidget {
  const _IconTile(this.icon, this.color, {this.size = 44});

  final String icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(size * .32),
    ),
    alignment: Alignment.center,
    child: HubSvgIcon(icon, color: color, size: size * .5),
  );
}

/// Slide 1: a ticket card resting on a second one.
class _TicketVisual extends StatelessWidget {
  const _TicketVisual();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
    );
    final value = theme.textTheme.titleSmall?.copyWith(fontSize: 15);
    Widget info(String label, String text) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: muted, maxLines: 1, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 2),
        Text(text, style: value, maxLines: 1, overflow: TextOverflow.ellipsis),
      ],
    );
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.center,
      children: [
        Transform.translate(
          offset: const Offset(0, -34),
          child: Transform.rotate(
            angle: -.07,
            child: SizedBox(
              width: 236,
              height: 150,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Color.alphaBlend(
                    scheme.primary.withValues(alpha: .14),
                    scheme.surface,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
        ),
        Transform.translate(
          offset: const Offset(0, 18),
          child: SizedBox(
            width: 272,
            child: _Card(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const _IconTile(
                        'events/concert',
                        AppColors.categoryConcert,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Concert',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: muted,
                            ),
                            Text(
                              'Indie Night Live',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  const _DashedLine(),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(flex: 4, child: info('Date', 'Sat, 14 Mar')),
                      Expanded(flex: 3, child: info('Time', '7:30 PM')),
                      Expanded(flex: 2, child: info('Seat', 'B-12')),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const Positioned(
          top: 36,
          right: 14,
          child: Icon(Icons.auto_awesome, color: AppColors.highlight, size: 34),
        ),
      ],
    );
  }
}

/// Slide 2: bookings that were picked out of the inbox.
class _InboxVisual extends StatelessWidget {
  const _InboxVisual();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final success = Theme.of(context).extension<AppPalette>()!.success;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HubSvgIcon('accounts/email', color: scheme.primary, size: 18),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  '3 bookings found',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (final (index, row) in const [
          (
            'bookings/flight',
            AppColors.categoryTravel,
            'Delhi to Mumbai',
            'Flight · 12 Mar, 6:10 AM',
          ),
          (
            'bookings/movie',
            AppColors.categoryMovie,
            'Movie night',
            'Cinema · 14 Mar, 9:00 PM',
          ),
          (
            'bookings/hotel',
            AppColors.categoryStay,
            'Seaside stay',
            'Hotel · 2 nights',
          ),
        ].indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 10),
            child: _Card(
              padding: 12,
              child: Row(
                children: [
                  _IconTile(row.$1, row.$2, size: 40),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.$3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontSize: 15,
                          ),
                        ),
                        Text(
                          row.$4,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.check_circle_rounded,
                    color: success.foreground,
                    size: 22,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Slide 3: the day's date and a reminder notification.
class _ReminderVisual extends StatelessWidget {
  const _ReminderVisual();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = theme.textTheme.labelSmall?.copyWith(
      color: scheme.onSurfaceVariant,
      fontWeight: FontWeight.w500,
    );
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _Card(
          padding: 0,
          child: SizedBox(
            width: 96,
            child: Column(
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(19),
                    ),
                  ),
                  child: Text(
                    'SAT',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onPrimary,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 6, 0, 10),
                  child: Column(
                    children: [
                      Text(
                        '14',
                        style: theme.textTheme.headlineLarge?.copyWith(
                          height: 1,
                        ),
                      ),
                      Text('March', style: muted),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: 290,
          child: _Card(
            padding: 14,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: HubSvgIcon(
                    'actions/reminder',
                    color: scheme.onPrimary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tracely · now',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Your show starts in 1 hour',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'City Arena · Gate 3',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: muted,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Opacity(
          opacity: .55,
          child: SizedBox(
            width: 262,
            child: _Card(
              padding: 12,
              child: Row(
                children: [
                  const _IconTile(
                    'actions/clock',
                    AppColors.categoryConference,
                    size: 32,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      'Today: 2 plans',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Dashed tear line across a ticket.
class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.outlineVariant;
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = (constraints.maxWidth / 10).floor();
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var i = 0; i < count; i++)
              SizedBox(
                width: 5,
                height: 1.5,
                child: DecoratedBox(decoration: BoxDecoration(color: color)),
              ),
          ],
        );
      },
    );
  }
}
