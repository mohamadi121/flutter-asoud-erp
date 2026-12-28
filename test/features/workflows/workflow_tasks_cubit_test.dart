import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/core/utils/failure_message.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_definition.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_tasks_cubit.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_task_detail_cubit.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_instances_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repository implements WorkflowTaskRepository {
  var instances = const <WorkflowInstanceSummary>[];
  Object? failure;

  @override
  Future<List<WorkflowInstanceSummary>> getMyInstances(
          {String? status}) async {
    if (failure != null) throw failure!;
    return instances;
  }

  @override
  Future<WorkflowInstanceDetail> getInstance(String instance) async =>
      throw UnimplementedError();
  var completed = '';
  var lastStatus = '';
  String? comment;
  WorkflowTaskDetail? taskDetail;
  @override
  bool get isOfflinePreview => true;

  @override
  Future<List<WorkflowTask>> getMyTasks({String status = 'Open', String? company, bool allOffices = false}) async {
    lastStatus = status;
    if (failure != null) throw failure!;
    return completed.isEmpty && status == 'Open'
        ? const [
            WorkflowTask(
              id: 'TASK-1',
              instance: 'INSTANCE-1',
              stage: 'STAGE-1',
              title: 'بررسی درخواست',
              status: 'Open',
            ),
          ]
        : const [];
  }

  @override
  Future<void> completeTask({
    required String task,
    required String action,
    String? comment,
    Map<String, dynamic> response = const {},
  }) async {
    completed = '$task:$action';
    this.comment = comment;
  }

  @override
  Future<WorkflowTaskDetail> getTask(String task) async => taskDetail ?? WorkflowTaskDetail(
        task: (await getMyTasks()).single,
        stageType: 'User Task',
        allowReturn: true,
        fields: const [
          WorkflowFormFieldDefinition(
              key: 'title', label: 'عنوان', type: 'Short Text', required: true),
        ],
      );

  @override
  Future<void> saveDraft(String task, Map<String, dynamic> values) async {}

  @override
  Future<String> uploadAttachment({
    required String task,
    required String filename,
    required List<int> bytes,
  }) async =>
      'local://$filename';
}

void main() {
  for (final kind in [ApiFailureKind.forbidden, ApiFailureKind.unauthenticated, ApiFailureKind.conflict]) {
    test('security reload clears private task values: $kind', () async {
      final repository = _Repository();
      final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
      addTearDown(cubit.close);
      await cubit.load();
      cubit.setValues({'private': 'secret'});
      cubit.setSupplementaryValues({'private': 'secret'});
      repository.failure = ApiException(kind: kind, message: 'اجازه دسترسی ندارید');
      await cubit.load();
      expect(cubit.state.detail, isNull);
      expect(cubit.state.values, isEmpty);
      expect(cubit.state.supplementaryValues, isEmpty);
      expect(await cubit.submit('Approve'), isFalse);
      expect(repository.completed, isEmpty);
    });
  }

  test('ordinary approval keeps the entered comment', () async {
    final repository = _Repository()..taskDetail = const WorkflowTaskDetail(
      task: WorkflowTask(id: 'TASK-1', instance: 'INSTANCE-1', stage: 'STAGE-1',
        title: 'بررسی', status: 'Open'), stageType: 'Approval');
    final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
    addTearDown(cubit.close);
    await cubit.load();
    expect(await cubit.submit('Approve', comment: 'توضیح تأیید'), isTrue);
    expect(repository.comment, 'توضیح تأیید');
  });

  test('validation failure preserves supplementary draft and offline state', () async {
    final cubit = WorkflowTaskDetailCubit(_Repository(), 'TASK-1');
    addTearDown(cubit.close);
    await cubit.load();
    cubit.setSupplementaryValues({'note': 'unsaved', 'file': 'private-file'});
    expect(await cubit.submit('Complete'), isFalse);
    expect(cubit.state.supplementaryValues,
        {'note': 'unsaved', 'file': 'private-file'});
    expect(cubit.state.offline, isTrue);
  });

  for (final table in [false, true]) {
    test('attachment upload preserves supplementary values (table=$table)', () async {
      final cubit = WorkflowTaskDetailCubit(_Repository(), 'TASK-1');
      addTearDown(cubit.close);
      await cubit.load();
      cubit.setValue('title', 'draft');
      cubit.setSupplementaryValues({'note': 'unsaved'});
      final states = <WorkflowTaskDetailState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      if (table) {
        expect(await cubit.uploadTableAttachment('a.pdf', [1]), 'local://a.pdf');
      } else {
        await cubit.setAttachment('attachment', 'a.pdf', [1]);
        expect(cubit.state.values['attachment'], 'local://a.pdf');
      }
      await Future<void>.delayed(Duration.zero);
      expect(states, isNotEmpty);
      for (final state in states) {
        expect(state.supplementaryValues, {'note': 'unsaved'});
        expect(state.values['title'], 'draft');
        expect(state.offline, isTrue);
      }
    });
  }

  for (final fail in [false, true]) {
    test('reload preserves unsaved fields and attachments (failure=$fail)', () async {
      final repository = _Repository();
      final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
      addTearDown(cubit.close);
      await cubit.load();
      final detail = cubit.state.detail;
      cubit.setValues({'title': 'draft', 'attachment': 'private-file'});
      cubit.setSupplementaryValues({'note': 'unsaved'});
      if (fail) repository.failure = const ApiException.protocol();
      await cubit.load();
      expect(cubit.state.values, {'title': 'draft', 'attachment': 'private-file'});
      expect(cubit.state.supplementaryValues, {'note': 'unsaved'});
      expect(cubit.state.detail, detail);
      expect(cubit.state.offline, isTrue);
      expect(cubit.state.status, fail
          ? WorkflowTaskDetailStatus.failure : WorkflowTaskDetailStatus.ready);
    });
  }

  test('کارتابل فقط کارهای تخصیص‌یافته را بارگذاری می‌کند', () async {
    final repository = _Repository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load();
    expect(cubit.state.tasks.single.id, 'TASK-1');
    expect(cubit.state.offline, isTrue);
    await cubit.close();
  });

  test('فیلتر انتخاب‌شده برای دریافت وضعیت درست به مخزن ارسال می‌شود',
      () async {
    final repository = _Repository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load('Completed');
    expect(repository.lastStatus, 'Completed');
    expect(cubit.state.filter, 'Completed');
    expect(cubit.state.tasks, isEmpty);
    await cubit.close();
  });

  test('تکمیل کار به repository ارسال و کارتابل تازه‌سازی می‌شود', () async {
    final repository = _Repository();
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load();
    await cubit.complete(cubit.state.tasks.single, 'Complete');
    expect(repository.completed, 'TASK-1:Complete');
    expect(cubit.state.tasks, isEmpty);
    await cubit.close();
  });

  test('فرم مرحله بدون فیلد اجباری ارسال نمی‌شود', () async {
    final repository = _Repository();
    final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
    await cubit.load();
    expect(await cubit.submit('Complete'), isFalse);
    expect(repository.completed, isEmpty);
    cubit.setValue('title', 'درخواست خرید');
    expect(await cubit.submit('Complete'), isTrue);
    expect(repository.completed, 'TASK-1:Complete');
    await cubit.close();
  });

  test('مبلغ مرحله با درخواست مقایسه می‌شود و کاهش علت می‌خواهد', () async {
    final repository = _Repository()
      ..taskDetail = WorkflowTaskDetail(
        task: const WorkflowTask(id: 'TASK-1', instance: 'I', stage: 'S', title: 'بررسی', status: 'Open'),
        stageType: 'Approval',
        requestValues: const {'requested': 100},
        fields: const [
          WorkflowFormFieldDefinition(key: 'approved', label: 'مبلغ مصوب', type: 'Currency',
            maxFromRequest: 'requested', minValueExclusive: 0,
            reasonRequiredIfLessThan: 'requested', reasonField: 'reason'),
          WorkflowFormFieldDefinition(key: 'reason', label: 'علت کاهش', type: 'Long Text'),
        ],
      );
    final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
    await cubit.load();
    cubit.setValue('approved', 0);
    expect(cubit.validate(), contains('بیشتر'));
    cubit.setValue('approved', 120);
    expect(cubit.validate(), contains('بیشتر باشد'));
    cubit.setValue('approved', 80);
    expect(cubit.validate(), contains('علت کاهش'));
    cubit.setValue('reason', 'بودجه محدود است');
    expect(cubit.validate(), isNull);
    await cubit.close();
  });

  test('بازگشت برای اصلاح به تکمیل فیلدهای مرحله وابسته نیست', () async {
    final repository = _Repository();
    final cubit = WorkflowTaskDetailCubit(repository, 'TASK-1');
    await cubit.load();
    expect(await cubit.submit('Return', comment: 'عنوان اصلاح شود'), isTrue);
    expect(repository.completed, 'TASK-1:Return');
    expect(repository.comment, 'عنوان اصلاح شود');
    await cubit.close();
  });

  test('ارسال‌شده‌های من مرحله جاری و مسئول را بارگذاری می‌کند', () async {
    final repository = _Repository()
      ..instances = const [
        WorkflowInstanceSummary(
          id: 'INSTANCE-1',
          subject: 'درخواست خرید لپ‌تاپ',
          status: 'Running',
          currentStageTitle: 'تأیید مدیر',
          currentAssignees: ['manager@example.com'],
        ),
      ];
    final cubit = WorkflowInstancesCubit(repository);
    await cubit.load();
    expect(cubit.state.status, WorkflowInstancesStatus.ready);
    expect(cubit.state.instances.single.currentStageTitle, 'تأیید مدیر');
    expect(cubit.state.instances.single.currentAssignees.single,
        'manager@example.com');
    expect(cubit.state.offline, isTrue);
    await cubit.close();
  });

  test('خطای کارتابل به متن فارسی تبدیل می‌شود و متن خام فنی ندارد', () async {
    final repository = _Repository()
      ..failure =
          const ApiException(kind: ApiFailureKind.forbidden, message: 'x');
    final cubit = WorkflowTasksCubit(repository);
    await cubit.load();
    expect(cubit.state.status, WorkflowTasksStatus.failure);
    expect(cubit.state.message, forbiddenFailureMessage);
    expect(cubit.state.message, isNot(contains('ApiException')));
    expect(failureCanRetry(cubit.state.message), isFalse);
    await cubit.close();
  });

  test('خطای ارسال‌شده‌های من متن فارسی و قابل‌تلاش‌دوباره است', () async {
    final repository = _Repository()..failure = StateError('boom');
    final cubit = WorkflowInstancesCubit(repository);
    await cubit.load();
    expect(cubit.state.status, WorkflowInstancesStatus.failure);
    expect(cubit.state.message, contains('دوباره'));
    expect(cubit.state.message, isNot(contains('ApiException')));
    await cubit.close();
  });
}
