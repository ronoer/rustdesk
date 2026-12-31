import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_setting_page.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:window_manager/window_manager.dart';

const String _kLocalDisplayPermPwd = 'x-display-perm-pwd';

bool _trayStartedByApp = false;

/// Ensure the Windows system tray icon process (`--tray`) is running.
Future<void> ensureWindowsTrayRunning() async {
  if (!isWindows || _trayStartedByApp) return;
  _trayStartedByApp = true;
  try {
    final exe = Platform.resolvedExecutable;
    await Process.start(
      exe,
      ['--tray'],
      mode: ProcessStartMode.detached,
    );
  } catch (_) {}
}

/// Hide the main window cleanly to the system tray (just like Tailscale).
Future<void> hideMainWindowToTray() async {
  await ensureWindowsTrayRunning();
  await windowManager.hide();
  try {
    bind.mainOnMainWindowClose();
  } catch (_) {}
}

/// Draggable titlebar region that NEVER maximizes on double-click.
class _NoMaxDragArea extends StatelessWidget {
  final Widget child;
  const _NoMaxDragArea({required this.child});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onPanStart: (_) => windowManager.startDragging(),
      child: child,
    );
  }
}

/// Interactive hover button with crisp visual feedback.
class _HoverButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final String? tooltip;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color? baseColor;
  final Color? hoverColor;

  const _HoverButton({
    required this.child,
    this.onTap,
    this.tooltip,
    this.padding = const EdgeInsets.all(6),
    this.radius = 8,
    this.baseColor,
    this.hoverColor,
  });

  @override
  State<_HoverButton> createState() => _HoverButtonState();
}

class _HoverButtonState extends State<_HoverButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final defaultHover =
        isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06);
    final bg = _hovered
        ? (widget.hoverColor ?? defaultHover)
        : (widget.baseColor ?? Colors.transparent);

    Widget content = MouseRegion(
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

    if (widget.tooltip != null && widget.tooltip!.isNotEmpty) {
      content = Tooltip(
        waitDuration: const Duration(milliseconds: 500),
        message: widget.tooltip!,
        child: content,
      );
    }
    return content;
  }
}

/// Gradient Connect button with smooth brighten hover feedback (no gray InkWell).
class _GradientConnectButton extends StatefulWidget {
  final VoidCallback onTap;
  const _GradientConnectButton({required this.onTap});

  @override
  State<_GradientConnectButton> createState() => _GradientConnectButtonState();
}

class _GradientConnectButtonState extends State<_GradientConnectButton> {
  bool _hovered = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final gradient = LinearGradient(
      colors: _pressed
          ? const [Color(0xFF6D28D9), Color(0xFF474EA6), Color(0xFF1D4ED8)]
          : _hovered
              ? const [Color(0xFF8B5CF6), Color(0xFF6870D4), Color(0xFF3B82F6)]
              : const [Color(0xFF7C3AED), Color(0xFF555CB8), Color(0xFF2563EB)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() {
        _hovered = false;
        _pressed = false;
      }),
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          curve: Curves.easeOut,
          height: 42,
          width: 92,
          decoration: BoxDecoration(
            gradient: gradient,
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Center(
            child: Text(
              '连接',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimalist compact single-page desktop home UI for "远程互联".
class XMinimalHomePage extends StatefulWidget {
  const XMinimalHomePage({super.key});

  @override
  State<XMinimalHomePage> createState() => _XMinimalHomePageState();
}

class _XMinimalHomePageState extends State<XMinimalHomePage> {
  final TextEditingController _partnerIdController = TextEditingController();
  final TextEditingController _partnerPwdController = TextEditingController();
  late final Peers _recentPeers;

  bool _showLocalPassword = false;
  bool _isFileTransfer = false;
  String _cachedPermPwd = '';
  Timer? _statusTimer;

  static const _kPurpleBlueGradient = LinearGradient(
    colors: [Color(0xFF7C3AED), Color(0xFF555CB8), Color(0xFF2563EB)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  void initState() {
    super.initState();
    unawaited(ensureWindowsTrayRunning());
    _cachedPermPwd = bind.mainGetLocalOption(key: _kLocalDisplayPermPwd);
    _recentPeers = Peers(
      name: 'x_minimal_recent_peers',
      getInitPeers: () => <Peer>[].obs,
      loadEvent: LoadEvent.recent,
    );
    _recentPeers.addListener(_onPeersUpdated);
    bind.mainLoadRecentPeers();

    _statusTimer = periodic_immediate(const Duration(seconds: 2), () async {
      await _refreshConnectStatus();
    });
  }

  void _onPeersUpdated() {
    if (mounted) setState(() {});
  }

  Future<void> _refreshConnectStatus() async {
    try {
      final raw = await bind.mainGetConnectStatus();
      final status = jsonDecode(raw) as Map<String, dynamic>;
      final statusNum = status['status_num'] as int? ?? -1;
      if (statusNum == 1) {
        stateGlobal.svcStatus.value = SvcStatus.ready;
      } else if (statusNum == 0) {
        stateGlobal.svcStatus.value = SvcStatus.connecting;
      } else {
        stateGlobal.svcStatus.value = SvcStatus.notReady;
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _recentPeers.removeListener(_onPeersUpdated);
    _recentPeers.dispose();
    _partnerIdController.dispose();
    _partnerPwdController.dispose();
    super.dispose();
  }

  void _toggleSkin(bool isDark) {
    final nextMode = isDark ? ThemeMode.light : ThemeMode.dark;
    unawaited(MyTheme.changeDarkMode(nextMode));
    setState(() {});
  }

  void _copyText(String text, String label) {
    final cleaned = text.trim();
    if (cleaned.isEmpty || cleaned == '-') {
      showToast('当前无可复制的$label');
      return;
    }
    Clipboard.setData(ClipboardData(text: cleaned));
    showToast('已复制$label');
  }

  void _connectPartner({String? overrideId}) {
    final id =
        (overrideId ?? _partnerIdController.text).replaceAll(' ', '').trim();
    if (id.isEmpty) {
      showToast('请输入伙伴识别码');
      return;
    }
    final pwd = overrideId == null ? _partnerPwdController.text.trim() : '';
    connect(
      context,
      id,
      isFileTransfer: _isFileTransfer,
      password: pwd.isEmpty ? null : pwd,
    );
  }

  Future<void> _switchVerificationMethod(String method) async {
    await bind.mainSetOption(key: kOptionVerificationMethod, value: method);
    if (method == kUseTemporaryPassword) {
      bind.mainUpdateTemporaryPassword();
    }
    if (mounted) {
      setState(() {});
    }
    showToast(method == kUsePermanentPassword ? '已切换为长期固定密码' : '已切换为随机验证码');
  }

  Future<void> _showEditPasswordDialog() async {
    final controller = TextEditingController(text: _cachedPermPwd);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final newPwd = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: isDark ? const Color(0xFF1C202B) : Colors.white,
          title: const Text('修改长期验证码',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(fontSize: 13.5),
            decoration: InputDecoration(
              filled: false,
              hintText: '输入新的固定密码（至少 6 位）',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('取消'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF555CB8),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (newPwd != null && newPwd.isNotEmpty) {
      final ok = await bind.mainSetPermanentPasswordWithResult(password: newPwd);
      if (ok) {
        await bind.mainSetLocalOption(
            key: _kLocalDisplayPermPwd, value: newPwd);
        await bind.mainSetOption(
            key: kOptionVerificationMethod, value: kUsePermanentPassword);
        if (mounted) {
          setState(() => _cachedPermPwd = newPwd);
        }
        showToast('长期验证码已更新');
      } else {
        showToast('修改失败，请确认密码不少于 6 位');
      }
    }
  }

  Future<void> _showRenameDialog(Peer peer) async {
    final controller = TextEditingController(text: peer.alias);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: isDark ? const Color(0xFF1C202B) : Colors.white,
          title: const Text('修改设备备注名',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          content: TextField(
            controller: controller,
            autofocus: true,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              filled: false,
              hintText: '输入备注名（留空则显示识别码）',
              border:
                  OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(null),
              child: const Text('取消'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF555CB8),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
              child: const Text('保存'),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result != null) {
      await bind.mainSetPeerAlias(id: peer.id, alias: result);
      bind.mainLoadRecentPeers();
      showToast('备注名已更新');
    }
  }

  Future<void> _deletePeer(Peer peer) async {
    await bind.mainRemovePeer(id: peer.id);
    bind.mainLoadRecentPeers();
    showToast('已移除历史记录');
  }

  IconData _platformIcon(String platform) {
    switch (platform) {
      case kPeerPlatformWindows:
        return Icons.desktop_windows_rounded;
      case kPeerPlatformMacOS:
        return Icons.laptop_mac_rounded;
      case kPeerPlatformLinux:
        return Icons.terminal_rounded;
      case kPeerPlatformAndroid:
        return Icons.phone_android_rounded;
      default:
        return Icons.devices_rounded;
    }
  }

  Widget _buildGradientLogo() {
    return SizedBox(
      width: 30,
      height: 30,
      child: ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => _kPurpleBlueGradient.createShader(bounds),
        child: Image.asset(
          'assets/x_logo_cloud.png',
          fit: BoxFit.contain,
        ),
      ),
    );
  }

  Widget _buildStatusPill(bool isDark) {
    return Obx(() {
      final status = stateGlobal.svcStatus.value;
      final Color dotColor;
      final String label;
      if (status == SvcStatus.ready) {
        dotColor = const Color(0xFF22C55E);
        label = '已就绪';
      } else if (status == SvcStatus.connecting) {
        dotColor = const Color(0xFFF59E0B);
        label = '连接中';
      } else {
        dotColor = const Color(0xFF94A3B8);
        label = '直连模式';
      }
      return _HoverButton(
        tooltip: '网络与节点设置',
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        radius: 16,
        baseColor: isDark
            ? Colors.white.withOpacity(0.05)
            : Colors.black.withOpacity(0.04),
        onTap: () => DesktopTabPage.onAddSetting(
          initialPage: SettingsTabKey.network,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6.5,
              height: 6.5,
              decoration:
                  BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: isDark
                    ? Colors.white.withOpacity(0.85)
                    : const Color(0xFF475569),
              ),
            ),
          ],
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111318) : const Color(0xFFF6F7FB);
    final cardBg = isDark ? const Color(0xFF1A1E29) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF2A3042) : const Color(0xFFE5E7EB);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = isDark ? const Color(0xFF6366F1) : const Color(0xFF555CB8);

    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(
        builder: (context, serverModel, _) {
          final idText = serverModel.serverId.text.trim();
          final isPermanent =
              serverModel.verificationMethod == kUsePermanentPassword;
          final rawPwd = isPermanent
              ? _cachedPermPwd
              : serverModel.serverPasswd.text.trim();
          final displayPwd = _showLocalPassword
              ? (rawPwd.isEmpty ? (isPermanent ? '点右侧铅笔设置' : '-') : rawPwd)
              : '••••••';

          return Container(
            color: bg,
            child: Column(
              children: [
                // Top Header (No double-click maximize; Logo on Left without circle; unified subtle hover)
                _NoMaxDragArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 13, 14, 8),
                    child: Row(
                      children: [
                        _buildGradientLogo(),
                        const SizedBox(width: 8),
                        Text(
                          '远程互联',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                            letterSpacing: 0.4,
                          ),
                        ),
                        const Spacer(),
                        _HoverButton(
                          tooltip: isDark ? '切换白底皮肤' : '切换黑底皮肤',
                          onTap: () => _toggleSkin(isDark),
                          child: Icon(
                            isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            size: 16.5,
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _HoverButton(
                          tooltip: '设置',
                          onTap: () => DesktopTabPage.onAddSetting(),
                          child: Icon(
                            Icons.settings_outlined,
                            size: 16.5,
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _HoverButton(
                          tooltip: '最小化',
                          onTap: () => windowManager.minimize(),
                          child: Icon(
                            Icons.remove_rounded,
                            size: 16.5,
                            color: secondaryText,
                          ),
                        ),
                        const SizedBox(width: 4),
                        _HoverButton(
                          tooltip: '隐藏到托盘',
                          hoverColor: const Color(0xFFE11D48).withOpacity(0.14),
                          onTap: () => unawaited(hideMainWindowToTray()),
                          child: Icon(
                            Icons.close_rounded,
                            size: 16.5,
                            color: secondaryText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // Main Content (Equal 18px margins on Left, Right, Bottom — History expands to fill)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card 1: Local ID (Left) + Sunlogin-style Password Switcher (Right)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 18, vertical: 14),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '本机识别码',
                                      style: TextStyle(
                                          fontSize: 12, color: secondaryText),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: SelectableText(
                                            idText.isEmpty ? '获取中...' : idText,
                                            style: TextStyle(
                                              fontSize: 22,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.1,
                                              color: primaryText,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        _HoverButton(
                                          tooltip: '复制识别码',
                                          padding: const EdgeInsets.all(5),
                                          onTap: () =>
                                              _copyText(idText, '本机识别码'),
                                          child: Icon(Icons.copy_rounded,
                                              size: 15, color: secondaryText),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 42,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                color: borderColor,
                              ),
                              // Right: Sunlogin-style Password Mode Dropdown + Eye / Copy / Edit
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    PopupMenuButton<String>(
                                      tooltip: '切换验证码类型',
                                      elevation: 2,
                                      color: cardBg,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(12),
                                        side: BorderSide(color: borderColor),
                                      ),
                                      onSelected: _switchVerificationMethod,
                                      itemBuilder: (_) => [
                                        PopupMenuItem(
                                          value: kUsePermanentPassword,
                                          height: 34,
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.lock_outline_rounded,
                                                size: 14,
                                                color: isPermanent
                                                    ? accent
                                                    : secondaryText,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '长期验证码（固定密码）',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: isPermanent
                                                      ? accent
                                                      : primaryText,
                                                  fontWeight: isPermanent
                                                      ? FontWeight.w600
                                                      : FontWeight.normal,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        PopupMenuItem(
                                          value: kUseTemporaryPassword,
                                          height: 34,
                                          child: Row(
                                            children: [
                                              Icon(
                                                Icons.shuffle_rounded,
                                                size: 14,
                                                color: !isPermanent
                                                    ? accent
                                                    : secondaryText,
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                '随机验证码（一次性）',
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  color: !isPermanent
                                                      ? accent
                                                      : primaryText,
                                                  fontWeight: !isPermanent
                                                      ? FontWeight.w600
                                                      : FontWeight.normal,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            isPermanent ? '长期验证码' : '随机验证码',
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: secondaryText,
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            size: 15,
                                            color: secondaryText,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            displayPwd,
                                            style: TextStyle(
                                              fontSize:
                                                  _showLocalPassword &&
                                                          rawPwd.isEmpty &&
                                                          isPermanent
                                                      ? 12.5
                                                      : 20,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing:
                                                  _showLocalPassword ? 0.8 : 2.5,
                                              color: _showLocalPassword &&
                                                      rawPwd.isEmpty &&
                                                      isPermanent
                                                  ? secondaryText
                                                  : primaryText,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        _HoverButton(
                                          tooltip: _showLocalPassword
                                              ? '隐藏验证码'
                                              : '显示验证码',
                                          padding: const EdgeInsets.all(4),
                                          onTap: () => setState(() =>
                                              _showLocalPassword =
                                                  !_showLocalPassword),
                                          child: Icon(
                                            _showLocalPassword
                                                ? Icons.visibility_rounded
                                                : Icons.visibility_off_rounded,
                                            size: 15,
                                            color: secondaryText,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        _HoverButton(
                                          tooltip: '复制验证码',
                                          padding: const EdgeInsets.all(4),
                                          onTap: () =>
                                              _copyText(rawPwd, '验证码'),
                                          child: Icon(Icons.copy_rounded,
                                              size: 14.5, color: secondaryText),
                                        ),
                                        const SizedBox(width: 4),
                                        _HoverButton(
                                          tooltip: isPermanent
                                              ? '直接修改固定密码'
                                              : '刷新随机验证码',
                                          padding: const EdgeInsets.all(4),
                                          onTap: () {
                                            if (isPermanent) {
                                              unawaited(
                                                  _showEditPasswordDialog());
                                            } else {
                                              bind
                                                  .mainUpdateTemporaryPassword();
                                              showToast('已刷新随机验证码');
                                            }
                                          },
                                          child: Icon(
                                            isPermanent
                                                ? Icons.edit_outlined
                                                : Icons.refresh_rounded,
                                            size: 15,
                                            color: secondaryText,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Card 2: Pure White/Dark Rounded Input + Gradient Connect Button
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 42,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: cardBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: TextField(
                                        controller: _partnerIdController,
                                        style: TextStyle(
                                            fontSize: 13.5, color: primaryText),
                                        decoration: InputDecoration(
                                          filled: false,
                                          fillColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          hintText: '输入伙伴识别码或 IP',
                                          hintStyle: TextStyle(
                                              fontSize: 13,
                                              color: secondaryText),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          isDense: true,
                                          contentPadding: EdgeInsets.zero,
                                        ),
                                        onSubmitted: (_) => _connectPartner(),
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 18,
                                      margin: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                      color: borderColor,
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: _partnerPwdController,
                                        obscureText: true,
                                        style: TextStyle(
                                            fontSize: 13.5, color: primaryText),
                                        decoration: InputDecoration(
                                          filled: false,
                                          fillColor: Colors.transparent,
                                          hoverColor: Colors.transparent,
                                          hintText: '验证码（可选）',
                                          hintStyle: TextStyle(
                                              fontSize: 13,
                                              color: secondaryText),
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          isDense: true,
                                          contentPadding: EdgeInsets.zero,
                                        ),
                                        onSubmitted: (_) => _connectPartner(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            _GradientConnectButton(onTap: _connectPartner),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Mode Switcher
                        Row(
                          children: [
                            _buildModeRadio(
                              label: '远程桌面',
                              selected: !_isFileTransfer,
                              accent: accent,
                              textColor: primaryText,
                              onTap: () =>
                                  setState(() => _isFileTransfer = false),
                            ),
                            const SizedBox(width: 14),
                            _buildModeRadio(
                              label: '远程文件',
                              selected: _isFileTransfer,
                              accent: accent,
                              textColor: primaryText,
                              onTap: () =>
                                  setState(() => _isFileTransfer = true),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // History Section Header
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '历史连接设备',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                            Text(
                              '点卡片连接 · 点铅笔改备注',
                              style: TextStyle(
                                  fontSize: 11, color: secondaryText),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Expanded History Area (fills cleanly to bottom 18px margin!)
                        Expanded(
                          child: _buildHistoryArea(
                            isDark: isDark,
                            cardBg: cardBg,
                            borderColor: borderColor,
                            primaryText: primaryText,
                            secondaryText: secondaryText,
                            accent: accent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildModeRadio({
    required String label,
    required bool selected,
    required Color accent,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return _HoverButton(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      radius: 8,
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            selected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_unchecked_rounded,
            size: 14,
            color: selected ? accent : textColor.withOpacity(0.45),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: selected ? textColor : textColor.withOpacity(0.65),
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryArea({
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color primaryText,
    required Color secondaryText,
    required Color accent,
  }) {
    final peers = _recentPeers.peers;
    if (peers.isEmpty) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.history_rounded,
                  size: 26, color: secondaryText.withOpacity(0.5)),
              const SizedBox(height: 6),
              Text(
                '暂无历史连接设备，连接后会自动保存到这里',
                style: TextStyle(fontSize: 12, color: secondaryText),
              ),
            ],
          ),
        ),
      );
    }

    return GridView.builder(
      padding: EdgeInsets.zero,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 2.05,
      ),
      itemCount: peers.length,
      itemBuilder: (context, index) {
        final peer = peers[index];
        final displayTitle =
            peer.alias.isNotEmpty ? peer.alias : formatID(peer.id);
        final subtitle = peer.alias.isNotEmpty
            ? formatID(peer.id)
            : (peer.hostname.isNotEmpty ? peer.hostname : peer.platform);

        return _HoverButton(
          padding: EdgeInsets.zero,
          radius: 12,
          baseColor: cardBg,
          hoverColor: isDark
              ? const Color(0xFF23283A)
              : const Color(0xFFF3F5FC),
          onTap: () => _connectPartner(overrideId: peer.id),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: peer.online ? accent.withOpacity(0.5) : borderColor,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(_platformIcon(peer.platform),
                        size: 15, color: accent),
                    const SizedBox(width: 5),
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: peer.online
                            ? const Color(0xFF22C55E)
                            : secondaryText.withOpacity(0.4),
                      ),
                    ),
                    const Spacer(),
                    _HoverButton(
                      tooltip: '修改备注名',
                      padding: const EdgeInsets.all(3),
                      radius: 6,
                      onTap: () => _showRenameDialog(peer),
                      child: Icon(Icons.edit_outlined,
                          size: 13, color: secondaryText),
                    ),
                    _HoverButton(
                      tooltip: '删除记录',
                      padding: const EdgeInsets.all(3),
                      radius: 6,
                      hoverColor: const Color(0xFFEF4444).withOpacity(0.15),
                      onTap: () => _deletePeer(peer),
                      child: Icon(Icons.close_rounded,
                          size: 13, color: secondaryText),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      displayTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: primaryText,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 11, color: secondaryText),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
