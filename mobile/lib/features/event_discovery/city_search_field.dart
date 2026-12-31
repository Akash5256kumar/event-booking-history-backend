import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/network/booking_api.dart';
import '../../shared/hub_widgets.dart';

/// City box with type-ahead: from the first letter it suggests cities that
/// have upcoming events, and picking one (or clearing the box) calls
/// [onSelected] so the list reloads for that city.
class CitySearchField extends StatefulWidget {
  const CitySearchField({
    required this.api,
    required this.controller,
    required this.country,
    required this.onSelected,
    this.labelText,
    this.state,
    super.key,
  });

  final BookingApi api;
  final TextEditingController controller;

  /// Two-letter country code, or empty for worldwide.
  final String country;
  final VoidCallback onSelected;

  /// Floating label instead of the plain "City" hint.
  final String? labelText;

  /// Only suggest cities in this state, when set.
  final String? state;

  @override
  State<CitySearchField> createState() => _CitySearchFieldState();
}

class _CitySearchFieldState extends State<CitySearchField> {
  static const _debounce = Duration(milliseconds: 250);

  final _focus = FocusNode();
  final _cache = <String, List<Json>>{};
  String _lastQuery = '';
  List<Json> _last = const [];

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<Iterable<Json>> _suggest(TextEditingValue value) async {
    final text = value.text.trim();
    if (text.isEmpty) return const [];
    final key = '${widget.country}|${widget.state}|${text.toLowerCase()}';
    if (_cache[key] case final List<Json> cached) return cached;
    await Future<void>.delayed(_debounce);
    // Still typing: keep showing the previous list instead of flickering.
    if (widget.controller.text.trim() != text) return _last;
    try {
      final cities = await widget.api.list(
        '/events/cities',
        query: {
          'q': text,
          if (widget.country.isNotEmpty) 'country': widget.country,
          if (widget.state case final String state) 'state': state,
        },
      );
      _cache[key] = cities;
      _lastQuery = text;
      return _last = cities;
    } on ApiFailure {
      return _lastQuery == text ? _last : const [];
    }
  }

  void _choose(Json city) {
    widget.controller.text = city['city'] as String;
    _focus.unfocus();
    widget.onSelected();
  }

  @override
  void didUpdateWidget(CitySearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.country != widget.country) _cache.clear();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RawAutocomplete<Json>(
      textEditingController: widget.controller,
      focusNode: _focus,
      displayStringForOption: (city) => city['city'] as String,
      optionsBuilder: _suggest,
      onSelected: _choose,
      fieldViewBuilder: (context, controller, focus, onSubmitted) =>
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => TextField(
              controller: controller,
              focusNode: focus,
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.words,
              onSubmitted: (_) {
                onSubmitted();
                widget.onSelected();
              },
              decoration: InputDecoration(
                hintText: widget.labelText == null ? 'City' : null,
                labelText: widget.labelText,
                prefixIcon: const Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: HubSvgIcon('actions/location', size: 20),
                ),
                suffixIcon: value.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          controller.clear();
                          widget.onSelected();
                        },
                        icon: const Icon(Icons.close_rounded, size: 18),
                        tooltip: 'Clear city',
                      ),
              ),
            ),
          ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: Alignment.topLeft,
        child: Material(
          elevation: 6,
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(14),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: 280,
              maxWidth: MediaQuery.sizeOf(context).width - 40,
            ),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 6),
              shrinkWrap: true,
              children: [
                for (final city in options)
                  ListTile(
                    dense: true,
                    leading: const HubSvgIcon('actions/location', size: 20),
                    title: Text(city['city'] as String),
                    subtitle: Text(
                      [
                        if (city['state'] case final String state) state,
                        if (city['country'] case final String country) country,
                      ].join(', '),
                    ),
                    trailing: Text(
                      _eventsLabel(city['events_count']),
                      style: theme.textTheme.labelSmall,
                    ),
                    onTap: () => onSelected(city),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _eventsLabel(Object? count) {
    final n = count is num ? count.toInt() : int.tryParse('$count') ?? 0;
    return n == 1 ? '1 event' : '$n events';
  }
}
