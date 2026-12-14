import 'package:flutter_bloc/flutter_bloc.dart';

import '../../core/network/booking_api.dart';

sealed class AuthenticationEvent {}

class RestoreSession extends AuthenticationEvent {}

class EndSession extends AuthenticationEvent {}

class ReplaceUser extends AuthenticationEvent {
  ReplaceUser(this.user);
  final Json user;
}

class SubmitCredentials extends AuthenticationEvent {
  SubmitCredentials(this.path, this.fields);
  final String path;
  final Json fields;
}

class AuthenticationState {
  const AuthenticationState({this.user, this.loading = false, this.error});
  final Json? user;
  final bool loading;
  final String? error;
}

class AuthenticationBloc
    extends Bloc<AuthenticationEvent, AuthenticationState> {
  AuthenticationBloc(this.api)
    : super(const AuthenticationState(loading: true)) {
    on<AuthenticationEvent>((event, emit) async {
      if (event is ReplaceUser) {
        emit(AuthenticationState(user: event.user));
        return;
      }
      if (state.loading && event is! RestoreSession) return;
      final previous = state.user;
      emit(AuthenticationState(user: previous, loading: true));
      try {
        switch (event) {
          case RestoreSession():
            emit(AuthenticationState(user: await api.restore()));
          case SubmitCredentials():
            emit(
              AuthenticationState(
                user: await api.startSession(event.path, event.fields),
              ),
            );
          case EndSession():
            try {
              await api.unregisterPushToken();
              await api.request('/auth/logout', method: 'POST');
            } on ApiFailure catch (error) {
              if (error.status != 401) rethrow;
            }
            await api.clear();
            emit(const AuthenticationState());
          case ReplaceUser():
            break;
        }
      } on ApiFailure catch (error) {
        emit(AuthenticationState(user: previous, error: error.message));
      } catch (_) {
        emit(
          AuthenticationState(
            user: previous,
            error: 'Could not access the saved session.',
          ),
        );
      }
    });
  }

  final BookingApi api;
}
