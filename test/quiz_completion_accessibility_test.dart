import 'package:accountant_academy_dynamic/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> sampleLesson() => {
      'title': 'درس تجريبي',
      'code': 'A-1',
      'summary': ['ملخص الدرس'],
      'longExplanation': ['نص الشرح'],
      'questions': [
        for (final n in [1, 2, 3])
          {
            'q': 'السؤال رقم $n: أي إجابة تطابق الحالة الواردة في هذا المثال؟',
            'options': ['الخيار الأول للسؤال $n', 'الخيار الثاني للسؤال $n'],
            'answer': 0,
            'explanation': 'هذا هو الشرح المحفوظ للسؤال $n ولا يتغير.',
          },
      ],
    };

double contrastOf(WidgetTester tester, Finder text) {
  final ink = tester.widget<Text>(text).style!.color!;
  Color? surface;
  tester.element(text).visitAncestorElements((element) {
    if (element.widget
        case Container(decoration: BoxDecoration(color: final color?))) {
      surface = color;
      return false;
    }
    return true;
  });
  final first = ink.computeLuminance(), second = surface!.computeLuminance();
  return (first > second
      ? (first + .05) / (second + .05)
      : (second + .05) / (first + .05));
}

void main() {
  for (final brightness in Brightness.values) {
    testWidgets(
        '320px RTL $brightness quiz shows the score immediately and explains each answer',
        (tester) async {
      tester.view.physicalSize = const Size(320, 620);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.7;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final sounds = <Object?>[];
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'SystemSound.play') sounds.add(call.arguments);
        return null;
      });
      addTearDown(() =>
          messenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: brightness == Brightness.light
              ? const ColorScheme.light(
                  primary: Color(0xFF0F3D56),
                  secondary: Color(0xFF00A6A6),
                  tertiary: Color(0xFFE1A83A),
                  surface: Color(0xFFF4F7F8),
                )
              : ColorScheme.fromSeed(
                  seedColor: const Color(0xFF0F3D56),
                  brightness: Brightness.dark,
                ),
        ),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: brightness == Brightness.dark,
          ),
          child: child!,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: LessonPage(lesson: sampleLesson()),
        ),
      ));
      for (final label in ['ملخص', 'شرح', 'اختبار']) {
        expect(tester.getSize(find.text(label)).height, lessThan(38),
            reason: 'the Arabic section name should not split across lines');
      }
      await tester.tap(find.text('اختبار').hitTestable());
      await tester.pumpAndSettle();

      final list = find
          .descendant(
              of: find.byType(QuizView), matching: find.byType(Scrollable))
          .first;
      final finish =
          find.widgetWithText(FilledButton, 'إنهاء الاختبار وعرض الشرح');
      Future<void> reveal(Finder finder) async {
        await tester.dragUntilVisible(
            finder.hitTestable(), list, const Offset(0, -150));
        await tester.pumpAndSettle();
      }

      for (final (question, option) in [
        (1, 'الأول'),
        (2, 'الثاني'),
        (3, 'الأول')
      ]) {
        final choice = find.text('الخيار $option للسؤال $question');
        await reveal(choice);
        await tester.tap(choice);
        await tester.pumpAndSettle();
      }

      await reveal(finish);
      expect(find.text('نتيجتك: 2 من 3'), findsNothing);
      final submit = tester.widget<FilledButton>(finish).onPressed!;
      await tester.tap(finish);
      submit(); // A queued second activation must not replay completion.
      await tester.pumpAndSettle();
      final result = find.text('نتيجتك: 2 من 3');
      expect(result.hitTestable(), findsOneWidget);
      expect(
        find.ancestor(
          of: result,
          matching: find.byWidgetPredicate((widget) =>
              widget is Semantics &&
              widget.properties.header == true &&
              widget.properties.liveRegion == true),
        ),
        findsOneWidget,
      );
      expect(find.text('نتيجتك: ٢ من ٣'), findsNothing);
      expect(contrastOf(tester, find.text('نتيجتك: 2 من 3')),
          greaterThanOrEqualTo(4.5));
      expect(find.textContaining('س1:'), findsOneWidget);
      expect(find.textContaining('س١:'), findsNothing);
      final correct = find.text('إجابتك صحيحة').first;
      await reveal(correct);
      expect(contrastOf(tester, correct), greaterThanOrEqualTo(4.5));
      expect(sounds.where((sound) => sound == 'SystemSoundType.alert'),
          hasLength(1));
      expect(find.text('إنهاء الاختبار وعرض الشرح'), findsNothing);

      final review = find.text('إجابتك غير صحيحة');
      await reveal(review);
      expect(review, findsOneWidget);
      expect(contrastOf(tester, review), greaterThanOrEqualTo(4.5));
      expect(find.textContaining('هذا هو الشرح المحفوظ للسؤال 2 ولا يتغير.'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
