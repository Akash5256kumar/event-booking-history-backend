import 'package:flutter_bloc/flutter_bloc.dart';

import '../core/network/booking_api.dart';

class LoadRemote {
  const LoadRemote({
    this.query = const {},
    this.append = false,
    this.keepData = false,
  });
  final Json query;
  final bool append;

  /// Keep showing the current data while reloading (pull-to-refresh).
  final bool keepData;
}

class RemoteState {
  const RemoteState({
    this.data,
    this.loading = false,
    this.error,
    this.page = 1,
    this.lastPage = 1,
  });
  final Object? data;
  final bool loading;
  final String? error;
  final int page;
  final int lastPage;

  List<Json> get rows => data is List ? (data! as List).cast<Json>() : [];
  Json? get record => data is Json ? data! as Json : null;
}

class RemoteBloc extends Bloc<LoadRemote, RemoteState> {
  RemoteBloc(this.api, this.endpoint)
    : super(const RemoteState(loading: true)) {
    on<LoadRemote>((event, emit) async {
      final previous = state;
      if (event.append &&
          (previous.loading || previous.page >= previous.lastPage)) {
        return;
      }
      final request = ++_request;
      final page = event.append ? previous.page + 1 : 1;
      if (!event.append) _lastQuery = event.query;
      final keep = event.append || event.keepData;
      emit(
        RemoteState(
          data: keep ? previous.data : null,
          loading: true,
          page: previous.page,
          lastPage: previous.lastPage,
        ),
      );
      try {
        final envelope = await fetch({
          ...event.query,
          if (event.append) 'page': page,
        });
        if (request != _request) return;
        final data = envelope['data'];
        final meta = envelope['meta'];
        emit(
          RemoteState(
            data: event.append && data is List
                ? [...previous.rows, ...data]
                : data,
            page: page,
            lastPage: meta is Map ? (meta['last_page'] as int? ?? 1) : 1,
          ),
        );
      } on ApiFailure catch (error) {
        if (request != _request) return;
        emit(
          RemoteState(
            data: keep ? previous.data : null,
            error: error.message,
            page: previous.page,
            lastPage: previous.lastPage,
          ),
        );
      }
    });
  }

  final BookingApi api;
  final String endpoint;
  int _request = 0;
  Json _lastQuery = const {};

  /// Reloads the first page with the last query, keeping the current data on
  /// screen, and completes when the new data (or an error) has arrived.
  Future<void> refresh() async {
    if (isClosed) return;
    final done = stream.firstWhere((value) => !value.loading);
    add(LoadRemote(query: _lastQuery, keepData: true));
    await done;
  }

  Future<Json> fetch(Json query) => api.request(endpoint, query: query);
}
