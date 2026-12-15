import 'package:barq_customer/new_ride.dart';
import 'package:barq_customer/offers.dart';
import 'package:barq_customer/trip.dart';
import 'package:barq_shared/barq_shared.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Layout at 360x800, the common small phone, in both languages, with long Arabic-length texts.
Widget app(String lang, Widget child) => MaterialApp(
  locale: Locale(lang),
  localizationsDelegates: S.localizationsDelegates,
  supportedLocales: S.supportedLocales,
  home: Scaffold(body: child),
);

const trip = {
  'id': 1,
  'status': 'DRIVER_EN_ROUTE',
  'service': 'RIDE',
  'fare': 35,
  'currency': 'SAR',
  'paymentMethod': 'cash',
  'startCode': '4821',
  'canCancel': true,
  'driverName': 'عبدالله بن محمد العتيبي',
  'otherRating': 4.8,
  'color': 'White',
  'make': 'Toyota',
  'model': 'Camry',
  'plate': 'ABC 1234',
  'driverPhone': '+966555000001',
  'pickupLat': 24.71,
  'pickupLng': 46.67,
  'dropoffLat': 24.75,
  'dropoffLng': 46.7,
};
const request = {
  'id': 1,
  'currency': 'SAR',
  'proposedPrice': 30,
  'distanceMetres': 8200,
  'pickupLat': 24.71,
  'pickupLng': 46.67,
  'dropoffLat': 24.75,
  'dropoffLng': 46.7,
};

void main() {
  for (final lang in ['en', 'ar']) {
    for (final scale in [1.0, 1.3]) {
      testWidgets('trip, offers fit ($lang, text x$scale)', (tester) async {
        tester.view.physicalSize = const Size(360, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final session = Session(AppKind.customer);
        Widget scaled(Widget w) => MediaQuery(
          data: MediaQueryData(size: const Size(360, 800), textScaler: TextScaler.linear(scale)),
          child: app(lang, w),
        );
        await tester.pumpWidget(
          scaled(TripView(session: session, trip: trip, onChanged: () async {}, onCancel: () {})),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        final offers = [
          for (var i = 1; i <= 3; i++)
            {
              'id': i,
              'driverName': 'عبدالله بن محمد العتيبي',
              'rating': 4.9,
              'price': 28 + i,
              'completedTrips': 1234,
              'metresToPickup': 900,
              'color': 'White',
              'make': 'Toyota',
              'model': 'Land Cruiser',
              'plate': 'ABC 1234',
            },
        ];
        await tester.pumpWidget(
          scaled(
            OffersView(session: session, request: request, offers: offers, onChanged: () async {}, onCancel: () {}),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(scaled(NewRideView(session: session, onCreated: () async {})));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
