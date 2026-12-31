import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/desktop/widgets/install_directory_confirmation.dart';
import 'package:flutter_hbb/models/platform_model.dart';
import 'package:get/get.dart';
import 'package:path/path.dart';
import 'package:window_manager/window_manager.dart';

class InstallPage extends StatefulWidget {
  const InstallPage({Key? key}) : super(key: key);

  @override
  State<InstallPage> createState() => _InstallPageState();
}

class _InstallPageState extends State<InstallPage> with WindowListener {
  late final TextEditingController controller;
  final RxBool startmenu = true.obs;
  final RxBool desktopicon = true.obs;
  final RxBool showProgress = false.obs;
  final RxBool btnEnabled = true.obs;
  final RxBool cancelEnabled = true.obs;

  _InstallPageState() {
    String defaultPath = bind.installInstallPath();
    if (Platform.isWindows) {
      if (Directory(r'D:\').existsSync()) {
        defaultPath = r'D:\远程互联';
      } else {
        defaultPath = r'C:\Program Files\远程互联';
      }
    }
    controller = TextEditingController(text: defaultPath);
    final installOptions = jsonDecode(bind.installInstallOptions());
    startmenu.value = installOptions['STARTMENUSHORTCUTS'] != '0';
    desktopicon.value = installOptions['DESKTOPSHORTCUTS'] != '0';
  }

  @override
  void initState() {
    windowManager.addListener(this);
    super.initState();
  }

  @override
  void dispose() {
    windowManager.removeListener(this);
    controller.dispose();
    super.dispose();
  }

  @override
  void onWindowClose() {
    gFFI.close();
    super.onWindowClose();
    windowManager.setPreventClose(false);
    windowManager.close();
  }

  Future<void> install() async {
    if (!btnEnabled.value) return;
    final installPath = controller.text;
    void doInstall() {
      btnEnabled.value = false;
      cancelEnabled.value = false;
      showProgress.value = true;
      String args = '';
      if (startmenu.value) args += ' startmenu';
      if (desktopicon.value) args += ' desktopicon';
      bind.installInstallMe(options: args, path: installPath);
    }

    btnEnabled.value = false;
    try {
      final confirmed =
          await confirmInstallDirectory(this.context, targetPath: installPath);
      if (!mounted || !confirmed) return;
      doInstall();
    } finally {
      if (mounted && !showProgress.value) btnEnabled.value = true;
    }
  }

  Future<void> selectInstallPath() async {
    String? installPath = await FilePicker.platform
        .getDirectoryPath(initialDirectory: controller.text);
    if (installPath != null) {
      controller.text = join(installPath, '远程互联');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF111318) : const Color(0xFFF7F8FC);
    final cardColor = isDark ? const Color(0xFF1A1E29) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF282F42) : const Color(0xFFE6EAF2);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent = isDark ? const Color(0xFF6366F1) : const Color(0xFF555CB8);

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Scaffold(
        backgroundColor: bgColor,
        body: Container(
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Column(
            children: [
              // 顶部拖拽标题栏（禁止双击最大化）
              GestureDetector(
                behavior: HitTestBehavior.translucent,
                onPanStart: (_) => windowManager.startDragging(),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
                  child: Row(
                    children: [
                      ShaderMask(
                        shaderCallback: (bounds) => const LinearGradient(
                          colors: [
                            Color(0xFF7C3AED),
                            Color(0xFF555CB8),
                            Color(0xFF2563EB),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ).createShader(bounds),
                        blendMode: BlendMode.srcIn,
                        child: Image.asset(
                          'assets/x_logo_cloud.png',
                          width: 24,
                          height: 24,
                          fit: BoxFit.contain,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '安装 远程互联',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: primaryText,
                        ),
                      ),
                      const Spacer(),
                      _InstallIconBtn(
                        icon: Icons.remove_rounded,
                        color: secondaryText,
                        onTap: () => windowManager.minimize(),
                      ),
                      const SizedBox(width: 4),
                      _InstallIconBtn(
                        icon: Icons.close_rounded,
                        color: secondaryText,
                        onTap: () {
                          if (cancelEnabled.value) {
                            windowManager.close();
                          }
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // 主体内容
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 2, 18, 18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 安装路径卡片
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '安装路径',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: primaryText,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    height: 34,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF13161F)
                                          : const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(9),
                                      border: Border.all(
                                          color: borderColor, width: 1),
                                    ),
                                    alignment: Alignment.centerLeft,
                                    child: TextField(
                                      controller: controller,
                                      readOnly: false,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: primaryText,
                                      ),
                                      decoration: const InputDecoration(
                                        isDense: true,
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.zero,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Obx(
                                  () => _InstallOutlineBtn(
                                    label: '更改路径',
                                    icon: Icons.folder_outlined,
                                    isDark: isDark,
                                    borderColor: borderColor,
                                    textColor: primaryText,
                                    onTap: btnEnabled.value
                                        ? selectInstallPath
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                            ValueListenableBuilder<TextEditingValue>(
                              valueListenable: controller,
                              builder: (context, value, child) => Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: InstallDirectoryWarning(
                                  directoryPath: value.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 安装选项卡片
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 6),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor, width: 1),
                        ),
                        child: Column(
                          children: [
                            Obx(
                              () => _InstallSwitchRow(
                                title: '创建开始菜单快捷方式',
                                value: startmenu.value,
                                accent: accent,
                                primaryText: primaryText,
                                isDark: isDark,
                                enabled: btnEnabled.value,
                                onChanged: (v) => startmenu.value = v,
                              ),
                            ),
                            Divider(height: 1, color: borderColor),
                            Obx(
                              () => _InstallSwitchRow(
                                title: '创建桌面图标',
                                value: desktopicon.value,
                                accent: accent,
                                primaryText: primaryText,
                                isDark: isDark,
                                enabled: btnEnabled.value,
                                onChanged: (v) => desktopicon.value = v,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // 说明文字
                      Row(
                        children: [
                          Icon(
                            Icons.verified_user_outlined,
                            size: 14,
                            color: accent,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '安装将注册系统后台服务，支持开机自动静默驻留托盘并随时被控',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: secondaryText,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const Spacer(),

                      // 安装进度条
                      Obx(
                        () => showProgress.value
                            ? Padding(
                                padding: const EdgeInsets.only(bottom: 10),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    minHeight: 4,
                                    color: accent,
                                    backgroundColor: borderColor,
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),

                      // 底部操作按钮
                      Row(
                        children: [
                          Offstage(
                            offstage: bind.installShowRunWithoutInstall(),
                            child: Obx(
                              () => _InstallOutlineBtn(
                                label: '直接运行',
                                isDark: isDark,
                                borderColor: borderColor,
                                textColor: secondaryText,
                                onTap: btnEnabled.value
                                    ? () => bind.installRunWithoutInstall()
                                    : null,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Obx(
                            () => _InstallOutlineBtn(
                              label: '取消',
                              isDark: isDark,
                              borderColor: borderColor,
                              textColor: primaryText,
                              onTap: cancelEnabled.value
                                  ? () => windowManager.close()
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Obx(
                            () => _InstallPrimaryBtn(
                              label: showProgress.value ? '正在安装...' : '同意并安装',
                              enabled: btnEnabled.value,
                              onTap: btnEnabled.value ? install : null,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstallIconBtn extends StatefulWidget {
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _InstallIconBtn({
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_InstallIconBtn> createState() => _InstallIconBtnState();
}

class _InstallIconBtnState extends State<_InstallIconBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hoverBg =
        isDark ? Colors.white.withOpacity(0.08) : Colors.black.withOpacity(0.06);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 50),
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: _hovered ? hoverBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(widget.icon, size: 16, color: widget.color),
        ),
      ),
    );
  }
}

class _InstallSwitchRow extends StatelessWidget {
  final String title;
  final bool value;
  final Color accent;
  final Color primaryText;
  final bool isDark;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _InstallSwitchRow({
    required this.title,
    required this.value,
    required this.accent,
    required this.primaryText,
    required this.isDark,
    required this.enabled,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? () => onChanged(!value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(fontSize: 12.5, color: primaryText),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 140),
              width: 34,
              height: 19,
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: value
                    ? accent
                    : (isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFCBD5E1)),
                borderRadius: BorderRadius.circular(999),
              ),
              child: AnimatedAlign(
                duration: const Duration(milliseconds: 140),
                alignment:
                    value ? Alignment.centerRight : Alignment.centerLeft,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InstallOutlineBtn extends StatefulWidget {
  final String label;
  final IconData? icon;
  final bool isDark;
  final Color borderColor;
  final Color textColor;
  final VoidCallback? onTap;

  const _InstallOutlineBtn({
    required this.label,
    this.icon,
    required this.isDark,
    required this.borderColor,
    required this.textColor,
    this.onTap,
  });

  @override
  State<_InstallOutlineBtn> createState() => _InstallOutlineBtnState();
}

class _InstallOutlineBtnState extends State<_InstallOutlineBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final hoverBg = widget.isDark
        ? Colors.white.withOpacity(0.08)
        : Colors.black.withOpacity(0.05);
    final baseBg = widget.isDark ? const Color(0xFF1E2330) : Colors.white;
    return MouseRegion(
      cursor: widget.onTap != null
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 50),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: (_hovered && widget.onTap != null) ? hoverBg : baseBg,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: widget.borderColor, width: 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 14, color: widget.textColor),
                const SizedBox(width: 5),
              ],
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: widget.onTap != null
                      ? widget.textColor
                      : widget.textColor.withOpacity(0.45),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InstallPrimaryBtn extends StatefulWidget {
  final String label;
  final bool enabled;
  final VoidCallback? onTap;

  const _InstallPrimaryBtn({
    required this.label,
    required this.enabled,
    this.onTap,
  });

  @override
  State<_InstallPrimaryBtn> createState() => _InstallPrimaryBtnState();
}

class _InstallPrimaryBtnState extends State<_InstallPrimaryBtn> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: widget.enabled
          ? SystemMouseCursors.click
          : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 60),
          height: 34,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: !widget.enabled
                  ? [const Color(0xFF94A3B8), const Color(0xFF94A3B8)]
                  : _hovered
                      ? [const Color(0xFF8B5CF6), const Color(0xFF3B82F6)]
                      : [const Color(0xFF7C3AED), const Color(0xFF2563EB)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(9),
          ),
          alignment: Alignment.center,
          child: Text(
            widget.label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ),
      ),
    );
  }
}
