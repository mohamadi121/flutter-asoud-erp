import 'dart:io';
import 'dart:ui' as ui;

import 'package:asoud_erp/core/theme/asoud_theme.dart';
import 'package:asoud_erp/features/workflows/domain/entities/workflow_definition.dart';
import 'package:asoud_erp/features/workflows/presentation/widgets/workflow_graph_canvas.dart';
import 'package:asoud_erp/features/workflows/presentation/widgets/workflow_graph_geometry.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _workflow = WorkflowDefinition(
    id: 'saved',
    code: 'saved',
    title: 'فرایند ذخیره‌شده',
    targetDoctype: 'ASOUD Workflow Request',
    status: WorkflowDefinitionStatus.inactive,
    isLocked: false,
    version: 3,
    stepsCount: 7,
    modified: null);

WorkflowStage node(WorkflowStageType type,
        {String? title, double x = 30, double y = 30}) =>
    WorkflowStage(
        id: type.name,
        key: type.name,
        type: type,
        title: title ?? type.name,
        sequence: type.index,
        configurationComplete: true,
        positionX: x,
        positionY: y);

Widget app(WorkflowDesign design,
        {ValueChanged<WorkflowStage>? open,
        ValueChanged<WorkflowTransition>? insert,
        ValueChanged<WorkflowTransition>? remove,
        void Function(WorkflowStage, WorkflowStage)? connect,
        void Function(String, double, double)? move,
        VoidCallback? moved}) =>
    MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AsoudTheme.light,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: Scaffold(
            body: WorkflowGraphCanvas(
                design: design,
                onOpenStage: open ?? (_) {},
                onMoveStage: move ?? (_, x, y) {},
                onMoveEnd: moved ?? () {},
                onInsertOnTransition: insert ?? (_) {},
                onRemoveTransition: remove,
                onCreateTransition: connect)));

void main() {
  test('nodeOverlaps flags a drop that covers another node', () {
    const size = Size(190, 118);
    final positions = {
      'a': Offset(0, 0),
      'b': Offset(400, 0),
    };
    // Directly on top of 'a'.
    expect(nodeOverlaps(Offset(10, 10), 'b', positions, nodeSize: size), isTrue);
    // Touching the edge is not an overlap.
    expect(nodeOverlaps(Offset(190, 0), 'b', positions, nodeSize: size), isFalse);
    // The moving node never collides with itself.
    expect(nodeOverlaps(Offset(0, 0), 'a', positions, nodeSize: size), isFalse);
    // Far away from both.
    expect(nodeOverlaps(Offset(800, 800), 'b', positions, nodeSize: size), isFalse);
  });

  setUpAll(() async {
    await (FontLoader('Vazirmatn')
          ..addFont(rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf')))
        .load();
    await (FontLoader('MaterialIcons')
          ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf')))
        .load();
  });
  testWidgets('existing saved titles wrap instead of being limited to one line',
      (tester) async {
    final task = node(WorkflowStageType.userTask,
        title: 'بررسی اطلاعات درخواست خرید واحد بازرگانی');
    await tester.pumpWidget(app(WorkflowDesign(
        workflow: _workflow, stages: [task], transitions: const [])));
    await tester.pumpAndSettle();
    final text = tester.widget<Text>(find.text(task.title));
    expect(text.maxLines, isNot(1));
    expect(text.overflow, isNot(TextOverflow.ellipsis));
    expect(tester.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 430.0]) {
    for (final type in WorkflowStageType.values) {
      testWidgets('$type remains tappable without overflow at $width RTL',
          (tester) async {
        tester.view.physicalSize = Size(width, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final saved = node(type, title: 'بررسی و ثبت اطلاعات درخواست');
        final design = WorkflowDesign(
            workflow: _workflow, stages: [saved], transitions: const []);
        WorkflowStage? opened;
        await tester.pumpWidget(app(design,
            open: (stage) => opened = stage));
        await tester.pumpAndSettle();
        await tester.tap(find.text(saved.title));
        await tester.pumpAndSettle();
        expect(opened, same(saved));
        // No connect callback is wired in this case, so the handle is hidden.
        expect(find.byIcon(Icons.route_rounded), findsNothing);
        expect(design.stages.single, same(saved));
        expect(design.transitions, isEmpty);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'transition chain retains its edge and offers the existing insertion callback',
      (tester) async {
    final start = node(WorkflowStageType.start, x: 30, y: 30);
    final end = node(WorkflowStageType.end, x: 30, y: 260);
    final edge = WorkflowTransition(
        id: 'original', fromStage: start.id, toStage: end.id, label: 'ادامه');
    final design = WorkflowDesign(
        workflow: _workflow, stages: [start, end], transitions: [edge]);
    WorkflowTransition? inserted;
    await tester.pumpWidget(app(design, insert: (route) => inserted = route));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.link_rounded));
    await tester.pumpAndSettle();
    expect(find.text('− حذف مسیر'), findsOneWidget);
    expect(find.text('اتصال به مرحله موجود'), findsNothing);
    await tester.tap(find.text('+ افزودن مرحله'));
    await tester.pumpAndSettle();
    expect(inserted, same(edge));
    expect(design.transitions.single, same(edge));
    expect(start.positionY, 30);
    expect(end.positionY, 260);
    expect(tester.takeException(), isNull);
  });

  testWidgets('path chain has only add and delete and delete keeps native edge identity', (tester) async {
    final start = node(WorkflowStageType.start, x: 30, y: 30);
    final end = node(WorkflowStageType.end, x: 30, y: 260);
    final edge = WorkflowTransition(id: 'native-edge', fromStage: start.id, toStage: end.id, label: 'ادامه');
    WorkflowTransition? removed;
    await tester.pumpWidget(app(WorkflowDesign(workflow: _workflow, stages: [start, end], transitions: [edge]),
        remove: (value) => removed = value));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.route_rounded), findsNothing);
    await tester.tap(find.byIcon(Icons.link_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(PopupMenuItem<String>), findsNWidgets(2));
    await tester.tap(find.text('− حذف مسیر'));
    await tester.pumpAndSettle();
    expect(removed, same(edge));
    expect(tester.takeException(), isNull);
  });

  testWidgets('drag retains original stage identity and commit callback',
      (tester) async {
    final task = node(WorkflowStageType.userTask, title: 'بررسی درخواست');
    final design = WorkflowDesign(
        workflow: _workflow, stages: [task], transitions: const []);
    String? moving;
    var committed = false;
    await tester.pumpWidget(app(design,
        move: (id, x, y) => moving = id, moved: () => committed = true));
    await tester.pumpAndSettle();
    await tester.timedDrag(find.text(task.title), const Offset(60, 40),
        const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(moving, task.id);
    expect(committed, isTrue);
    expect(task.positionX, 30);
    expect(task.positionY, 30);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging from a node handle onto another node creates a route',
      (tester) async {
    final from = node(WorkflowStageType.userTask, title: 'مرحله مبدأ', x: 30, y: 30);
    final to = node(WorkflowStageType.approval, title: 'مرحله مقصد', x: 30, y: 300);
    final design = WorkflowDesign(
        workflow: _workflow, stages: [from, to], transitions: const []);
    (WorkflowStage, WorkflowStage)? created;
    await tester.pumpWidget(app(design,
        connect: (a, b) => created = (a, b)));
    await tester.pumpAndSettle();

    // The source node shows a connect handle; the target (approval) does too.
    expect(find.byKey(ValueKey('workflow-connect-handle-${from.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('workflow-connect-handle-${to.id}')), findsOneWidget);

    // Drag from the source handle onto the target node.
    final handle = find.byKey(ValueKey('workflow-connect-handle-${from.id}'));
    final targetCenter = tester.getCenter(find.text(to.title));
    final start = tester.getCenter(handle);
    await tester.timedDrag(
        handle, targetCenter - start, const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(created, isNotNull);
    expect(created!.$1, same(from));
    expect(created!.$2, same(to));
    expect(tester.takeException(), isNull);
  });

  testWidgets('dropping the connect handle on empty space creates no route',
      (tester) async {
    final from = node(WorkflowStageType.userTask, title: 'مرحله مبدأ', x: 30, y: 30);
    final to = node(WorkflowStageType.approval, title: 'مرحله مقصد', x: 30, y: 300);
    final design = WorkflowDesign(
        workflow: _workflow, stages: [from, to], transitions: const []);
    var created = 0;
    await tester.pumpWidget(app(design, connect: (_, __) => created++));
    await tester.pumpAndSettle();

    final handle = find.byKey(ValueKey('workflow-connect-handle-${from.id}'));
    // Drop far to the right, away from any node.
    await tester.timedDrag(
        handle, const Offset(900, 0), const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    expect(created, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets('end node has no connect handle', (tester) async {
    final end = node(WorkflowStageType.end, title: 'پایان', x: 30, y: 30);
    final design = WorkflowDesign(
        workflow: _workflow, stages: [end], transitions: const []);
    await tester.pumpWidget(app(design, connect: (_, __) {}));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('workflow-connect-handle-${end.id}')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('rendered connect handle uses the route icon, not the link icon',
      (tester) async {
    final from = node(WorkflowStageType.userTask, title: 'مرحله مبدأ', x: 30, y: 30);
    final design = WorkflowDesign(
        workflow: _workflow, stages: [from], transitions: const []);
    await tester.pumpWidget(app(design, connect: (_, __) {}));
    await tester.pumpAndSettle();

    final handle = find.byKey(ValueKey('workflow-connect-handle-${from.id}'));
    expect(handle, findsOneWidget);
    expect(find.descendant(of: handle, matching: find.byIcon(Icons.route_rounded)),
        findsOneWidget);
    expect(find.descendant(of: handle, matching: find.byIcon(Icons.add_link_rounded)),
        findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dragging a node onto another stops at the boundary, never covering it',
      (tester) async {
    final a = node(WorkflowStageType.start, x: 30, y: 30);
    final b = node(WorkflowStageType.userTask, x: 500, y: 30);
    final design = WorkflowDesign(
        workflow: _workflow, stages: [a, b], transitions: const []);
    final moves = <(String, double, double)>[];
    // Mirror the real designer: each committed move rebuilds the canvas so the
    // next pan delta is measured from the new position.
    await tester.pumpWidget(MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AsoudTheme.light,
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: StatefulBuilder(builder: (context, setState) => Scaffold(
            body: WorkflowGraphCanvas(
                design: design,
                onOpenStage: (_) {},
                onMoveStage: (id, x, y) {
                  moves.add((id, x, y));
                  for (var i = 0; i < design.stages.length; i++) {
                    if (design.stages[i].id == id) {
                      design.stages[i] = design.stages[i]
                          .copyWith(positionX: x, positionY: y);
                    }
                  }
                  setState(() {});
                },
                onMoveEnd: () {},
                onInsertOnTransition: (_) {})))));
    await tester.pumpAndSettle();
    // Drag 'b' far left, straight onto 'a'.
    await tester.timedDrag(find.text(b.title), const Offset(-470, 0),
        const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    // The last committed position of 'b' must not cover 'a'.
    final lastB = moves.lastWhere((m) => m.$1 == b.id);
    final bRect = Offset(lastB.$2, lastB.$3) & WorkflowGraphCanvas.nodeSize;
    final aRect = Offset(a.positionX, a.positionY) & WorkflowGraphCanvas.nodeSize;
    expect(bRect.overlaps(aRect), isFalse,
        reason: 'b must stop before covering a');
    expect(tester.takeException(), isNull);
  });

  testWidgets('renders the real canvas with all seven shapes for visual review',
      (tester) async {
    const titles = [
      'شروع',
      'اقدام کاربر',
      'تأیید یا رد',
      'شرط و مسیر',
      'اقدام خودکار',
      'انتظار و زمان‌بندی',
      'پایان فرایند'
    ];
    final stages = [
      for (var i = 0; i < WorkflowStageType.values.length; i++)
        node(WorkflowStageType.values[i],
            title: titles[i], x: i.isEven ? 20 : 260, y: 20 + (i ~/ 2) * 175.0)
    ];
    tester.view.physicalSize = const Size(390, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('capture-nodes'),
        child: app(WorkflowDesign(
            workflow: _workflow, stages: stages, transitions: const []))));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workflow-node-start')), findsOneWidget);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_WORKFLOW_NODES')) {
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('capture-nodes')));
        final picture = await boundary.toImage(pixelRatio: 2);
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        await File('build/workflow-node-shapes.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        picture.dispose();
      });
    }
  });

  testWidgets(
      'saved approval branches render together without modifying the graph',
      (tester) async {
    final approval =
        node(WorkflowStageType.approval, title: 'تأیید درخواست', x: 200, y: 40);
    final targets = [
      for (var i = 0; i < 3; i++)
        WorkflowStage(
            id: 'target-$i',
            key: 'target-$i',
            type: WorkflowStageType.userTask,
            title: ['ادامه فرایند', 'بررسی رد', 'اصلاح درخواست'][i],
            sequence: i + 1,
            configurationComplete: true,
            positionX: [400.0, 0.0, 200.0][i],
            positionY: [260.0, 260.0, 440.0][i])
    ];
    final edges = [
      for (var i = 0; i < 3; i++)
        WorkflowTransition(
            id: 'saved-edge-$i',
            fromStage: approval.id,
            toStage: targets[i].id,
            condition: {
              'action': ['Approve', 'Reject', 'Return'][i]
            })
    ];
    final design = WorkflowDesign(
        workflow: _workflow,
        stages: [approval, ...targets],
        transitions: edges);
    tester.view.physicalSize = const Size(390, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(RepaintBoundary(
        key: const ValueKey('capture-routes'), child: app(design)));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.link_rounded), findsNWidgets(3));
    expect(design.transitions, edges);
    expect(tester.takeException(), isNull);
    if (const bool.fromEnvironment('CAPTURE_WORKFLOW_NODES')) {
      await tester.runAsync(() async {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('capture-routes')));
        final picture = await boundary.toImage(pixelRatio: 2);
        final bytes = await picture.toByteData(format: ui.ImageByteFormat.png);
        await File('build/workflow-node-routes.png')
            .writeAsBytes(bytes!.buffer.asUint8List());
        picture.dispose();
      });
    }
  });

  testWidgets(
      'an approval with three saved routes draws three labelled edges, none ending on the plus',
      (tester) async {
    final approval =
        node(WorkflowStageType.approval, title: 'تأیید درخواست', x: 155, y: 215);
    final start = node(WorkflowStageType.start, title: 'شروع', x: 155, y: 40);
    final task =
        node(WorkflowStageType.userTask, title: 'ادامه فرایند', x: 155, y: 390);
    final end = node(WorkflowStageType.end, title: 'پایان', x: 155, y: 565);
    final edges = [
      WorkflowTransition(id: 'e-approve', fromStage: approval.id, toStage: task.id,
          condition: {'action': 'Approve'}),
      WorkflowTransition(id: 'e-reject', fromStage: approval.id, toStage: end.id,
          condition: {'action': 'Reject'}),
      WorkflowTransition(id: 'e-return', fromStage: approval.id, toStage: start.id,
          condition: {'action': 'Return'}),
    ];
    final design = WorkflowDesign(
        workflow: _workflow,
        stages: [start, approval, task, end],
        transitions: edges);
    tester.view.physicalSize = const Size(390, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(design));
    await tester.pumpAndSettle();
    // Route controls replaced the obsolete plus-only controls intentionally.
    expect(find.byIcon(Icons.link_rounded), findsNWidgets(3));
    for (final edge in edges) {
      expect(find.byKey(ValueKey('workflow-path-${edge.id}')), findsOneWidget);
    }
    expect(tester.takeException(), isNull);

    final positions = {
      for (final stage in design.stages)
        stage.id: Offset(stage.positionX, stage.positionY)
    };
    final stages = {for (final stage in design.stages) stage.id: stage};
    final outgoing = <String, List<WorkflowTransition>>{};
    for (final edge in edges) {
      outgoing.putIfAbsent(edge.fromStage, () => []).add(edge);
    }
    final actions = <String>{};
    for (final edge in edges) {
      final geometry = WorkflowGraphGeometry.edge(
          from: stages[edge.fromStage]!,
          to: stages[edge.toStage]!,
          fromPosition: positions[edge.fromStage]!,
          toPosition: positions[edge.toStage]!,
          transition: edge,
          outgoing: outgoing[edge.fromStage]!,
          nodeSize: WorkflowGraphCanvas.nodeSize);
      // Each saved route is its own labelled edge.
      expect(geometry.action, isNotNull);
      actions.add(geometry.action!);
      // The edge ends on the target shape border, not inside it.
      final target = stages[edge.toStage]!;
      final local = geometry.end - positions[edge.toStage]!;
      final toCenter = (Offset.zero & WorkflowGraphCanvas.nodeSize).center - local;
      final dir = toCenter / toCenter.distance;
      final shape = WorkflowGraphGeometry.shape(target.type, WorkflowGraphCanvas.nodeSize);
      expect(shape.contains(local + dir * 1), isTrue,
          reason: '${edge.id} must end on the ${target.type} border');
      expect(shape.contains(local - dir * 1), isFalse,
          reason: '${edge.id} must not end inside the ${target.type}');
      // The "+" insert button sits at the edge midpoint, never at an endpoint.
      expect((geometry.middle - geometry.start).distance, greaterThan(20),
          reason: '${edge.id} start must not be the plus button');
      expect((geometry.middle - geometry.end).distance, greaterThan(20),
          reason: '${edge.id} end must not be the plus button');
    }
    expect(actions, {'Approve', 'Reject', 'Return'});
  });

  testWidgets(
      'a stage added after an unpositioned start shares its column and sits below it',
      (tester) async {
    // Model the fixed backend's add_workflow_stage output: Start is stored
    // with no positions at all (0,0, sequence 0) and the added User Task is
    // stored at position_x 155, position_y 215 (= 40 + 0*175 + 175, sequence 1).
    final start = WorkflowStage(
        id: 'start',
        key: 'start',
        type: WorkflowStageType.start,
        title: 'شروع',
        sequence: 0,
        configurationComplete: true,
        positionX: 0,
        positionY: 0);
    final added = WorkflowStage(
        id: 'added',
        key: 'added',
        type: WorkflowStageType.userTask,
        title: 'اقدام کاربر',
        sequence: 1,
        configurationComplete: true,
        positionX: 155,
        positionY: 215);
    final design = WorkflowDesign(
        workflow: _workflow,
        stages: [start, added],
        transitions: const [
          WorkflowTransition(
              id: 'e', fromStage: 'start', toStage: 'added', label: 'ادامه')
        ]);
    await tester.pumpWidget(app(design));
    await tester.pumpAndSettle();

    final startPos = _nodePosition(tester, 'start');
    final addedPos = _nodePosition(tester, 'added');
    // The new stage stays in the same column as the stage it follows.
    expect(addedPos.left, startPos.left,
        reason: 'a stage added after another should share its column');
    // And it sits below it, not beside or above it.
    expect(addedPos.top, greaterThan(startPos.top!),
        reason: 'a stage added after another should sit below it');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'a stage added after a user-positioned stage shares its column and sits below it',
      (tester) async {
    // The previous stage was dragged by the user to (420, 300); the backend
    // stores the added stage at (420, 475) — same column, one row below.
    final previous = WorkflowStage(
        id: 'previous',
        key: 'previous',
        type: WorkflowStageType.userTask,
        title: 'مرحله قبلی',
        sequence: 0,
        configurationComplete: true,
        positionX: 420,
        positionY: 300);
    final added = WorkflowStage(
        id: 'added',
        key: 'added',
        type: WorkflowStageType.userTask,
        title: 'اقدام کاربر',
        sequence: 1,
        configurationComplete: true,
        positionX: 420,
        positionY: 475);
    final design = WorkflowDesign(
        workflow: _workflow,
        stages: [previous, added],
        transitions: const [
          WorkflowTransition(
              id: 'e', fromStage: 'previous', toStage: 'added', label: 'ادامه')
        ]);
    await tester.pumpWidget(app(design));
    await tester.pumpAndSettle();

    final previousPos = _nodePosition(tester, 'previous');
    final addedPos = _nodePosition(tester, 'added');
    expect(addedPos.left, previousPos.left,
        reason: 'a stage added after a user-positioned stage should share its column');
    expect(addedPos.top, greaterThan(previousPos.top!),
        reason: 'a stage added after a user-positioned stage should sit below it');
    expect(tester.takeException(), isNull);
  });
}

/// The node's [Positioned] is the direct parent of the keyed GestureDetector,
/// so walking up from the node key reaches the canvas's own x coordinate.
Positioned _nodePosition(WidgetTester tester, String stageId) {
  final element = tester.element(find.byKey(ValueKey('workflow-node-$stageId')));
  Positioned? positioned;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget is Positioned) {
      positioned = ancestor.widget as Positioned;
      return false;
    }
    return true;
  });
  return positioned!;
}
