import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api_client.dart';
import '../models/access.dart';
import '../models/grading.dart';
import '../services/access_service.dart';
import '../services/auth_service.dart';
import '../services/grading_service.dart';
import 'auth_controller.dart';
import 'history_controller.dart';

final apiClientProvider = Provider<ApiClient>((ref) => ApiClient());

final authServiceProvider = Provider<AuthService>((ref) => AuthService(ref.watch(apiClientProvider)));

final gradingServiceProvider =
    Provider<GradingService>((ref) => GradingService(ref.watch(apiClientProvider)));

final accessServiceProvider =
    Provider<AccessService>((ref) => AccessService(ref.watch(apiClientProvider)));

final authProvider = StateNotifierProvider<AuthController, AuthState>(
  (ref) => AuthController(ref.watch(apiClientProvider), ref.watch(authServiceProvider)),
);

/// One grading by id (used by the result screen).
final gradingProvider = FutureProvider.autoDispose.family<Grading, int>(
  (ref, id) => ref.watch(gradingServiceProvider).getById(id),
);

/// History list + filters. autoDispose: it reloads each time the History tab is opened.
/// The family key keeps a buyer's own scans and the farmers' shared records apart.
final historyProvider =
    StateNotifierProvider.autoDispose.family<HistoryController, HistoryState, HistoryScope>(
  (ref, scope) => HistoryController(ref.watch(gradingServiceProvider), scope),
);

/// Which list the buyer's Gradings screen shows. Kept outside the widget so the choice
/// survives a rebuild, for example when the window crosses the navigation breakpoint.
final historyScopeProvider = StateProvider<HistoryScope>((ref) => HistoryScope.own);

// ---------------------------------------------------------------- privacy / access

/// Counters for the navigation badge and the access screen cards.
final accessSummaryProvider = FutureProvider.autoDispose<AccessSummary>(
  (ref) => ref.watch(accessServiceProvider).summary(),
);

/// Farmer search for buyers. Empty query = all farmers.
final farmerDirectoryProvider =
    FutureProvider.autoDispose.family<FarmerDirectoryPage, String>((ref, query) {
  return ref.watch(accessServiceProvider).farmers(query: query);
});

/// A buyer's own outgoing access requests.
final myRequestsProvider = FutureProvider.autoDispose<AccessListPage>(
  (ref) => ref.watch(accessServiceProvider).myRequests(),
);

/// A farmer's incoming access requests (pending first).
final incomingRequestsProvider = FutureProvider.autoDispose<AccessListPage>(
  (ref) => ref.watch(accessServiceProvider).incoming(),
);

/// Buyers who currently have approved access to this farmer's records.
final authorizedBuyersProvider = FutureProvider.autoDispose<AccessListPage>(
  (ref) => ref.watch(accessServiceProvider).authorizedBuyers(),
);

/// Real totals for the web Scan/Grade header. The four numbers come from the
/// same history API as the records list: the user's own samples, filtered by grade.
class ScanSummary {
  const ScanSummary({
    required this.total,
    required this.well,
    required this.moderate,
    required this.poor,
  });

  final int total;
  final int well;
  final int moderate;
  final int poor;
}

final scanSummaryProvider = FutureProvider.autoDispose<ScanSummary>((ref) async {
  final service = ref.watch(gradingServiceProvider);
  final pages = await Future.wait([
    service.history(scope: 'own', limit: 1),
    service.history(scope: 'own', grade: 'Well-Dried', limit: 1),
    service.history(scope: 'own', grade: 'Moderately Dried', limit: 1),
    service.history(scope: 'own', grade: 'Poorly Dried', limit: 1),
  ]);
  return ScanSummary(
    total: pages[0].total,
    well: pages[1].total,
    moderate: pages[2].total,
    poor: pages[3].total,
  );
});
