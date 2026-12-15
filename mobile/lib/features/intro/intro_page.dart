import 'package:flutter/material.dart';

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
  static const _pages = 3;
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _pages - 1) {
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
    final last = _page == _pages - 1;
    return Scaffold(
      body: Stack(
        children: [
          const Positioned.fill(child: CustomPaint(painter: _WavePainter())),
          SafeArea(
            child: Column(
              children: [
                SizedBox(
                  height: 48,
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: last
                        ? null
                        : TextButton(
                            onPressed: widget.onDone,
                            child: const Text('Skip'),
                          ),
                  ),
                ),
                Expanded(
                  child: PageView(
                    controller: _controller,
                    onPageChanged: (page) => setState(() => _page = page),
                    children: const [_Overview(), _Welcome(), _Steps()],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: FilledButton(
                    onPressed: _next,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(last ? 'Get Started' : 'Next'),
                        const SizedBox(width: 8),
                        HubSvgIcon(
                          'actions/arrow-right',
                          color: scheme.onPrimary,
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var page = 0; page < _pages; page++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: page == _page ? 18 : 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: page == _page
                              ? scheme.primary
                              : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(7),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Page 1: brand, headline and the four things the app does.
class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(28, 8, 28, 16),
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: BrandMark(size: 96),
        ),
        const SizedBox(height: 28),
        Text(
          'All your bookings\n& events in one place',
          style: theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: 26),
        for (final item in const [
          ('accounts/email', 'Auto-track bookings from email'),
          ('navigation/events', 'Discover upcoming events'),
          ('actions/clock', 'Manage schedule & get reminders'),
          ('bookings/ticket', 'Travel, stays, movies, concerts & more'),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              children: [
                HubSvgIcon(
                  item.$1,
                  color: theme.colorScheme.onSurface,
                  size: 28,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(item.$2, style: theme.textTheme.titleSmall),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Page 2: brand with the travel illustration and tagline.
class _Welcome extends StatelessWidget {
  const _Welcome();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
      children: [
        const Center(child: BrandMark(size: 110)),
        const SizedBox(height: 32),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: const Image(
            image: AssetImage('assets/images/travel_onboarding.jpg'),
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: 28),
        Text(
          'Track Bookings\nDiscover Events\nStay Organized',
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(height: 1.35),
        ),
      ],
    );
  }
}

/// Page 3: the three set-up steps.
class _Steps extends StatelessWidget {
  const _Steps();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
      children: [
        Text(
          'Set up SolutionBowl\nin 3 easy steps',
          style: theme.textTheme.headlineLarge,
        ),
        const SizedBox(height: 22),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: const Image(
            image: AssetImage('assets/images/mail_onboarding.jpg'),
            height: 210,
            fit: BoxFit.cover,
            excludeFromSemantics: true,
          ),
        ),
        const SizedBox(height: 26),
        for (final step in const [
          'Connect your email accounts (Gmail, Outlook)',
          'Auto-detect your bookings',
          'Discover events & get reminders',
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: Row(
              children: [
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: scheme.primary, width: 3.5),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(step, style: theme.textTheme.bodyLarge)),
              ],
            ),
          ),
      ],
    );
  }
}

/// Soft orange swoosh along the bottom edge, as in the brand artwork.
class _WavePainter extends CustomPainter {
  const _WavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final top = size.height * .86;
    final back = Path()
      ..moveTo(0, top + 40)
      ..quadraticBezierTo(size.width * .45, top - 10, size.width, top + 10)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(back, Paint()..color = const Color(0x14FC721C));
    final front = Path()
      ..moveTo(size.width * .35, size.height)
      ..quadraticBezierTo(size.width * .8, top + 70, size.width, top + 40)
      ..lineTo(size.width, size.height)
      ..close();
    canvas.drawPath(front, Paint()..color = const Color(0x33FC721C));
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
