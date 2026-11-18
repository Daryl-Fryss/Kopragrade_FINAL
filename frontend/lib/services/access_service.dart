import 'package:dio/dio.dart';

import '../core/api_client.dart';
import '../models/access.dart';

/// Access requests and permissions (backend/app/routers/access.py).
///
/// Buyers use [farmers], [requestAccess] and [myRequests]. Farmers use [incoming],
/// [respond], [authorizedBuyers] and [revoke]. All permission checks are repeated on the
/// server; this service only sends the requests.
class AccessService {
  AccessService(this._api);
  final ApiClient _api;

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on DioException catch (e) {
      throw ApiException.from(e);
    }
  }

  List<AccessRequestInfo> _items(Object? data) => ((data as Map<String, dynamic>)['items'] as List)
      .map((e) => AccessRequestInfo.fromJson(e as Map<String, dynamic>))
      .toList();

  /// GET /api/access/farmers?q=  (buyer)
  Future<FarmerDirectoryPage> farmers({String? query}) => _guard(() async {
        final res = await _api.dio.get('/access/farmers', queryParameters: {
          if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
        });
        final data = res.data as Map<String, dynamic>;
        final items = (data['items'] as List)
            .map((e) => FarmerDirectoryEntry.fromJson(e as Map<String, dynamic>))
            .toList();
        return FarmerDirectoryPage(data['total'] as int, items);
      });

  /// POST /api/access/requests  (buyer)
  Future<AccessRequestInfo> requestAccess({
    required int farmerId,
    String? message,
  }) =>
      _guard(() async {
        final res = await _api.dio.post('/access/requests', data: {
          'farmer_id': farmerId,
          if (message != null && message.trim().isNotEmpty)
            'message': message.trim(),
        });
        return AccessRequestInfo.fromJson(
          (res.data as Map<String, dynamic>)['request'] as Map<String, dynamic>,
        );
      });

  /// GET /api/access/requests  (buyer's outgoing requests)
  Future<AccessListPage> myRequests() => _guard(() async {
        final res = await _api.dio.get('/access/requests');
        final data = res.data as Map<String, dynamic>;
        return AccessListPage(data['total'] as int, _items(data));
      });

  /// GET /api/access/incoming  (farmer)
  Future<AccessListPage> incoming() => _guard(() async {
        final res = await _api.dio.get('/access/incoming');
        final data = res.data as Map<String, dynamic>;
        return AccessListPage(data['total'] as int, _items(data));
      });

  /// GET /api/access/buyers  (farmer's currently approved buyers)
  Future<AccessListPage> authorizedBuyers() => _guard(() async {
        final res = await _api.dio.get('/access/buyers');
        final data = res.data as Map<String, dynamic>;
        return AccessListPage(data['total'] as int, _items(data));
      });

  /// POST /api/access/requests/{id}/respond  (farmer)
  Future<AccessRequestInfo> respond(int requestId, bool approve) => _guard(() async {
        final res = await _api.dio.post(
          '/access/requests/$requestId/respond',
          data: {'action': approve ? 'approve' : 'reject'},
        );
        return AccessRequestInfo.fromJson(
          (res.data as Map<String, dynamic>)['request'] as Map<String, dynamic>,
        );
      });

  /// POST /api/access/requests/{id}/revoke  (farmer)
  Future<AccessRequestInfo> revoke(int requestId) => _guard(() async {
        final res = await _api.dio.post('/access/requests/$requestId/revoke');
        return AccessRequestInfo.fromJson(
          (res.data as Map<String, dynamic>)['request'] as Map<String, dynamic>,
        );
      });

  /// GET /api/access/summary
  Future<AccessSummary> summary() => _guard(() async {
        final res = await _api.dio.get('/access/summary');
        return AccessSummary.fromJson(res.data as Map<String, dynamic>);
      });
}
