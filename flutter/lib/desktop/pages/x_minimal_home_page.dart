import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/common/formatter/id_formatter.dart';
import 'package:flutter_hbb/common/widgets/peers_view.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/desktop/pages/desktop_tab_page.dart';
import 'package:flutter_hbb/models/peer_model.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:flutter_hbb/models/server_model.dart';
import 'package:flutter_hbb/models/state_model.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';

/// Minimalist rounded single-page desktop home UI for "X-远程互联".
///
/// Layout:
/// - Top bar: Brand logo + "X-远程互联", online status pill, optional Install button,
///   Light/Dark skin toggle, and Settings button.
/// - Card 1: Left = 本机识别码 (ID + copy), Right = 验证码 (eye toggle + refresh).
/// - Card 2: Partner ID + optional password input + Connect button + Desktop/File toggle.
/// - Card 3: History device rounded cards grid with click-to-connect, rename alias, and delete.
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
  bool _compactHostMode = false;
  Timer? _statusTimer;

  @override
  void initState() {
    super.initState();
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
    if (mounted) {
      setState(() {});
    }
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
    if (cleaned.isEmpty || cleaned == '-') return;
    Clipboard.setData(ClipboardData(text: cleaned));
    showToast('已复制$label');
  }

  void _connectPartner({String? overrideId}) {
    final id = (overrideId ?? _partnerIdController.text).replaceAll(' ', '').trim();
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

  Future<void> _showRenameDialog(Peer peer) async {
    final controller = TextEditingController(text: peer.alias);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          backgroundColor: isDark ? const Color(0xFF1C202B) : Colors.white,
          title: const Text('修改设备备注名', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: InputDecoration(
              hintText: '输入备注名（留空则显示识别码）',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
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

  Widget _buildStatusPill(bool isDark) {
    return Obx(() {
      final status = stateGlobal.svcStatus.value;
      final Color dotColor;
      final String label;
      if (status == SvcStatus.ready) {
        dotColor = const Color(0xFF22C55E);
        label = '已连接安全加密链路';
      } else if (status == SvcStatus.connecting) {
        dotColor = const Color(0xFFF59E0B);
        label = '正在连接节点...';
      } else {
        dotColor = const Color(0xFFEF4444);
        label = '未就绪（可局域网/IP直连）';
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: dotColor.withOpacity(isDark ? 0.16 : 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: dotColor.withOpacity(0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white.withOpacity(0.9) : const Color(0xFF1E293B),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildCompactHostCard(BuildContext context, ServerModel serverModel, bool isDark) {
    final bg = isDark ? const Color(0xFF111318) : const Color(0xFFF4F6FA);
    final cardBg = isDark ? const Color(0xFF1A1E29) : Colors.white;
    final borderColor = isDark ? const Color(0xFF2A3042) : const Color(0xFFE2E8F0);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final idText = serverModel.serverId.text.trim();
    final pwdText = serverModel.serverPasswd.text.trim();

    return Container(
      color: bg,
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 380),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(isDark ? 0.35 : 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        isDark ? 'assets/x_logo_dark.png' : 'assets/x_logo_light.png',
                        width: 34,
                        height: 34,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'X-远程互联 · 简约受控',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                    ),
                    if (!bind.isIncomingOnly())
                      TextButton(
                        onPressed: () => setState(() => _compactHostMode = false),
                        child: const Text('返回完整版', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                Text('将此识别码告诉伙伴', style: TextStyle(fontSize: 13, color: secondaryText)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        idText.isEmpty ? '获取中...' : idText,
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1.5,
                          color: primaryText,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: '复制识别码',
                      onPressed: () => _copyText(idText, '识别码'),
                      icon: Icon(Icons.copy_rounded, size: 20, color: secondaryText),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text('本机验证码', style: TextStyle(fontSize: 13, color: secondaryText)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _showLocalPassword
                            ? (pwdText.isEmpty ? '-' : pwdText)
                            : '••••••',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          letterSpacing: _showLocalPassword ? 1.5 : 3.0,
                          color: primaryText,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _showLocalPassword ? '隐藏验证码' : '显示验证码',
                      onPressed: () =>
                          setState(() => _showLocalPassword = !_showLocalPassword),
                      icon: Icon(
                        _showLocalPassword
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        size: 20,
                        color: secondaryText,
                      ),
                    ),
                    IconButton(
                      tooltip: '刷新验证码',
                      onPressed: () => bind.mainUpdateTemporaryPassword(),
                      icon: Icon(Icons.refresh_rounded, size: 20, color: secondaryText),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(height: 1),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildStatusPill(isDark),
                    if (isWindows &&
                        !bind.isDisableInstallation() &&
                        !bind.mainIsInstalled())
                      TextButton.icon(
                        onPressed: () => bind.mainGotoInstall(),
                        icon: const Icon(Icons.download_rounded, size: 16),
                        label: const Text('安装版', style: TextStyle(fontSize: 12)),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF111318) : const Color(0xFFF4F6FA);
    final cardBg = isDark ? const Color(0xFF1A1E29) : Colors.white;
    final inputBg = isDark ? const Color(0xFF12151E) : const Color(0xFFF8FAFC);
    final borderColor = isDark ? const Color(0xFF2A3042) : const Color(0xFFE2E8F0);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = isDark ? const Color(0xFF4F6EF7) : const Color(0xFF2563EB);

    return ChangeNotifierProvider.value(
      value: gFFI.serverModel,
      child: Consumer<ServerModel>(
        builder: (context, serverModel, _) {
          if (bind.isIncomingOnly() || _compactHostMode) {
            return _buildCompactHostCard(context, serverModel, isDark);
          }

          final idText = serverModel.serverId.text.trim();
          final pwdText = serverModel.serverPasswd.text.trim();
          final showOneTime = serverModel.approveMode != 'click' &&
              serverModel.verificationMethod != kUsePermanentPassword;
          final needInstall = isWindows &&
              !bind.isDisableInstallation() &&
              !bind.mainIsInstalled();

          return Container(
            color: bg,
            child: Column(
              children: [
                // Top minimalist header
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 12),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset(
                          isDark ? 'assets/x_logo_dark.png' : 'assets/x_logo_light.png',
                          width: 34,
                          height: 34,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'X-远程互联',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                          letterSpacing: 0.4,
                        ),
                      ),
                      const SizedBox(width: 14),
                      _buildStatusPill(isDark),
                      const Spacer(),
                      if (needInstall) ...[
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: accent,
                            side: BorderSide(color: accent.withOpacity(0.5)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 8),
                          ),
                          onPressed: () => bind.mainGotoInstall(),
                          icon: const Icon(Icons.install_desktop_rounded, size: 16),
                          label: const Text('安装到系统', style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Tooltip(
                        message: '切换极简受控小窗',
                        child: IconButton(
                          onPressed: () => setState(() => _compactHostMode = true),
                          icon: Icon(Icons.picture_in_picture_alt_rounded,
                              size: 20, color: secondaryText),
                        ),
                      ),
                      Tooltip(
                        message: isDark ? '切换白底皮肤' : '切换黑底皮肤',
                        child: IconButton(
                          onPressed: () => _toggleSkin(isDark),
                          icon: Icon(
                            isDark
                                ? Icons.light_mode_rounded
                                : Icons.dark_mode_rounded,
                            size: 20,
                            color: secondaryText,
                          ),
                        ),
                      ),
                      Tooltip(
                        message: '设置',
                        child: IconButton(
                          onPressed: DesktopTabPage.onAddSetting,
                          icon: Icon(Icons.settings_rounded,
                              size: 20, color: secondaryText),
                        ),
                      ),
                    ],
                  ),
                ),
                // Main single-page scrollable content
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Card 1: Local ID (Left) + Verification Code (Right)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 22, vertical: 18),
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: borderColor),
                          ),
                          child: Row(
                            children: [
                              // Left: Local ID
                              Expanded(
                                flex: 5,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '本机识别码',
                                      style: TextStyle(
                                          fontSize: 13, color: secondaryText),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: SelectableText(
                                            idText.isEmpty ? '获取中...' : idText,
                                            style: TextStyle(
                                              fontSize: 28,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 1.4,
                                              color: primaryText,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        IconButton(
                                          tooltip: '复制本机识别码',
                                          onPressed: () =>
                                              _copyText(idText, '本机识别码'),
                                          icon: Icon(Icons.copy_rounded,
                                              size: 18, color: secondaryText),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 52,
                                margin: const EdgeInsets.symmetric(horizontal: 18),
                                color: borderColor,
                              ),
                              // Right: Verification Code
                              Expanded(
                                flex: 4,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      showOneTime ? '本机验证码' : '长期固定密码',
                                      style: TextStyle(
                                          fontSize: 13, color: secondaryText),
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            showOneTime
                                                ? (_showLocalPassword
                                                    ? (pwdText.isEmpty
                                                        ? '-'
                                                        : pwdText)
                                                    : '••••••')
                                                : '已启用固定密码',
                                            style: TextStyle(
                                              fontSize: showOneTime ? 22 : 16,
                                              fontWeight: FontWeight.w600,
                                              letterSpacing:
                                                  (showOneTime && !_showLocalPassword)
                                                      ? 3.0
                                                      : 1.0,
                                              color: primaryText,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (showOneTime) ...[
                                          IconButton(
                                            tooltip: _showLocalPassword
                                                ? '隐藏验证码'
                                                : '显示验证码',
                                            onPressed: () => setState(() =>
                                                _showLocalPassword =
                                                    !_showLocalPassword),
                                            icon: Icon(
                                              _showLocalPassword
                                                  ? Icons.visibility_rounded
                                                  : Icons.visibility_off_rounded,
                                              size: 18,
                                              color: secondaryText,
                                            ),
                                          ),
                                          IconButton(
                                            tooltip: '刷新验证码',
                                            onPressed: () =>
                                                bind.mainUpdateTemporaryPassword(),
                                            icon: Icon(Icons.refresh_rounded,
                                                size: 18, color: secondaryText),
                                          ),
                                        ] else
                                          IconButton(
                                            tooltip: '安全与密码设置',
                                            onPressed: DesktopTabPage.onAddSetting,
                                            icon: Icon(Icons.edit_outlined,
                                                size: 18, color: secondaryText),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 18),

                        // Card 2: Remote Control Input + Connect Button
                        Text(
                          '远程协助他人',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 48,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: inputBg,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                      color: accent.withOpacity(0.55),
                                      width: 1.2),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      flex: 3,
                                      child: TextField(
                                        controller: _partnerIdController,
                                        style: TextStyle(
                                            fontSize: 15, color: primaryText),
                                        decoration: InputDecoration(
                                          hintText: '请输入伙伴识别码或 IP',
                                          hintStyle: TextStyle(
                                              fontSize: 14,
                                              color: secondaryText),
                                          border: InputBorder.none,
                                          isDense: true,
                                        ),
                                        onSubmitted: (_) => _connectPartner(),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 10),
                                      child: Text('-',
                                          style:
                                              TextStyle(color: secondaryText)),
                                    ),
                                    Expanded(
                                      flex: 2,
                                      child: TextField(
                                        controller: _partnerPwdController,
                                        obscureText: true,
                                        style: TextStyle(
                                            fontSize: 15, color: primaryText),
                                        decoration: InputDecoration(
                                          hintText: '验证码（可为空）',
                                          hintStyle: TextStyle(
                                              fontSize: 14,
                                              color: secondaryText),
                                          border: InputBorder.none,
                                          isDense: true,
                                        ),
                                        onSubmitted: (_) => _connectPartner(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            SizedBox(
                              height: 48,
                              width: 126,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: accent,
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                onPressed: _connectPartner,
                                child: const Text(
                                  '连接',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // Desktop / File mode selector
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
                            const SizedBox(width: 20),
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
                        const SizedBox(height: 22),

                        // Card 3: History Devices Grid
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '历史连接设备',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                            Text(
                              '点击卡片直接连接 · 点铅笔改备注名',
                              style:
                                  TextStyle(fontSize: 12, color: secondaryText),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildHistoryGrid(
                          isDark: isDark,
                          cardBg: cardBg,
                          borderColor: borderColor,
                          primaryText: primaryText,
                          secondaryText: secondaryText,
                          accent: accent,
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
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 16,
              color: selected ? accent : textColor.withOpacity(0.45),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                color: selected ? textColor : textColor.withOpacity(0.65),
                fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryGrid({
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
        padding: const EdgeInsets.symmetric(vertical: 36),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          children: [
            Icon(Icons.history_rounded,
                size: 32, color: secondaryText.withOpacity(0.6)),
            const SizedBox(height: 8),
            Text(
              '暂无历史连接设备，在上方输入识别码连接后会自动保存',
              style: TextStyle(fontSize: 13, color: secondaryText),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth >= 680
            ? 3
            : (constraints.maxWidth >= 420 ? 2 : 1);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            childAspectRatio: 2.15,
          ),
          itemCount: peers.length,
          itemBuilder: (context, index) {
            final peer = peers[index];
            final displayTitle =
                peer.alias.isNotEmpty ? peer.alias : formatID(peer.id);
            final subtitle = peer.alias.isNotEmpty
                ? formatID(peer.id)
                : (peer.hostname.isNotEmpty ? peer.hostname : peer.platform);

            return Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _connectPartner(overrideId: peer.id),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    gradient: isDark
                        ? const LinearGradient(
                            colors: [Color(0xFF22293D), Color(0xFF1B2030)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : const LinearGradient(
                            colors: [Color(0xFFFFFFFF), Color(0xFFF8FAFF)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: peer.online
                          ? accent.withOpacity(0.45)
                          : borderColor,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Icon(
                            _platformIcon(peer.platform),
                            size: 18,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: peer.online
                                  ? const Color(0xFF22C55E)
                                  : secondaryText.withOpacity(0.45),
                            ),
                          ),
                          const Spacer(),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _showRenameDialog(peer),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.edit_outlined,
                                  size: 15, color: secondaryText),
                            ),
                          ),
                          const SizedBox(width: 2),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => _deletePeer(peer),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.close_rounded,
                                  size: 15, color: secondaryText),
                            ),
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
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: primaryText,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: secondaryText,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
