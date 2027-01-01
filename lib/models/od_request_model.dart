import 'package:cloud_firestore/cloud_firestore.dart';

class ODRequest {
  final String id;
  final String studentUid;
  final String studentName;
  final String registerNo;
  final String className;
  final String mentorUid;
  final String reason;
  final String date;
  final List<int> periods;
  final String mentorStatus;
  final String deanStatus;
  final String status;

  const ODRequest({
    required this.id,
    required this.studentUid,
    required this.studentName,
    required this.registerNo,
    required this.className,
    required this.mentorUid,
    required this.reason,
    required this.date,
    required this.periods,
    required this.mentorStatus,
    required this.deanStatus,
    required this.status,
  });

  bool get fullyApproved =>
      mentorStatus == 'Approved' && deanStatus == 'Approved';

  factory ODRequest.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data()!;

    return ODRequest(
      id: document.id,
      studentUid: data['studentUid'] as String,
      studentName: data['studentName'] as String,
      registerNo: data['registerNo'] as String,
      className: data['className'] as String,
      mentorUid: data['mentorUid'] as String,
      reason: data['reason'] as String,
      date: data['date'] as String,
      periods: List<int>.from(data['periods'] as List),
      mentorStatus: data['mentorStatus'] as String,
      deanStatus: data['deanStatus'] as String,
      status: data['status'] as String,
    );
  }
}
