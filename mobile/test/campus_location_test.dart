import 'package:emsi_chatbot/models/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  test('all 18 documented campuses have distinct verified official pins', () {
    expect(emsiCampuses, hasLength(18));
    expect(verifiedMarkerCampuses(emsiCampuses), hasLength(18));
    expect(emsiCampuses.map((campus) => campus.verifiedPosition).toSet(), hasLength(18));
    for (final campus in emsiCampuses) {
      final pin = campus.verifiedPosition!;
      expect(campus.distanceKm(pin), closeTo(0, 0.001));
      expect(nearestCampus(pin, emsiCampuses), same(campus));
      expect(campus.directions.host, 'www.google.com');
      expect(
        campus.directions.queryParameters['destination'],
        '${pin.latitude},${pin.longitude}',
      );
      expect(campus.directions.queryParameters.containsKey('origin'), isFalse);
    }
    final anfa = emsiCampuses.singleWhere(
      (campus) => campus.name == 'Casa Anfa',
    );
    expect(
      anfa.verifiedPosition,
      const LatLng(33.566244, -7.666277),
    );
    final fes = emsiCampuses.singleWhere((campus) => campus.name == 'Fès');
    expect(fes.verifiedPosition, const LatLng(34.03418339326862, -5.0086389000015075));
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
    const unknown = CampusLocation('Synthetic unknown', '1 Example Street', city: 'Synthetic');
    expect(nearestCampus(origin, [far, unknown, near]), same(near));
    expect(near.distanceKm(origin), closeTo(11.1, 0.2));
    expect(unknown.distanceKm(origin), isNull);
    expect(verifiedMarkerCampuses([far, unknown, near]), [far, near]);
    expect(nearestCampus(origin, [unknown]), isNull);
    expect(unknown.directions.queryParameters['destination'], 'EMSI Synthetic unknown, 1 Example Street, Synthetic, Maroc');
    expect(unknown.directions.queryParameters.containsKey('origin'), isFalse);
    expect(near.directions.queryParameters['destination'], '0.0,0.1');
    expect(near.directions.queryParameters.containsKey('origin'), isFalse);
    expect(filterCampuses([far, unknown, near], origin: origin), [near, far, unknown]);
    expect(filterCampuses([far, unknown, near], query: 'unknown', origin: origin), [unknown]);
  });

  test('city and address search combine without inventing coordinates', () {
    final results = filterCampuses(emsiCampuses, city: 'Casablanca', query: 'aeropostale');
    expect(results.single.name, 'Casa Anfa');
    expect(verifiedMarkerCampuses(results), results);
    expect(filterCampuses(emsiCampuses, query: 'fes').single.city, 'Fès');
    expect(filterCampuses(emsiCampuses, city: 'Rabat', query: 'aeropostale'), isEmpty);
  });

  test('nearby official campuses retain sub-kilometre distance precision', () {
    final centre1 = emsiCampuses.singleWhere((campus) => campus.name == 'Casablanca Centre 1');
    final centre2 = emsiCampuses.singleWhere((campus) => campus.name == 'Casablanca Centre 2');
    final origin = centre2.verifiedPosition!;
    expect(centre1.distanceKm(origin), allOf(greaterThan(0), lessThan(0.5)));
    expect(nearestCampus(origin, [centre1, centre2]), same(centre2));
    expect(filterCampuses([centre1, centre2], origin: origin), [centre2, centre1]);
  });
}
