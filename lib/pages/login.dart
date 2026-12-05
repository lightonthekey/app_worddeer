import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../auth.dart';
import '../entitlement.dart';
import '../legal.dart';
import '../progress_sync.dart';
import '../ui.dart';

/// 登录 / 注册二合一页。
/// 返回 true 表示登录/注册成功（pop 传给上一个页面刷新状态）。
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  bool _isRegister = false; // false 登录 / true 注册
  bool _busy = false;
  bool _showPassword = false;
  bool _agreed = false; // 注册才需要：必须先同意用户协议与隐私政策
  String? _error;

  /// 协议链接的点击识别器放字段里，避免每次 build 都新建、泄漏到手势竞技场
  late final TapGestureRecognizer _termsTap = TapGestureRecognizer()
    ..onTap = () => _openLink(kTermsUrl);
  late final TapGestureRecognizer _privacyTap = TapGestureRecognizer()
    ..onTap = () => _openLink(kPrivacyUrl);

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _nickname.dispose();
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  /// 用系统浏览器打开协议；没浏览器时 openLegal 会把地址复制进剪贴板
  Future<void> _openLink(String url) async {
    final ok = await openLegal(url);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('链接已复制，可粘贴到浏览器打开'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _submit() async {
    final username = _username.text.trim();
    final password = _password.text;
    if (username.isEmpty || password.isEmpty) {
      setState(() => _error = '请输入用户名和密码');
      return;
    }
    if (_isRegister) {
      // 后台按 utf8 rune 计昵称长度（ErrBadNickname），前端用 runes 对齐同一口径，
      // 一个 emoji 算 1 个字；拖到 17 就当场拦下，不浪费一次网络往返。
      if (_nickname.text.trim().runes.length > 16) {
        setState(() => _error = '昵称最多 16 个字');
        return;
      }
      if (!_agreed) {
        setState(() => _error = '请先阅读并同意用户协议和隐私政策');
        return;
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_isRegister) {
        await Auth.I.register(username, password, _nickname.text.trim());
      } else {
        await Auth.I.login(username, password);
      }
      // 登录成功立刻同步一次：把本机已有的学习进度带到账号上，并刷新会员权益
      ProgressSync.I.onAuthChanged();
      Ent.I.onAuthChanged();
      if (mounted) Navigator.of(context).pop(true);
    } on AuthException catch (e) {
      setState(() {
        _error = e.message;
        _busy = false;
      });
    } catch (_) {
      setState(() {
        _error = '出错了，请稍后再试';
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBg,
      appBar: AppBar(
        backgroundColor: kBg,
        elevation: 0,
        title: Text(_isRegister ? '注册账号' : '登录',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: kInk)),
        centerTitle: true,
        iconTheme: IconThemeData(color: kInk),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: kCard,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: kLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    _isRegister ? '创建账号，学习进度云端同步' : '欢迎回来 👋',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: kInk),
                  ),
                  const SizedBox(height: 4),
                  Text('进度会存在本地，登录是为换机同步做准备',
                      style: TextStyle(fontSize: 12, color: kMuted)),
                  const SizedBox(height: 18),
                  _field(
                    controller: _username,
                    label: '用户名',
                    hint: '2-24 位中文、字母、数字或下划线',
                    inputAction: TextInputAction.next,
                  ),
                  if (_isRegister) ...[
                    const SizedBox(height: 12),
                    _field(
                      controller: _nickname,
                      label: '昵称（可选）',
                      hint: '给别人看的名字，最多 16 个字',
                      inputAction: TextInputAction.next,
                      maxRunes: 16,
                    ),
                  ],
                  const SizedBox(height: 12),
                  _passwordField(),
                  if (_isRegister) ...[
                    const SizedBox(height: 10),
                    _agreeRow(),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(fontSize: 12.5, color: kRed)),
                  ],
                  const SizedBox(height: 18),
                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: kPrimary,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 20, height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : Text(_isRegister ? '注册并登录' : '登录',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _busy ? null : () {
                      setState(() {
                        _isRegister = !_isRegister;
                        _error = null;
                      });
                    },
                    child: Text(
                      _isRegister ? '已有账号？去登录' : '没有账号？注册一个',
                      style: TextStyle(fontSize: 13, color: kPrimary, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 注册时的协议勾选：勾选框和文案分行排，链接单独可点（点链接不会误勾）。
  Widget _agreeRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        SizedBox(
          width: 22,
          height: 30,
          child: Center(
            child: Checkbox(
              value: _agreed,
              // 勾选后立刻清掉「请先同意」那条错，不必再点一次提交才知道生效
              onChanged: (v) => setState(() {
                _agreed = v ?? false;
                if (_agreed && _error == '请先阅读并同意用户协议和隐私政策') {
                  _error = null;
                }
              }),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              side: BorderSide(color: kN3),
              activeColor: kPrimary,
            ),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: TextStyle(fontSize: 11.5, color: kMuted, height: 1.4),
              children: [
                const TextSpan(text: '我已阅读并同意'),
                TextSpan(
                  text: '《用户协议》',
                  style: TextStyle(
                      color: kPrimary, decoration: TextDecoration.underline),
                  recognizer: _termsTap,
                ),
                const TextSpan(text: '和'),
                TextSpan(
                  text: '《隐私政策》',
                  style: TextStyle(
                      color: kPrimary, decoration: TextDecoration.underline),
                  recognizer: _privacyTap,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    TextInputAction? inputAction,
    int? maxRunes,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kMuted)),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          textInputAction: inputAction,
          onChanged: maxRunes == null ? null : (_) => setState(() {}),
          style: TextStyle(fontSize: 15, color: kInk),
          decoration: _deco(hint),
        ),
        if (maxRunes != null) ...[
          const SizedBox(height: 3),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${controller.text.trim().runes.length}/$maxRunes',
              style: TextStyle(
                fontSize: 10.5,
                color: controller.text.trim().runes.length > maxRunes
                    ? kRed
                    : kN4,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _passwordField() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('密码', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: kMuted)),
        const SizedBox(height: 6),
        TextField(
          controller: _password,
          obscureText: !_showPassword,
          onSubmitted: (_) => _submit(),
          style: TextStyle(fontSize: 15, color: kInk),
          decoration: _deco('至少 6 位').copyWith(
            suffixIcon: IconButton(
              onPressed: () => setState(() => _showPassword = !_showPassword),
              icon: Icon(_showPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  size: 20, color: kMuted),
            ),
          ),
        ),
      ],
    );
  }

  InputDecoration _deco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12.5, color: kMuted),
        filled: true,
        fillColor: kBg,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: kLine),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: kLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: kPrimary, width: 1.4),
        ),
      );
}
