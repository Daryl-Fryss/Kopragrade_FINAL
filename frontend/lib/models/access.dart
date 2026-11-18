/// Models for the privacy/access-request flow.
///
/// A buyer sees no farmer records until that farmer approves a request. These shapes mirror
/// backend/app/schemas.py (AccessRequestOut, FarmerDirectoryItem, AccessSummaryOut).
library;

class AccessParty {
  final int userId;
  final String name;
  final String? email;
  final String? contact;

  const AccessParty({
    required this.userId,
    required this.name,
    this.email,
    this.contact,
  });

  factory AccessParty.fromJson(Map<String, dynamic> j) => AccessParty(
        userId: j['user_id'] as int,
        name: j['name'] as String,
        email: j['email'] as String?,
        contact: j['contact'] as String?,
      );
}

class AccessRequestInfo {
  final int requestId;
  final String status; // pending, approved, rejected, revoked
  final String? message;
  final DateTime requestedAt;
  final DateTime? respondedAt;
  final AccessParty farmer;
  final AccessParty buyer;

  const AccessRequestInfo({
    required this.requestId,
    required this.status,
    required this.message,
    required this.requestedAt,
    required this.respondedAt,
    required this.farmer,
    required this.buyer,
  });

  bool get isPending => status == 'pending';

  factory AccessRequestInfo.fromJson(Map<String, dynamic> j) => AccessRequestInfo(
        requestId: j['request_id'] as int,
        status: j['status'] as String,
        message: j['message'] as String?,
        requestedAt: DateTime.parse(j['requested_at'] as String).toLocal(),
        respondedAt: j['responded_at'] == null
            ? null
            : DateTime.parse(j['responded_at'] as String).toLocal(),
        farmer: AccessParty.fromJson(j['farmer'] as Map<String, dynamic>),
        buyer: AccessParty.fromJson(j['buyer'] as Map<String, dynamic>),
      );
}

class AccessListPage {
  final int total;
  final List<AccessRequestInfo> items;
  const AccessListPage(this.total, this.items);
}

class FarmerDirectoryEntry {
  final int userId;
  final String name;
  final int? requestId;
  final String? requestStatus;
  final DateTime? requestedAt;

  const FarmerDirectoryEntry({
    required this.userId,
    required this.name,
    required this.requestId,
    required this.requestStatus,
    required this.requestedAt,
  });

  factory FarmerDirectoryEntry.fromJson(Map<String, dynamic> j) =>
      FarmerDirectoryEntry(
        userId: j['user_id'] as int,
        name: j['name'] as String,
        requestId: j['request_id'] as int?,
        requestStatus: j['request_status'] as String?,
        requestedAt: j['requested_at'] == null
            ? null
            : DateTime.parse(j['requested_at'] as String).toLocal(),
      );
}

class FarmerDirectoryPage {
  final int total;
  final List<FarmerDirectoryEntry> items;
  const FarmerDirectoryPage(this.total, this.items);
}

class AccessSummary {
  final int pendingIncoming;
  final int approvedBuyers;
  final int pendingOutgoing;
  final int approvedFarmers;

  const AccessSummary({
    this.pendingIncoming = 0,
    this.approvedBuyers = 0,
    this.pendingOutgoing = 0,
    this.approvedFarmers = 0,
  });

  factory AccessSummary.fromJson(Map<String, dynamic> j) => AccessSummary(
        pendingIncoming: (j['pending_incoming'] as num?)?.toInt() ?? 0,
        approvedBuyers: (j['approved_buyers'] as num?)?.toInt() ?? 0,
        pendingOutgoing: (j['pending_outgoing'] as num?)?.toInt() ?? 0,
        approvedFarmers: (j['approved_farmers'] as num?)?.toInt() ?? 0,
      );
}
