/// A value plus when it was fetched — used by read caches in online-only mode
/// (guide §5.6): when offline, the last result is shown with "updated at".
class Cached<T> {
  /// Creates a cached value.
  const Cached({required this.value, required this.fetchedAt, this.fromCache = false});

  /// The data.
  final T value;

  /// When the server returned [value].
  final DateTime fetchedAt;

  /// True when [value] came from local cache because the network failed.
  final bool fromCache;
}
