import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sanad/workers/worker_profile.dart';
import 'package:sanad/workers/worker_profile_page.dart';
import 'package:sanad/workers/worker_repository.dart';

class _FakeProfileSink implements WorkerProfileSink {
  final saved = <WorkerProfileDraft>[];

  @override
  Future<void> saveProfile(WorkerProfileDraft profile) async {
    saved.add(profile);
  }
}

class _FakeProfileSource implements WorkerProfileSource {
  _FakeProfileSource(this.result, {this.error});

  final WorkerProfileDraft? result;
  Object? error;
  int loadCount = 0;

  @override
  Future<WorkerProfileDraft?> loadProfile(String userId) async {
    loadCount++;
    if (error != null) throw error!;
    return result;
  }
}

Future<void> _pump(
  WidgetTester tester, {
  required WorkerProfileSink sink,
  required WorkerProfileSource loader,
}) {
  return tester.pumpWidget(
    MaterialApp(
      home: WorkerProfilePage(
        repository: sink,
        userId: 'worker-1',
        profileLoader: loader,
      ),
    ),
  );
}

void main() {
  testWidgets('reopening prefills previously saved data', (tester) async {
    final saved = WorkerProfileDraft(
      userId: 'worker-1',
      bio: 'فني سباكة بخبرة مجال الصيانة',
      yearsExperience: 7,
      gender: 'male',
      hasTools: true,
      hasTransport: true,
    );
    await _pump(
      tester,
      sink: _FakeProfileSink(),
      loader: _FakeProfileSource(saved),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('worker_profile_loading')), findsNothing);
    expect(find.text('فني سباكة بخبرة مجال الصيانة'), findsOneWidget);
    expect(find.text('7'), findsOneWidget);

    // حفظ الملف يعمل بعد التحميل دون تأثر.
    await tester.tap(find.text('حفظ الملف وإرساله للمراجعة'));
    await tester.pumpAndSettle();
  });

  testWidgets('profile load failure shows retry and recovers', (tester) async {
    final loader = _FakeProfileSource(null, error: Exception('offline'));
    final sink = _FakeProfileSink();
    await _pump(tester, sink: sink, loader: loader);
    await tester.pumpAndSettle();

    expect(
      find.byKey(const Key('worker_profile_reload_error')),
      findsOneWidget,
    );
    expect(find.byKey(const Key('worker_profile_reload')), findsOneWidget);

    loader.error = null;
    await tester.tap(find.byKey(const Key('worker_profile_reload')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('worker_profile_reload_error')), findsNothing);
  });

  test('saved rows parse safely with missing columns', () {
    final draft = WorkerProfileDraft.fromRow({
      'user_id': 'worker-1',
      'bio': null,
      'years_experience': null,
      'gender': null,
    });
    expect(draft.bio, '');
    expect(draft.yearsExperience, 0);
    expect(draft.gender, 'male');
    expect(draft.hasTools, isFalse);
  });
}
