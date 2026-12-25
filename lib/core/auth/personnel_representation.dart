import 'package:flutter/widgets.dart';

class PersonnelRepresentationLauncher {
  const PersonnelRepresentationLauncher(this.open);
  final Future<void> Function(BuildContext context, String company, String employee, String reason) open;

  Future<void> openForEmployeeRow(BuildContext context, String company,
      Map<String, dynamic> row, String reason) {
    final employeeCompany = row['company_id'] ?? row['company'];
    if (employeeCompany is String &&
        employeeCompany.isNotEmpty &&
        employeeCompany != company) {
      throw StateError('رابطهٔ استخدامی به شرکت انتخاب‌شده تعلق ندارد.');
    }
    final employeeId = row['employee_id'] ?? row['name'];
    if (employeeId is! String || employeeId.trim().isEmpty) {
      throw StateError('شناسهٔ رابطهٔ استخدامی مشخص نیست.');
    }
    return open(context, company, employeeId, reason);
  }
}
