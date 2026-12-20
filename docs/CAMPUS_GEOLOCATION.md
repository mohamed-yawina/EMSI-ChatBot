# EMSI campus geolocation — Mission 46.3

**Verification date: 2026-12-20.** All 18 existing brochure campus entries were matched to EMSI's own campus-map records. Coordinates below are the school's published pins, not survey measurements. The map shows only previously documented campuses, and no city-center approximations are used.

## Sources and reproducibility

- Address baseline: repository Brochure-EMSI, printed page 39. The [official contact directory](https://emsi.ma/contact/) corroborates the addresses, except its Fès section erroneously duplicates Tanger.
- Coordinate source for every row: [EMSI campus map](https://emsi.ma/campus/), using the page's public read-only selector endpoint [https://emsi.ma/wp-admin/admin-ajax.php](https://emsi.ma/wp-admin/admin-ajax.php). On the verification date, the page's own AJAX call `get_all_campus_by_ville` returned the campus option name and `data-lat` / `data-lng`. For every option, the second read-only call `map_campus_filtre` returned its address card. Both use POST form fields `action`, `ville`, and (for the second call) `campus_name`; the precise selector values are recorded below. Both responses were inspected for all 18 records. This method verifies the associated official address and pin without relying on an unrelated geocoder result or the map's default center.
- Independent mapping corroboration for Maarif and Roudani: [OpenStreetMap-derived Maarif listing](https://mapcarta.com/N13192337322) and [Roudani listing](https://mapcarta.com/N13337082033) identify the same numbered addresses and nearby pins. The published official coordinates are retained consistently. External map short links from the contact page could not be opened by the search tool; the official selector supplied the coordinates directly.

## Verified coordinate manifest

All rows use the official map and endpoint linked above, checked on **2026-12-20**. Latitude and longitude are copied from the corresponding `data-lat` / `data-lng`, with the city and selector identifying the source record.

| Documented campus | `ville` | `campus_name` | Matched street/address identifier | Latitude | Longitude |
| --- | --- | --- | --- | ---: | ---: |
| Casablanca Maarif | Casablanca | EMSI MAARIF | 217 Bir Anzarane | 33.583699 | -7.642437 |
| Casablanca Centre 1 | Casablanca | EMSI CENTRE 1 | 105 Al Bakri | 33.58910706561655 | -7.605197485203303 |
| Casablanca Centre 2 | Casablanca | EMSI CENTRE 2 | 135 Al Bakri | 33.588782 | -7.605037 |
| Casablanca Les Orangers | Casablanca | EMSI LES ORANGERS | Alkhawarizmi subdivision, Laymoune | 33.54158195212133 | -7.673601544178276 |
| Casablanca Roudani | Casablanca | EMSI ROUDANI | 380 Brahim Roudani | 33.5815206 | -7.6338858 |
| Casablanca Moulay Youssef | Casablanca | EMSI MOULAY YOUSSEF | 7 Abou Youssef El Kindy / Moulay Youssef | 33.59266 | -7.627407 |
| Casa Anfa | Casablanca | `EMSI  Casa Anfa` | Aéropostale / Oum Rabia | 33.566244 | -7.666277 |
| Rabat Agdal 1 | Rabat | EMSI RABAT AGDAL 1 | 52 Omar Ben Khattab | 33.999754540187205 | -6.844679228835655 |
| Rabat Agdal 2 | Rabat | EMSI RABAT AGDAL 2 | Oqba / Assouhaili | 34.00615791015798 | -6.845768028835655 |
| Rabat Souissi | Rabat | EMSI RABAT SOUISSI | Zerhoun / Ejoukak / Brahim, Souissi | 33.96818690587861 | -6.8376793423286895 |
| Rabat Centre 1 | Rabat | EMSI RABAT CENTRE 1 | 49 Patrice Lumumba | 34.01241219299829 | -6.828510313493034 |
| Rabat Centre 2 | Rabat | EMSI RABAT CENTRE 2 | Moulay Abdelhafid, Hassan | 34.01717946636732 | -6.828716804007591 |
| Rabat Bouregreg | Rabat | EMSI RABAT BOUREGREG | 13 bis Abdelmoumen | 34.02417303520081 | -6.826895901849588 |
| Rabat Hassan | Rabat | EMSI RABAT HASSAN | Abou Inane / Haj Mohamed Rifai | 34.01749367703031 | -6.832536332428923 |
| Marrakech Centre | Marrakech | EMSI MARRAKECH CENTRE | 5 Bouizgaren, Route de Safi | 31.653786654689917 | -8.021462028856424 |
| Marrakech Guéliz | Marrakech | EMSI MARRAKECH GUELIZ | Hassan II / Yougoslavie, no. 98 | 31.631419236936743 | -8.012794757722151 |
| Tanger | Tanger | EMSI TANGER | Omar Ibn Abdelaziz / Sejelmassa | 35.77112006147088 | -5.805123699999185 |
| Fès | Fès | EMSI FES | 5 Lalla Aicha, Champs de Course | 34.03418339326862 | -5.0086389000015075 |

The Souissi selector calls the third street Ain Brahim while the official contact directory uses Ait Brahim; the same named campus, city, other two street names and phone match. The school's selector explicitly identifies Fès separately and returns the exact Fès address. Other differences are spelling, abbreviation or added locality/number. All 18 match the documented campus identity and address; there are no unresolved entries in this set.

## Application checks

Only non-null verified positions produce map markers and distances. Nearest-campus and distance sorting remain limited to verified positions. If a later campus cannot be verified, retain null and open directions using its documented campus name, address, city and country. The app never sends the user's GPS position as the directions origin. Marker/nearest/directions tests and manual Android/Web checks are pending; no execution-based validation was performed.
