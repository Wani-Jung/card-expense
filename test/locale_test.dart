import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

// 2.1.11: 달력(지난 문자 불러오기 날짜 고르기)이 영어로 나오던 것 → 앱 기본 문구 한국어
void main() {
  test('앱은 한국어 기본 문구(Material 지역화)를 쓴다', () {
    final src = File('lib/main.dart').readAsStringSync();
    expect(src, contains("locale: const Locale('ko')"));
    expect(src, contains('GlobalMaterialLocalizations.delegates'));
  });

  testWidgets('한국어 설정이면 달력 버튼·월 표시가 한국어', (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('ko'),
      supportedLocales: const [Locale('ko')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showDatePicker(
            context: context,
            initialDate: DateTime(2026, 12, 1),
            firstDate: DateTime(2000),
            lastDate: DateTime(2026, 12, 1),
          ),
          child: const Text('열기'),
        ),
      ),
    ));
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    expect(find.text('확인'), findsOneWidget);
    expect(find.text('취소'), findsOneWidget);
    expect(find.textContaining('2026년 12월'), findsWidgets);
  });
}
