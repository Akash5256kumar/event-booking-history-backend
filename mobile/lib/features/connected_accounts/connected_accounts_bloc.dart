import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';

class ConnectedAccountsBloc extends RemoteBloc {
  ConnectedAccountsBloc(BookingApi api) : super(api, '/connected-accounts');
}

class AccountSyncBloc extends Cubit<RemoteState> {
  AccountSyncBloc(this.api) : super(const RemoteState());
  final BookingApi api;

  Future<Json?> run(String path, {String method = 'POST', Json? data}) async {
    if (state.loading) return null;
    emit(const RemoteState(loading: true));
    try {
      final response = await api.request(
        '/connected-accounts/$path',
        method: method,
        data: data,
      );
      if (!isClosed) emit(RemoteState(data: response['data']));
      return response['data'] as Json?;
    } on ApiFailure catch (error) {
      if (!isClosed) emit(RemoteState(error: error.message));
      return null;
    }
  }
}
