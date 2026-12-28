import '../../core/network/booking_api.dart';
import '../../shared/remote_bloc.dart';

class BookingBloc extends RemoteBloc {
  BookingBloc(BookingApi api) : super(api, '/bookings');

  Future<List<String>> providers() async {
    final result = await api.request('/bookings/providers');
    return (result['data'] as List).cast<String>();
  }
}

class BookingDetailsBloc extends RemoteBloc {
  BookingDetailsBloc(BookingApi api, int id) : super(api, '/bookings/$id');

  Future<void> review({required bool confirm}) async {
    await api.request(
      '$endpoint/${confirm ? 'confirm' : 'dismiss'}',
      method: 'POST',
    );
  }

  Future<void> delete() => api.request(endpoint, method: 'DELETE');
}
