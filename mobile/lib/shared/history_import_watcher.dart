import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/network/booking_api.dart';

/// Keeps screens fresh while an email history import is running or a newly
/// connected mailbox waits for its first sync.
///
/// It checks the mailboxes every [interval] only while some import is still
/// being processed, and stops once every import is done. Each check bumps
/// [updates] so pages can quietly reload what they show.
class HistoryImportWatcher {
  HistoryImportWatcher(this.api, {this.interval = const Duration(seconds: 10)});

  final BookingApi api;
  final Duration interval;

  /// Increases on every check that found import progress.
  final updates = ValueNotifier<int>(0);
  Timer? _timer;
  DateTime? _keepUntil;
  bool _checking = false;
  bool _disposed = false;

  /// Whether an import is being processed right now.
  bool get active => _timer != null;

  /// True while [history] (a mailbox's `latest_history_sync`) is unfinished.
  static bool isRunning(Object? history) =>
      history is Json &&
      (history['status'] == 'running' ||
          (history['status'] == 'success' && history['completed_at'] == null));

  /// True while a just-connected mailbox ([account]) waits for its first sync.
  ///
  /// The server syncs right after connecting; after [firstSyncWindow] without
  /// one we stop calling it "syncing" (the scheduled poll will catch up).
  static bool awaitingFirstSync(Json account, {DateTime? now}) {
    if (account['status'] != 'active' || account['last_synced_at'] != null) {
      return false;
    }
    final connected = DateTime.tryParse('${account['connected_at']}');
    return connected != null &&
        (now ?? DateTime.now()).difference(connected) < firstSyncWindow;
  }

  static const firstSyncWindow = Duration(minutes: 10);

  /// Looks at the mailboxes once and starts or stops the periodic checks.
  ///
  /// Pass [justQueued] right after asking for an import: the server may take
  /// a moment to pick it up, so checking keeps going for a short while even
  /// if nothing shows as running yet.
  Future<void> check({bool justQueued = false}) async {
    if (justQueued) {
      _keepUntil = DateTime.now().add(const Duration(minutes: 2));
    }
    if (_checking || _disposed) return;
    _checking = true;
    try {
      final response = await api.request('/connected-accounts');
      if (_disposed) return;
      final accounts = (response['data'] as List? ?? const []).cast<Json>();
      final running =
          accounts.any(
            (a) => isRunning(a['latest_history_sync']) || awaitingFirstSync(a),
          ) ||
          (_keepUntil?.isAfter(DateTime.now()) ?? false);
      final wasActive = active;
      if (running && !wasActive) {
        _timer = Timer.periodic(interval, (_) => unawaited(check()));
      } else if (!running && wasActive) {
        _timer?.cancel();
        _timer = null;
      }
      // Notify on every running check, plus once more when it finishes so the
      // last bookings show up too.
      if (running || wasActive) updates.value++;
    } on ApiFailure {
      // Try again on the next tick; a brief network blip should not stop it.
    } finally {
      _checking = false;
    }
  }

  void stop() {
    _keepUntil = null;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    _disposed = true;
    stop();
    updates.dispose();
  }
}

/// Calls [onUpdate] each time [HistoryImportWatcher] finds import progress.
/// Does nothing when no watcher is provided above it.
class RefreshOnHistoryImport extends StatefulWidget {
  const RefreshOnHistoryImport({
    required this.onUpdate,
    required this.child,
    super.key,
  });

  final VoidCallback onUpdate;
  final Widget child;

  @override
  State<RefreshOnHistoryImport> createState() => _RefreshOnHistoryImportState();
}

class _RefreshOnHistoryImportState extends State<RefreshOnHistoryImport> {
  HistoryImportWatcher? _watcher;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final watcher = context.read<HistoryImportWatcher?>();
    if (watcher == _watcher) return;
    _watcher?.updates.removeListener(_update);
    _watcher = watcher?..updates.addListener(_update);
  }

  void _update() {
    if (mounted) widget.onUpdate();
  }

  @override
  void dispose() {
    _watcher?.updates.removeListener(_update);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
