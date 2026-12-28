import 'package:equatable/equatable.dart';

class WorkflowNotification extends Equatable {
  const WorkflowNotification({
    required this.id,
    required this.title,
    this.message = '',
    this.instance = '',
    this.documentType = 'ASOUD Workflow Instance',
    this.company = '',
    this.target = const {},
    this.isRead = false,
    this.createdAt,
    this.localOnly = false,
  });

  final String id, title, message, instance, documentType, company;
  final Map<String, dynamic> target;
  final bool isRead, localOnly;
  final DateTime? createdAt;

  WorkflowNotification copyWith({bool? isRead}) => WorkflowNotification(
        id: id,
        title: title,
        message: message,
        instance: instance,
        documentType: documentType, company: company, target: target,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
        localOnly: localOnly,
      );

  @override
  List<Object?> get props =>
      [id, title, message, instance, documentType, company, target, isRead, createdAt, localOnly];
}
