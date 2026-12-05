import 'package:app_worddeer/auth.dart';
import 'package:app_worddeer/pages/login.dart';
import 'package:app_worddeer/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 注册页的「同意协议」与昵称长度校验回归。
///
/// 这几条都**故意不发网络请求**：所有拦截都发生在 Auth.register 之前，
/// 一旦校验被绕过，测试就会真的 hit 后台地址并暴露出来。
void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Auth.I.resetLocal();
  });

  Future<void> pumpLogin(WidgetTester tester, {bool register = true}) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: const Scaffold(body: LoginPage()),
    ));
    await tester.pumpAndSettle();
    if (register) {
      await tester.tap(find.text('没有账号？注册一个'));
      await tester.pumpAndSettle();
    }
  }

  /// 注册页三个输入框：用户名 / 昵称 / 密码
  Future<void> fill(WidgetTester tester,
      {String username = 'deer01',
      String nickname = '',
      String password = 'pass123'}) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), username);
    await tester.enterText(fields.at(1), nickname);
    await tester.enterText(fields.at(2), password);
    await tester.pump();
  }

  Finder agreeText() => find.byWidgetPredicate((w) =>
      w is RichText &&
      w.text.toPlainText().contains('《用户协议》') &&
      w.text.toPlainText().contains('《隐私政策》'));

  testWidgets('登录模式不要求同意协议，注册模式才出现勾选框和协议链接', (tester) async {
    await pumpLogin(tester, register: false);
    expect(find.byType(Checkbox), findsNothing);
    expect(agreeText(), findsNothing);

    await tester.tap(find.text('没有账号？注册一个'));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsOneWidget);
    expect(agreeText(), findsOneWidget);
    expect(find.textContaining('16'), findsWidgets); // 昵称计数器
  });

  testWidgets('未勾选协议：拦在提交前，给出明确文案；勾选后错误立即消失', (tester) async {
    await pumpLogin(tester);
    await fill(tester);

    await tester.tap(find.text('注册并登录'));
    await tester.pump();
    expect(find.text('请先阅读并同意用户协议和隐私政策'), findsOneWidget);
    expect(find.text('注册账号'), findsOneWidget, reason: '还停在注册页，没有真的发出请求');

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(find.text('请先阅读并同意用户协议和隐私政策'), findsNothing);
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
  });

  testWidgets('昵称超过 16 个字：前端当场拦下，不发起注册请求', (tester) async {
    await pumpLogin(tester);
    await fill(tester, nickname: '一' * 17);
    expect(find.text('17/16'), findsOneWidget);

    await tester.tap(find.text('注册并登录'));
    await tester.pump();
    expect(find.text('昵称最多 16 个字'), findsOneWidget);
    expect(find.text('请先阅读并同意用户协议和隐私政策'), findsNothing);
    expect(find.text('注册账号'), findsOneWidget);
  });

  testWidgets('昵称 16 个 emoji 刚好通过（与后台 rune 计数一致）', (tester) async {
    await pumpLogin(tester);
    await fill(tester, nickname: '😀' * 16);
    expect(find.text('16/16'), findsOneWidget);

    await tester.tap(find.text('注册并登录'));
    await tester.pump();
    // 昵称这关过了，才会落到「没勾协议」那条；反过来证明 16 没被误判为超限
    expect(find.text('昵称最多 16 个字'), findsNothing);
    expect(find.text('请先阅读并同意用户协议和隐私政策'), findsOneWidget);
  });
}
