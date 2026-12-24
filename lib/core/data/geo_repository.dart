import '../network/api_exception.dart';
import '../network/frappe_client.dart';

class IranProvince {
  const IranProvince({required this.name, required this.cities});

  /// The value stored in `province`.
  final String name;

  /// The values stored in `city`.
  final List<String> cities;
}

/// Reference list of Iranian provinces and cities, served by the backend.
class GeoRepository {
  GeoRepository(this.client);
  final FrappeApiClient client;

  // Shared by every instance of one client; the list does not change in a session.
  static final _cache = Expando<Future<List<IranProvince>>>();

  Future<List<IranProvince>> provinces() => _cache[client] ??= _load();

  Future<List<IranProvince>> _load() async {
    try {
      final data = await client
          .callAsoudMethod('asoud_erp.api.v1.party.get_geo_options');
      if (data is! Map || data['provinces'] is! List) {
        throw const ApiException.protocol();
      }
      return List.unmodifiable([
        for (final row in (data['provinces'] as List).whereType<Map>())
          IranProvince(
            name: '${row['name']}',
            cities: List.unmodifiable(
                [for (final city in row['cities'] as List) '$city']),
          ),
      ]);
    } catch (_) {
      // A failure must not be remembered: the next call asks again.
      _cache[client] = null;
      rethrow;
    }
  }
}
