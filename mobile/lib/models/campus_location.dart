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
        : const Distance().as(LengthUnit.Kilometer, origin, destination);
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

// Brochure-EMSI, printed page 39. Addresses are documented; GPS coordinates
// are not supplied by the brochure. Add positions only after source verification.
const emsiCampuses = [
  CampusLocation(
    'Casablanca Maarif',
    '217, bd Bir Anzarane',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casablanca Centre 1',
    '105, rue Al Bakri',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casablanca Centre 2',
    '135, rue Al Bakri',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casablanca Les Orangers',
    'Lotissement Al Khawarismi',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casablanca Roudani',
    '380, bd Brahim Roudani',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casablanca Moulay Youssef',
    '7 Abou Youssef El Kindy',
    city: 'Casablanca',
  ),
  CampusLocation(
    'Casa Anfa',
    'Angle Bd de l’Aéropostale et Bd Oued Oum Rabia',
    city: 'Casablanca',
  ),
  CampusLocation('Rabat Agdal 1', '52 Av. Omar Ben Khattab', city: 'Rabat'),
  CampusLocation('Rabat Agdal 2', 'Angle Oqbah', city: 'Rabat'),
  CampusLocation(
    'Rabat Souissi',
    'Angle rues Zerhoun, Ejoukak et Ait Brahim',
    city: 'Rabat',
  ),
  CampusLocation('Rabat Centre 1', '49, rue Patrice Lumumba', city: 'Rabat'),
  CampusLocation(
    'Rabat Centre 2',
    'Rue Moulay Abdalhafid, Hassan',
    city: 'Rabat',
  ),
  CampusLocation('Rabat Bouregreg', '13 bis, rue Abdelmoumen', city: 'Rabat'),
  CampusLocation(
    'Rabat Hassan',
    'Angle Av. Abou Inane et rue Haj Mohamed Rifai',
    city: 'Rabat',
  ),
  CampusLocation(
    'Marrakech Centre',
    '05, Lot Bouizgaren Route de Safi',
    city: 'Marrakech',
  ),
  CampusLocation(
    'Marrakech Guéliz',
    'Angle Av. Hassan 2 et rue Yougoslavie',
    city: 'Marrakech',
  ),
  CampusLocation(
    'Tanger',
    'Angle rue Omar Ibn Abdelaziz et rue Sejelmassa',
    city: 'Tanger',
  ),
  CampusLocation('Fès', '5, Av. Lalla Aicha, champs de course', city: 'Fès'),
];
