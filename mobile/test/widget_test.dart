import 'package:booking_hub/core/network/booking_api.dart';
import 'package:booking_hub/main.dart';
import 'package:flutter_test/flutter_test.dart';

class _SignedOutApi extends BookingApi {
  @override
  Future<Json?> restore() async => null;
}

class _BookingsApi extends BookingApi {
  @override
  Future<Json?> restore() async => {
    'id': 1,
    'name': 'Asha Rao',
    'onboarding_completed': true,
  };

  static const booking = {
    'id': 42,
    'title': 'Delhi to Mumbai',
    'subcategory': 'flight',
    'booking_status': 'confirmed',
    'payment_status': 'paid',
    'booking_reference': 'FLOW42',
    'provider': 'Sandbox Airlines',
    'timeline': 'upcoming',
    'start_datetime': '2027-01-10T13:00:00Z',
  };

  @override
  Future<Json> request(
    String path, {
    String method = 'GET',
    Object? data,
    Json? query,
  }) async => switch (path) {
    '/bookings/summary' => {
      'data': {'total': 1, 'upcoming': 1, 'active': 0, 'past': 0},
    },
    '/bookings' => {
      'data': [booking],
      'meta': {'last_page': 1},
    },
    '/bookings/42' => {'data': booking},
    '/events/upcoming' || '/connected-accounts' => {'data': []},
    _ => throw StateError('Unexpected request: $path'),
  };
}

void main() {
  testWidgets('opens sign-in and switches to registration', (tester) async {
    await tester.pumpWidget(BookingHub(api: _SignedOutApi()));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to see your bookings'), findsOneWidget);

    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm password'), findsOneWidget);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('opens an imported booking from the bookings tab', (
    tester,
  ) async {
    await tester.pumpWidget(BookingHub(api: _BookingsApi()));
    await tester.pumpAndSettle();
    expect(find.text('Hello, Asha Rao'), findsOneWidget);

    await tester.tap(find.text('Bookings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delhi to Mumbai'));
    await tester.pumpAndSettle();
    expect(find.text('Booking details'), findsOneWidget);
    expect(find.text('FLOW42'), findsOneWidget);
  });
}
