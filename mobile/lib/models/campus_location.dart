import 'package:latlong2/latlong.dart';

class CampusLocation {
  const CampusLocation(
    this.name,
    this.address, {
    required this.city,
    this.verifiedPosition,
  });

  final String name;
  final String address;
  final String city;
  final LatLng? verifiedPosition;

  double? distanceKm(LatLng origin) {
    final destination = verifiedPosition;
    return destination == null
        ? null
        : const Distance(roundResult: false).as(LengthUnit.Kilometer, origin, destination);
  }

  Uri get directions {
    final destination = verifiedPosition;
    return Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': destination == null
          ? 'EMSI $name, $address, $city, Maroc'
          : '${destination.latitude},${destination.longitude}',
    });
  }
}

CampusLocation? nearestCampus(
  LatLng origin,
  Iterable<CampusLocation> campuses,
) {
  CampusLocation? nearest;
  var shortest = double.infinity;
  for (final campus in campuses) {
    final distance = campus.distanceKm(origin);
    if (distance != null && distance < shortest) {
      nearest = campus;
      shortest = distance;
    }
  }
  return nearest;
}

List<CampusLocation> filterCampuses(Iterable<CampusLocation> campuses, {
  String? city, String query = '', LatLng? origin,
}) {
  String normalize(String value) => value.toLowerCase().trim()
      .replaceAll(RegExp('[àâä]'), 'a').replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[îï]'), 'i').replaceAll(RegExp('[ôö]'), 'o')
      .replaceAll(RegExp('[ùûü]'), 'u').replaceAll('ç', 'c');
  final search = normalize(query);
  final results = campuses.where((campus) =>
      (city == null || campus.city == city) &&
      normalize('${campus.name} ${campus.address} ${campus.city}').contains(search)).toList();
  results.sort((a, b) {
    if (origin != null) {
      final distanceA = a.distanceKm(origin) ?? double.infinity;
      final distanceB = b.distanceKm(origin) ?? double.infinity;
      final comparison = distanceA.compareTo(distanceB);
      if (comparison != 0) return comparison;
    }
    return a.name.compareTo(b.name);
  });
  return results;
}

Iterable<CampusLocation> verifiedMarkerCampuses(Iterable<CampusLocation> campuses) =>
    campuses.where((campus) => campus.verifiedPosition != null);

// Brochure-EMSI, printed page 39. Positions are EMSI's official campus-map
// pins matched to the individual address cards (see docs/CAMPUS_GEOLOCATION.md).
const emsiCampuses = [
  CampusLocation(
    'Casablanca Maarif',
    '217, bd Bir Anzarane',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.583699, -7.642437),
  ),
  CampusLocation(
    'Casablanca Centre 1',
    '105, rue Al Bakri',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.58910706561655, -7.605197485203303),
  ),
  CampusLocation(
    'Casablanca Centre 2',
    '135, rue Al Bakri',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.588782, -7.605037),
  ),
  CampusLocation(
    'Casablanca Les Orangers',
    'Lotissement Al Khawarismi',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.54158195212133, -7.673601544178276),
  ),
  CampusLocation(
    'Casablanca Roudani',
    '380, bd Brahim Roudani',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.5815206, -7.6338858),
  ),
  CampusLocation(
    'Casablanca Moulay Youssef',
    '7 Abou Youssef El Kindy',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.59266, -7.627407),
  ),
  CampusLocation(
    'Casa Anfa',
    'Angle Bd de l’Aéropostale et Bd Oued Oum Rabia',
    city: 'Casablanca',
    verifiedPosition: LatLng(33.566244, -7.666277),
  ),
  CampusLocation('Rabat Agdal 1', '52 Av. Omar Ben Khattab', city: 'Rabat', verifiedPosition: LatLng(33.999754540187205, -6.844679228835655)),
  CampusLocation('Rabat Agdal 2', 'Angle Oqbah', city: 'Rabat', verifiedPosition: LatLng(34.00615791015798, -6.845768028835655)),
  CampusLocation(
    'Rabat Souissi',
    'Angle rues Zerhoun, Ejoukak et Ait Brahim',
    city: 'Rabat',
    verifiedPosition: LatLng(33.96818690587861, -6.8376793423286895),
  ),
  CampusLocation('Rabat Centre 1', '49, rue Patrice Lumumba', city: 'Rabat', verifiedPosition: LatLng(34.01241219299829, -6.828510313493034)),
  CampusLocation(
    'Rabat Centre 2',
    'Rue Moulay Abdalhafid, Hassan',
    city: 'Rabat',
    verifiedPosition: LatLng(34.01717946636732, -6.828716804007591),
  ),
  CampusLocation('Rabat Bouregreg', '13 bis, rue Abdelmoumen', city: 'Rabat', verifiedPosition: LatLng(34.02417303520081, -6.826895901849588)),
  CampusLocation(
    'Rabat Hassan',
    'Angle Av. Abou Inane et rue Haj Mohamed Rifai',
    city: 'Rabat',
    verifiedPosition: LatLng(34.01749367703031, -6.832536332428923),
  ),
  CampusLocation(
    'Marrakech Centre',
    '05, Lot Bouizgaren Route de Safi',
    city: 'Marrakech',
    verifiedPosition: LatLng(31.653786654689917, -8.021462028856424),
  ),
  CampusLocation(
    'Marrakech Guéliz',
    'Angle Av. Hassan 2 et rue Yougoslavie',
    city: 'Marrakech',
    verifiedPosition: LatLng(31.631419236936743, -8.012794757722151),
  ),
  CampusLocation(
    'Tanger',
    'Angle rue Omar Ibn Abdelaziz et rue Sejelmassa',
    city: 'Tanger',
    verifiedPosition: LatLng(35.77112006147088, -5.805123699999185),
  ),
  CampusLocation('Fès', '5, Av. Lalla Aicha, champs de course', city: 'Fès', verifiedPosition: LatLng(34.03418339326862, -5.0086389000015075)),
];
