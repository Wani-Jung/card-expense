import 'dart:io';
import 'dart:ui' as ui;

import 'package:card_expense/challenge_card.dart';
import 'package:flutter_test/flutter_test.dart';

/// 2.1.2: 아이콘을 바꿀 때 앱 안 로고(챌린지 결과 카드)를 빠뜨리지 않게.
/// 최종 디자인(store/design/gonggam_final_20261130)의 Gonggam_Play_Icon_512.png 를 스토어 아이콘·앱 안 로고에 그대로 쓴다 → 거의 같아야 한다.
void main() {
  Future<List<int>> pixels(String path) async {
    final codec = await ui.instantiateImageCodec(File(path).readAsBytesSync(), targetWidth: 64, targetHeight: 64);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    return data!.buffer.asUint8List();
  }

  testWidgets('앱 안 로고 = 스토어 아이콘(앱 아이콘)과 같은 그림', (tester) async {
    final (logo, store) = (await tester.runAsync(() async => (await pixels(kShareCardLogo), await pixels('store/playstore_icon_512.png'))))!;
    var diff = 0;
    for (var i = 0; i < logo.length; i += 4) {
      diff += (logo[i] - store[i]).abs() + (logo[i + 1] - store[i + 1]).abs() + (logo[i + 2] - store[i + 2]).abs();
    }
    expect(diff / (logo.length / 4) / 3, lessThan(6), reason: '아이콘을 바꿨으면 assets/icon 의 앱 안 로고도 같은 파일로 바꿀 것');
  });

  test('예전 원형 로고 파일을 아무 데서도 안 씀', () {
    final hits = [
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>())
        if (f.readAsStringSync().contains('gonggam_navy')) f.path,
      if (File('pubspec.yaml').readAsStringSync().contains('gonggam_navy')) 'pubspec.yaml',
    ];
    expect(hits, isEmpty);
  });

  test('런처 아이콘 = 최종 디자인 리소스(gonggam_launcher), 예전 ic_launcher 없음', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:icon="@mipmap/gonggam_launcher"'));
    expect(manifest, contains('android:roundIcon="@mipmap/gonggam_launcher_round"'));
    const res = 'android/app/src/main/res';
    expect(File('$res/mipmap-anydpi-v26/gonggam_launcher.xml').existsSync(), isTrue);
    expect(File('$res/mipmap-anydpi-v26/gonggam_launcher_round.xml').existsSync(), isTrue);
    for (final d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']) {
      for (final f in ['gonggam_launcher', 'gonggam_launcher_round', 'gonggam_locked_background', 'gonggam_empty_foreground']) {
        expect(File('$res/mipmap-$d/$f.png').existsSync(), isTrue, reason: '$d/$f');
      }
      expect(File('$res/mipmap-$d/ic_launcher.png').existsSync(), isFalse, reason: d);
    }
    // 디자인을 다시 그리는 도구는 없앴다(받은 파일을 그대로 씀)
    expect(File('tools/app_icon.py').existsSync(), isFalse);
  });
}
