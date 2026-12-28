import 'package:asoud_erp/core/network/api_exception.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_task.dart';
import 'package:asoud_erp/features/workflows/domain/repositories/workflow_task_repository.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_tasks_cubit.dart';
import 'package:asoud_erp/features/workflows/presentation/cubit/workflow_instances_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements WorkflowTaskRepository, WorkflowPagedRepository {}

void main() {
  for (final kind in [ApiFailureKind.forbidden, ApiFailureKind.unauthenticated]) {
    test('task paging revocation clears previously visible rows: $kind', () async {
      final repository = _Repository();
      when(() => repository.isOfflinePreview).thenReturn(false);
      when(() => repository.getTasksPage()).thenAnswer((_) async => const WorkflowPage([
        WorkflowTask(id: 'T', instance: '', stage: '', title: 'private', status: 'Open'),
      ], nextCursor: '1'));
      when(() => repository.getTasksPage(cursor: '1')).thenThrow(ApiException(kind: kind, message: 'denied'));
      final cubit = WorkflowTasksCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.tasks, hasLength(1));
      await cubit.loadMore();
      expect(cubit.state.tasks, isEmpty);
      expect(cubit.state.nextCursor, isNull);
      expect(cubit.state.status, WorkflowTasksStatus.failure);
    });
    test('instance paging revocation clears previously visible rows: $kind', () async {
      final repository = _Repository();
      when(() => repository.isOfflinePreview).thenReturn(false);
      when(() => repository.getInstancesPage()).thenAnswer((_) async => const WorkflowPage([
        WorkflowInstanceSummary(id: 'I', subject: 'private', status: 'Running'),
      ], nextCursor: '1'));
      when(() => repository.getInstancesPage(cursor: '1')).thenThrow(ApiException(kind: kind, message: 'denied'));
      final cubit = WorkflowInstancesCubit(repository);
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state.instances, hasLength(1));
      await cubit.loadMore();
      expect(cubit.state.instances, isEmpty);
      expect(cubit.state.nextCursor, isNull);
      expect(cubit.state.status, WorkflowInstancesStatus.failure);
    });
  }
}
