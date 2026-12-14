/// One page of a paginated list (CONTRACTS §1.1 `meta`). Pure Dart.
class Paginated<T> {
  /// Creates a page.
  const Paginated({
    required this.items,
    required this.currentPage,
    required this.lastPage,
    required this.perPage,
    required this.total,
  });

  /// An empty first page.
  const Paginated.empty()
    : items = const [],
      currentPage = 1,
      lastPage = 1,
      perPage = 0,
      total = 0;

  /// Items of this page.
  final List<T> items;

  /// 1-based page number.
  final int currentPage;

  /// Last available page.
  final int lastPage;

  /// Page size used by the server.
  final int perPage;

  /// Total items across all pages.
  final int total;

  /// Whether another page can be requested.
  bool get hasMore => currentPage < lastPage;

  /// Next page number to request.
  int get nextPage => currentPage + 1;

  /// Maps items, keeping the page metadata (used for model → entity).
  Paginated<R> map<R>(R Function(T item) convert) => Paginated<R>(
    items: items.map(convert).toList(growable: false),
    currentPage: currentPage,
    lastPage: lastPage,
    perPage: perPage,
    total: total,
  );

  /// Appends [next] to this page (infinite scroll).
  Paginated<T> append(Paginated<T> next) => Paginated<T>(
    items: [...items, ...next.items],
    currentPage: next.currentPage,
    lastPage: next.lastPage,
    perPage: next.perPage,
    total: next.total,
  );
}
