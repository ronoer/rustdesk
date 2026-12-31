import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/x_minimal_home_page.dart';
import 'package:flutter_hbb/desktop/widgets/tabbar_widget.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:get/get.dart';
import 'package:window_manager/window_manager.dart';

/// Brand-new compact, refined rounded-card Settings page for "远程互联".
///
/// Matches the minimalist purple-blue card design:
/// - 4 clean tabs: 常规 / 安全 / 网络 / 显示 (no Account / Printer / About, no Theme / Language).
/// - Unified #555CB8 purple-blue accent, sleek Switch toggles, horizontal segmented pill controls,
///   rounded clean inputs, and hover feedback on every interactive element.
class XSettingsPage extends StatefulWidget {
  final SettingsTabKey initialTab;
  const XSettingsPage({super.key, this.initialTab = SettingsTabKey.general});

  @override
  State<XSettingsPage> createState() => _XSettingsPageState();
}

class _XSettingsPageState extends State<XSettingsPage> {
  static const _kTabs = [
    (SettingsTabKey.general, '常规', Icons.tune_rounded),
    (SettingsTabKey.safety, '安全', Icons.shield_outlined),
    (SettingsTabKey.network, '网络', Icons.hub_outlined),
    (SettingsTabKey.display, '显示', Icons.desktop_windows_outlined),
  ];

  late SettingsTabKey _selected;
  final RxBool _svcStopped = Get.find<RxBool>(tag: 'stop-service');
  bool _autoStartEnabled = false;

  // Network text controllers
  late final TextEditingController _idServerCtrl;
  late final TextEditingController _relayServerCtrl;
  late final TextEditingController _keyCtrl;
  late final TextEditingController _directPortCtrl;

  @override
  void initState() {
    super.initState();
    _selected = _kTabs.any((t) => t.$1 == widget.initialTab)
        ? widget.initialTab
        : SettingsTabKey.general;
    _idServerCtrl = TextEditingController(
      text: bind.mainGetOptionSync(key: 'custom-rendezvous-server'),
    );
    _relayServerCtrl = TextEditingController(
      text: bind.mainGetOptionSync(key: 'relay-server'),
    );
    _keyCtrl = TextEditingController(
      text: bind.mainGetOptionSync(key: 'key'),
    );
    final port = bind.mainGetOptionSync(key: kOptionDirectAccessPort);
    _directPortCtrl = TextEditingController(
      text: port.isEmpty ? '21118' : port,
    );
    unawaited(_loadAutoStartState());
  }

  Future<void> _loadAutoStartState() async {
    if (!isWindows) return;
    try {
      final res = await Process.run('reg', [
        'query',
        r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
        '/v',
        'RemoteConnect',
      ]);
      if (mounted) {
        setState(() => _autoStartEnabled = res.exitCode == 0);
      }
    } catch (_) {}
  }

  Future<void> _setAutoStart(bool enable) async {
    if (!isWindows) return;
    try {
      if (enable) {
        final exe = Platform.resolvedExecutable;
        await Process.run('reg', [
          'add',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'RemoteConnect',
          '/t',
          'REG_SZ',
          '/d',
          '"$exe" --tray',
          '/f',
        ]);
        showToast('已开启开机自启（默认隐藏到托盘）');
      } else {
        await Process.run('reg', [
          'delete',
          r'HKCU\Software\Microsoft\Windows\CurrentVersion\Run',
          '/v',
          'RemoteConnect',
          '/f',
        ]);
        showToast('已关闭开机自启');
      }
      if (mounted) setState(() => _autoStartEnabled = enable);
    } catch (_) {
      showToast('设置开机自启失败');
    }
  }

  @override
  void dispose() {
    _idServerCtrl.dispose();
    _relayServerCtrl.dispose();
    _keyCtrl.dispose();
    _directPortCtrl.dispose();
    super.dispose();
  }

  bool _getBoolOpt(String key, {bool isLocal = false, bool defaultVal = false}) {
    final v = isLocal
        ? bind.mainGetLocalOption(key: key)
        : bind.mainGetOptionSync(key: key);
    if (v.isEmpty) return defaultVal;
    return v == 'Y';
  }

  Future<void> _setBoolOpt(String key, bool value, {bool isLocal = false}) async {
    final s = value ? 'Y' : 'N';
    if (isLocal) {
      await bind.mainSetLocalOption(key: key, value: s);
    } else {
      await bind.mainSetOption(key: key, value: s);
    }
    if (mounted) setState(() {});
  }

  String _getLocalStr(String key, String fallback) {
    final v = bind.mainGetLocalOption(key: key);
    return v.isEmpty ? fallback : v;
  }

  Future<void> _setLocalStr(String key, String value) async {
    await bind.mainSetLocalOption(key: key, value: value);
    if (mounted) setState(() {});
  }

  String _getServerStr(String key, String fallback) {
    final v = bind.mainGetOptionSync(key: key);
    return v.isEmpty ? fallback : v;
  }

  Future<void> _setServerStr(String key, String value) async {
    await bind.mainSetOption(key: key, value: value);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sidebarBg = isDark ? const Color(0xFF151822) : const Color(0xFFF7F8FC);
    final contentBg = isDark ? const Color(0xFF111318) : const Color(0xFFFFFFFF);
    final dividerColor =
        isDark ? const Color(0xFF262C3D) : const Color(0xFFE5E7EB);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = isDark ? const Color(0xFF6366F1) : const Color(0xFF555CB8);

    return Container(
      color: contentBg,
      child: Row(
        children: [
          // Compact Left Sidebar
          Container(
            width: 136,
            color: sidebarBg,
            child: Column(
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanStart: (_) => windowManager.startDragging(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                    child: _SettingHoverItem(
                      radius: 10,
                      baseColor: isDark
                          ? Colors.white.withOpacity(0.06)
                          : const Color(0xFFEBEFF8),
                      hoverColor: isDark
                          ? Colors.white.withOpacity(0.12)
                          : const Color(0xFFDCE3F5),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 7),
                      onTap: () {
                        try {
                          Get.find<DesktopTabController>()
                              .closeBy(kTabLabelSettingPage);
                        } catch (_) {}
                      },
                      child: Row(
                        children: [
                          Icon(Icons.arrow_back_ios_new_rounded,
                              size: 12, color: primaryText),
                          const SizedBox(width: 6),
                          Text(
                            '返回主页',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    children: _kTabs.map((t) {
                      final active = _selected == t.$1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: _SettingHoverItem(
                          radius: 10,
                          baseColor: active ? accent : Colors.transparent,
                          hoverColor: active
                              ? accent
                              : (isDark
                                  ? Colors.white.withOpacity(0.07)
                                  : const Color(0xFFEAEFF9)),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 9),
                          onTap: () => setState(() => _selected = t.$1),
                          child: Row(
                            children: [
                              Icon(
                                t.$3,
                                size: 15.5,
                                color: active ? Colors.white : secondaryText,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                t.$2,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: active
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  color: active ? Colors.white : primaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          VerticalDivider(width: 1, color: dividerColor),

          // Right Settings Content
          Expanded(
            child: Column(
              children: [
                // Top Draggable Strip (no double-click maximize)
                GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onPanStart: (_) => windowManager.startDragging(),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 10, 6),
                    child: Row(
                      children: [
                        Text(
                          _kTabs.firstWhere((t) => t.$1 == _selected).$2,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                        const Spacer(),
                        _SettingHoverItem(
                          radius: 8,
                          padding: const EdgeInsets.all(5),
                          onTap: () => windowManager.minimize(),
                          child: Icon(Icons.remove_rounded,
                              size: 16, color: secondaryText),
                        ),
                        const SizedBox(width: 4),
                        _SettingHoverItem(
                          radius: 8,
                          padding: const EdgeInsets.all(5),
                          hoverColor: const Color(0xFFE11D48).withOpacity(0.14),
                          onTap: () => unawaited(hideMainWindowToTray()),
                          child: Icon(Icons.close_rounded,
                              size: 16, color: secondaryText),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 2, 16, 16),
                    child: _buildActiveSection(
                      isDark: isDark,
                      primaryText: primaryText,
                      secondaryText: secondaryText,
                      accent: accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveSection({
    required bool isDark,
    required Color primaryText,
    required Color secondaryText,
    required Color accent,
  }) {
    switch (_selected) {
      case SettingsTabKey.general:
        return _buildGeneralTab(isDark, primaryText, secondaryText, accent);
      case SettingsTabKey.safety:
        return _buildSecurityTab(isDark, primaryText, secondaryText, accent);
      case SettingsTabKey.network:
        return _buildNetworkTab(isDark, primaryText, secondaryText, accent);
      case SettingsTabKey.display:
        return _buildDisplayTab(isDark, primaryText, secondaryText, accent);
      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildCard({
    required bool isDark,
    required String title,
    String? subtitle,
    required List<Widget> children,
  }) {
    final cardBg = isDark ? const Color(0xFF1A1E29) : Colors.white;
    final border = isDark ? const Color(0xFF2A3042) : const Color(0xFFE5E7EB);
    final titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF94A3B8);

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: titleColor,
                ),
              ),
              if (subtitle != null) ...[
                const Spacer(),
                Text(subtitle,
                    style: TextStyle(fontSize: 11, color: subColor)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }

  Widget _buildSwitchRow({
    required bool isDark,
    required String title,
    String? desc,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color accent,
  }) {
    final primaryText = isDark ? Colors.white : const Color(0xFF1E293B);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    return _SettingHoverItem(
      radius: 9,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      onTap: () => onChanged(!value),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: primaryText)),
                if (desc != null)
                  Text(desc,
                      style: TextStyle(fontSize: 11, color: secondaryText)),
              ],
            ),
          ),
          Transform.scale(
            scale: 0.78,
            alignment: Alignment.centerRight,
            child: Switch(
              value: value,
              activeColor: Colors.white,
              activeTrackColor: accent,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor:
                  isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
              trackOutlineColor:
                  const MaterialStatePropertyAll(Colors.transparent),
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSegmentedControl({
    required bool isDark,
    required String label,
    String? desc,
    required String current,
    required List<(String, String)> options,
    required ValueChanged<String> onSelected,
    required Color accent,
  }) {
    final primaryText = isDark ? Colors.white : const Color(0xFF1E293B);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border = isDark ? const Color(0xFF2D3548) : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                            color: primaryText)),
                    if (desc != null)
                      Text(desc,
                          style: TextStyle(fontSize: 11, color: secondaryText)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: options.map((opt) {
                  final selected = current == opt.$1;
                  return Padding(
                    padding: const EdgeInsets.only(left: 5),
                    child: _SettingHoverItem(
                      radius: 8,
                      baseColor: selected
                          ? accent
                          : (isDark
                              ? const Color(0xFF151822)
                              : const Color(0xFFF8FAFC)),
                      hoverColor: selected
                          ? accent
                          : (isDark
                              ? Colors.white.withOpacity(0.1)
                              : const Color(0xFFEAEFF9)),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      onTap: () => onSelected(opt.$1),
                      child: Container(
                        decoration: selected
                            ? null
                            : BoxDecoration(
                                borderRadius: BorderRadius.circular(8),
                              ),
                        child: Text(
                          opt.$2,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w500,
                            color: selected ? Colors.white : primaryText,
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
          if (border != Colors.transparent) const SizedBox(height: 2),
        ],
      ),
    );
  }

  // ==================== 1. 常规 ====================
  Widget _buildGeneralTab(
      bool isDark, Color primaryText, Color secondaryText, Color accent) {
    final border = isDark ? const Color(0xFF2A3042) : const Color(0xFFE2E8F0);
    final videoDir = bind.mainGetLocalOption(key: kOptionVideoSaveDirectory);

    return Column(
      children: [
        _buildCard(
          isDark: isDark,
          title: '后台服务',
          subtitle: '保持运行即可随时被远控',
          children: [
            Obx(() {
              final running = !_svcStopped.value;
              final dot = running
                  ? const Color(0xFF22C55E)
                  : const Color(0xFFEF4444);
              return Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: dot.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6.5,
                          height: 6.5,
                          decoration: BoxDecoration(
                              color: dot, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          running ? '服务运行中' : '服务已停止',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: dot,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (isWindows &&
                      !bind.isDisableInstallation() &&
                      !bind.mainIsInstalled()) ...[
                    _SettingHoverItem(
                      radius: 8,
                      baseColor: accent.withOpacity(0.12),
                      hoverColor: accent.withOpacity(0.20),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      onTap: () => bind.mainGotoInstall(),
                      child: Text(
                        '安装到系统',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  _SettingHoverItem(
                    radius: 8,
                    baseColor: running
                        ? const Color(0xFFEF4444).withOpacity(0.12)
                        : accent,
                    hoverColor: running
                        ? const Color(0xFFEF4444).withOpacity(0.22)
                        : accent.withOpacity(0.88),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    onTap: () async {
                      await start_service(false);
                      if (mounted) setState(() {});
                    },
                    child: Text(
                      running ? '停止服务' : '启动服务',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: running ? const Color(0xFFEF4444) : Colors.white,
                      ),
                    ),
                  ),
                ],
              );
            }),
            if (isWindows) ...[
              const SizedBox(height: 8),
              _buildSwitchRow(
                isDark: isDark,
                title: '开机自动启动（静默隐藏到托盘）',
                desc: '开机自动后台运行并驻留右下角托盘，不占任务栏',
                value: _autoStartEnabled,
                accent: accent,
                onChanged: (v) => unawaited(_setAutoStart(v)),
              ),
            ],
          ],
        ),
        _buildCard(
          isDark: isDark,
          title: '性能与解码',
          children: [
            _buildSwitchRow(
              isDark: isDark,
              title: '启用硬件编解码',
              desc: '利用显卡硬件加速，显著降低远控延迟',
              value: _getBoolOpt(kOptionEnableHwcodec,
                  isLocal: true, defaultVal: true),
              accent: accent,
              onChanged: (v) =>
                  _setBoolOpt(kOptionEnableHwcodec, v, isLocal: true),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '新连接在标签页中打开',
              desc: '多个远控会话合并在同一个窗口内切换',
              value: _getBoolOpt(kOptionOpenNewConnInTabs,
                  isLocal: true, defaultVal: true),
              accent: accent,
              onChanged: (v) =>
                  _setBoolOpt(kOptionOpenNewConnInTabs, v, isLocal: true),
            ),
          ],
        ),
        _buildCard(
          isDark: isDark,
          title: '会话录屏',
          children: [
            _buildSwitchRow(
              isDark: isDark,
              title: '自动录制传入会话',
              value: _getBoolOpt(kOptionAllowAutoRecordIncoming),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionAllowAutoRecordIncoming, v),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '自动录制传出会话',
              value: _getBoolOpt(kOptionAllowAutoRecordOutgoing, isLocal: true),
              accent: accent,
              onChanged: (v) =>
                  _setBoolOpt(kOptionAllowAutoRecordOutgoing, v, isLocal: true),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    child: Text(
                      videoDir.isEmpty ? '默认视频目录' : videoDir,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11.5, color: secondaryText),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _SettingHoverItem(
                  radius: 8,
                  baseColor: accent.withOpacity(0.12),
                  hoverColor: accent.withOpacity(0.22),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  onTap: () async {
                    final dir = await FilePicker.platform.getDirectoryPath();
                    if (dir != null && dir.isNotEmpty) {
                      await _setLocalStr(kOptionVideoSaveDirectory, dir);
                    }
                  },
                  child: Text(
                    '更改目录',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // ==================== 2. 安全 ====================
  Widget _buildSecurityTab(
      bool isDark, Color primaryText, Color secondaryText, Color accent) {
    final approveMode = _getServerStr(kOptionApproveMode, '');
    final verifyMethod =
        _getServerStr(kOptionVerificationMethod, kUseBothPasswords);

    return Column(
      children: [
        _buildCard(
          isDark: isDark,
          title: '连接验证方式',
          children: [
            _buildSegmentedControl(
              isDark: isDark,
              label: '访问控制',
              current: approveMode,
              options: const [
                ('', '密码或点击'),
                ('password', '仅密码'),
                ('click', '仅点击'),
              ],
              accent: accent,
              onSelected: (v) => _setServerStr(kOptionApproveMode, v),
            ),
            const SizedBox(height: 6),
            _buildSegmentedControl(
              isDark: isDark,
              label: '密码类型',
              current: verifyMethod,
              options: const [
                (kUseTemporaryPassword, '随机'),
                (kUsePermanentPassword, '固定'),
                (kUseBothPasswords, '均可'),
              ],
              accent: accent,
              onSelected: (v) => _setServerStr(kOptionVerificationMethod, v),
            ),
          ],
        ),
        _buildCard(
          isDark: isDark,
          title: '远程控制权限',
          children: [
            _buildSwitchRow(
              isDark: isDark,
              title: '允许键盘与鼠标控制',
              value: _getBoolOpt(kOptionEnableKeyboard, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionEnableKeyboard, v),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '允许剪贴板同步',
              value: _getBoolOpt(kOptionEnableClipboard, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionEnableClipboard, v),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '允许文件传输',
              value: _getBoolOpt(kOptionEnableFileTransfer, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionEnableFileTransfer, v),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '允许音频传输',
              value: _getBoolOpt(kOptionEnableAudio, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionEnableAudio, v),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '允许 IP 直接访问',
              desc: '用于局域网或 Tailscale IP 直连（默认开启）',
              value: _getBoolOpt(kOptionDirectServer, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionDirectServer, v),
            ),
          ],
        ),
      ],
    );
  }

  // ==================== 3. 网络 ====================
  Widget _buildNetworkTab(
      bool isDark, Color primaryText, Color secondaryText, Color accent) {
    final border = isDark ? const Color(0xFF2A3042) : const Color(0xFFE2E8F0);
    final inputBg = isDark ? const Color(0xFF141720) : Colors.white;

    Widget buildField(String label, TextEditingController ctrl, String hint) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            SizedBox(
              width: 72,
              child: Text(label,
                  style: TextStyle(fontSize: 12, color: secondaryText)),
            ),
            Expanded(
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: inputBg,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: border),
                ),
                alignment: Alignment.centerLeft,
                child: TextField(
                  controller: ctrl,
                  style: TextStyle(fontSize: 12.5, color: primaryText),
                  decoration: InputDecoration(
                    filled: false,
                    fillColor: Colors.transparent,
                    hoverColor: Colors.transparent,
                    hintText: hint,
                    hintStyle: TextStyle(fontSize: 12, color: secondaryText),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        _buildCard(
          isDark: isDark,
          title: '自建中继服务器（可选）',
          subtitle: '留空即走默认/IP直连',
          children: [
            buildField('ID 服务器', _idServerCtrl, '如: your-server:21116'),
            buildField('中继服务器', _relayServerCtrl, '如: your-server:21117'),
            buildField('公钥 Key', _keyCtrl, '服务器的 id_ed25519.pub'),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _SettingHoverItem(
                  radius: 8,
                  baseColor: isDark
                      ? Colors.white.withOpacity(0.07)
                      : const Color(0xFFF1F5F9),
                  hoverColor: isDark
                      ? Colors.white.withOpacity(0.14)
                      : const Color(0xFFE2E8F0),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  onTap: () async {
                    _idServerCtrl.clear();
                    _relayServerCtrl.clear();
                    _keyCtrl.clear();
                    await bind.mainSetOption(
                        key: 'custom-rendezvous-server', value: '');
                    await bind.mainSetOption(key: 'relay-server', value: '');
                    await bind.mainSetOption(key: 'key', value: '');
                    showToast('已清空服务器配置');
                  },
                  child: Text('清空',
                      style: TextStyle(fontSize: 12, color: secondaryText)),
                ),
                const SizedBox(width: 8),
                _SettingHoverItem(
                  radius: 8,
                  baseColor: accent,
                  hoverColor: accent.withOpacity(0.88),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  onTap: () async {
                    await bind.mainSetOption(
                      key: 'custom-rendezvous-server',
                      value: _idServerCtrl.text.trim(),
                    );
                    await bind.mainSetOption(
                      key: 'relay-server',
                      value: _relayServerCtrl.text.trim(),
                    );
                    await bind.mainSetOption(
                      key: 'key',
                      value: _keyCtrl.text.trim(),
                    );
                    showToast('网络配置已保存');
                  },
                  child: const Text('保存配置',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white)),
                ),
              ],
            ),
          ],
        ),
        _buildCard(
          isDark: isDark,
          title: '直连端口',
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('IP 直接访问端口',
                      style: TextStyle(fontSize: 12.5, color: primaryText)),
                ),
                SizedBox(
                  width: 96,
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: inputBg,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: border),
                    ),
                    alignment: Alignment.center,
                    child: TextField(
                      controller: _directPortCtrl,
                      style: TextStyle(fontSize: 12.5, color: primaryText),
                      decoration: const InputDecoration(
                        filled: false,
                        fillColor: Colors.transparent,
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onSubmitted: (v) async {
                        await bind.mainSetOption(
                            key: kOptionDirectAccessPort, value: v.trim());
                        showToast('直连端口已更新');
                      },
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // ==================== 4. 显示 ====================
  Widget _buildDisplayTab(
      bool isDark, Color primaryText, Color secondaryText, Color accent) {
    final viewStyle = _getLocalStr(kOptionViewStyle, kRemoteViewStyleAdaptive);
    final scrollStyle = _getLocalStr(kOptionScrollStyle, 'scrollauto');
    final imageQuality =
        _getLocalStr(kOptionImageQuality, kRemoteImageQualityBalanced);

    return Column(
      children: [
        _buildCard(
          isDark: isDark,
          title: '远程画面默认配置',
          subtitle: '横向一键切换',
          children: [
            _buildSegmentedControl(
              isDark: isDark,
              label: '默认显示方式',
              current: viewStyle,
              options: const [
                (kRemoteViewStyleOriginal, '原始尺寸'),
                (kRemoteViewStyleAdaptive, '适应窗口'),
              ],
              accent: accent,
              onSelected: (v) => _setLocalStr(kOptionViewStyle, v),
            ),
            const SizedBox(height: 8),
            _buildSegmentedControl(
              isDark: isDark,
              label: '默认滚动方式',
              current: scrollStyle,
              options: const [
                ('scrollauto', '自动'),
                ('scrollbar', '滚动条'),
                ('scrolledge', '边缘'),
              ],
              accent: accent,
              onSelected: (v) => _setLocalStr(kOptionScrollStyle, v),
            ),
            const SizedBox(height: 8),
            _buildSegmentedControl(
              isDark: isDark,
              label: '默认图像质量',
              current: imageQuality,
              options: const [
                (kRemoteImageQualityBest, '画质优先'),
                (kRemoteImageQualityBalanced, '平衡'),
                (kRemoteImageQualityLow, '速度优先'),
              ],
              accent: accent,
              onSelected: (v) => _setLocalStr(kOptionImageQuality, v),
            ),
          ],
        ),
        _buildCard(
          isDark: isDark,
          title: '渲染与流畅度',
          children: [
            _buildSwitchRow(
              isDark: isDark,
              title: '启用自适应码率',
              desc: '网络波动时自动调整画质以保持流畅',
              value: _getBoolOpt(kOptionEnableAbr,
                  isLocal: true, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionEnableAbr, v, isLocal: true),
            ),
            _buildSwitchRow(
              isDark: isDark,
              title: '启用 D3D 硬件渲染',
              desc: '降低高刷新率画面渲染时的 CPU 占用',
              value: _getBoolOpt(kOptionD3DRender,
                  isLocal: true, defaultVal: true),
              accent: accent,
              onChanged: (v) => _setBoolOpt(kOptionD3DRender, v, isLocal: true),
            ),
          ],
        ),
      ],
    );
  }
}

class _SettingHoverItem extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? baseColor;
  final Color? hoverColor;

  const _SettingHoverItem({
    required this.child,
    this.onTap,
    this.padding = EdgeInsets.zero,
    this.radius = 8,
    this.baseColor,
    this.hoverColor,
  });

  @override
  State<_SettingHoverItem> createState() => _SettingHoverItemState();
}

class _SettingHoverItemState extends State<_SettingHoverItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultHover =
        isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06);
    final bg = _hovered
        ? (widget.hoverColor ?? defaultHover)
        : (widget.baseColor ?? Colors.transparent);

    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) {
        if (!_hovered) setState(() => _hovered = true);
      },
      onExit: (_) {
        if (_hovered) setState(() => _hovered = false);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 50),
          curve: Curves.easeOut,
          padding: widget.padding,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.radius),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}
