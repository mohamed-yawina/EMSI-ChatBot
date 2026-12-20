import 'package:emsi_chatbot/models/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('documented addresses do not imply verified coordinates', () {
    expect(emsiCampuses, isNotEmpty);
    expect(
      emsiCampuses.every((campus) => campus.verifiedPosition == null),
      isTrue,
    );
    expect(nearestCampus(const LatLng(0, 0), emsiCampuses), isNull);
    for (final campus in emsiCampuses) {
      expect(campus.distanceKm(const LatLng(0, 0)), isNull);
      expect(campus.directions.host, 'www.google.com');
      expect(
        campus.directions.queryParameters['destination'],
        'EMSI ${campus.name}, ${campus.address}, ${campus.city}, Maroc',
      );
      expect(campus.directions.queryParameters.containsKey('origin'), isFalse);
    }
    final anfa = emsiCampuses.singleWhere(
      (campus) => campus.name == 'Casa Anfa',
    );
    expect(
      anfa.directions.queryParameters['destination'],
      contains('Casablanca, Maroc'),
    );
  });

  test('nearest campus ignores unverified coordinates', () {
    const origin = LatLng(0, 0);
    const near = CampusLocation(
      'Synthetic near',
      '',
      city: 'Synthetic',
      verifiedPosition: LatLng(0, 0.1),
    );
    const far = CampusLocation(
      'Synthetic far',
      '',
      city: 'Synthetic',
      verifiedPosition: LatLng(0, 1),
    );
    const unknown = CampusLocation('Synthetic unknown', '', city: 'Synthetic');
    expect(nearestCampus(origin, [far, unknown, near]), same(near));
    expect(near.distanceKm(origin), closeTo(11.1, 0.2));
    expect(unknown.distanceKm(origin), isNull);
    expect(near.directions.queryParameters['destination'], '0.0,0.1');
    expect(near.directions.queryParameters.containsKey('origin'), isFalse);
    expect(filterCampuses([far, unknown, near], origin: origin), [near, far, unknown]);
    expect(filterCampuses([far, unknown, near], query: 'unknown', origin: origin), [unknown]);
  });

  test('city and address search combine without inventing coordinates', () {
    final results = filterCampuses(emsiCampuses, city: 'Casablanca', query: 'aeropostale');
    expect(results.single.name, 'Casa Anfa');
    expect(results.single.verifiedPosition, isNull);
    expect(filterCampuses(emsiCampuses, query: 'fes').single.city, 'Fès');
    expect(filterCampuses(emsiCampuses, city: 'Rabat', query: 'aeropostale'), isEmpty);
  });
}
