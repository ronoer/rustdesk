import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/common.dart';
import 'package:flutter_hbb/consts.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:provider/provider.dart';

/// Collapsible translucent floating control bar for mobile-to-PC sessions.
///
/// Provides one-handed access to mouse left/right clicks, drag-lock toggle,
/// a vertical scroll wheel strip, and an expandable row of common desktop
/// shortcut keys (Esc, Ctrl+C/V, Alt+Tab, Win, arrow keys, Enter, Backspace).
class PcFloatingControlBar extends StatefulWidget {
  final FFI ffi;

  const PcFloatingControlBar({
    super.key,
    required this.ffi,
  });

  @override
  State<PcFloatingControlBar> createState() => _PcFloatingControlBarState();
}

class _PcFloatingControlBarState extends State<PcFloatingControlBar> {
  bool _expanded = true;
  bool _showShortcuts = false;
  bool _dragLocked = false;
  double _scrollAccumDy = 0.0;

  // Threshold (in logical pixels) per wheel tick when dragging the scroll strip.
  static const double _kScrollStepPx = 14.0;

  InputModel get _inputModel => widget.ffi.inputModel;
  FfiModel get _ffiModel => widget.ffi.ffiModel;
  bool get _isMacPeer => _ffiModel.pi.platform == kPeerPlatformMacOS;

  @override
  void dispose() {
    if (_dragLocked) {
      unawaited(_inputModel.sendMouse('up', MouseButtons.left));
      _dragLocked = false;
    }
    super.dispose();
  }

  Future<void> _tapLeft() async {
    HapticFeedback.selectionClick();
    if (_dragLocked) {
      await _releaseDragLock();
      return;
    }
    await _inputModel.tap(MouseButtons.left);
  }

  Future<void> _tapRight() async {
    HapticFeedback.selectionClick();
    await _inputModel.tap(MouseButtons.right);
  }

  Future<void> _toggleDragLock() async {
    HapticFeedback.mediumImpact();
    if (_dragLocked) {
      await _releaseDragLock();
    } else {
      await _inputModel.sendMouse('down', MouseButtons.left);
      if (mounted) {
        setState(() => _dragLocked = true);
      }
    }
  }

  Future<void> _releaseDragLock() async {
    await _inputModel.sendMouse('up', MouseButtons.left);
    if (mounted) {
      setState(() => _dragLocked = false);
    }
  }

  void _onScrollDragUpdate(DragUpdateDetails details) {
    _scrollAccumDy += details.delta.dy;
    while (_scrollAccumDy.abs() >= _kScrollStepPx) {
      // Dragging finger down scrolls down (negative wheel y in InputModel);
      // dragging finger up scrolls up (positive wheel y).
      final int step = _scrollAccumDy > 0 ? -1 : 1;
      _scrollAccumDy -= _scrollAccumDy > 0 ? _kScrollStepPx : -_kScrollStepPx;
      unawaited(_inputModel.scroll(step));
    }
  }

  void _onScrollDragEnd(DragEndDetails details) {
    _scrollAccumDy = 0.0;
  }

  void _sendKey(String vkName) {
    HapticFeedback.selectionClick();
    _inputModel.inputKey(vkName);
  }

  void _sendCombo({
    bool ctrl = false,
    bool alt = false,
    bool command = false,
    required String key,
  }) {
    HapticFeedback.selectionClick();
    final oldCtrl = _inputModel.ctrl;
    final oldAlt = _inputModel.alt;
    final oldCommand = _inputModel.command;
    if (ctrl) _inputModel.ctrl = true;
    if (alt) _inputModel.alt = true;
    if (command) _inputModel.command = true;
    _inputModel.inputKey(key);
    _inputModel.ctrl = oldCtrl;
    _inputModel.alt = oldAlt;
    _inputModel.command = oldCommand;
  }

  Widget _buildPrimaryButton({
    required String label,
    IconData? icon,
    required VoidCallback onPressed,
    bool active = false,
  }) {
    return Material(
      color: active ? MyTheme.accent.withOpacity(0.9) : Colors.white.withOpacity(0.12),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 16, color: Colors.white),
                if (label.isNotEmpty) const SizedBox(width: 4),
              ],
              if (label.isNotEmpty)
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildShortcutChip({
    required String label,
    IconData? icon,
    required VoidCallback onPressed,
  }) {
    return Material(
      color: Colors.white.withOpacity(0.14),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
          child: icon != null
              ? Icon(icon, size: 16, color: Colors.white)
              : Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _buildVerticalScrollStrip() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: _onScrollDragUpdate,
      onVerticalDragEnd: _onScrollDragEnd,
      child: Container(
        width: 40,
        height: 112,
        decoration: BoxDecoration(
          color: const Color(0xCC181A20),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white24, width: 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            InkWell(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              onTap: () {
                HapticFeedback.selectionClick();
                unawaited(_inputModel.scroll(2));
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Icon(Icons.keyboard_arrow_up, size: 18, color: Colors.white70),
              ),
            ),
            const Icon(Icons.drag_handle, size: 16, color: Colors.white54),
            InkWell(
              borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
              onTap: () {
                HapticFeedback.selectionClick();
                unawaited(_inputModel.scroll(-2));
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(vertical: 6),
                child: Icon(Icons.keyboard_arrow_down, size: 18, color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShortcutsRow() {
    final isMac = _isMacPeer;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xCC181A20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24, width: 1),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildShortcutChip(label: 'Esc', onPressed: () => _sendKey('VK_ESCAPE')),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: isMac ? 'Cmd+C' : 'Ctrl+C',
              onPressed: () => _sendCombo(
                ctrl: !isMac,
                command: isMac,
                key: 'VK_C',
              ),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: isMac ? 'Cmd+V' : 'Ctrl+V',
              onPressed: () => _sendCombo(
                ctrl: !isMac,
                command: isMac,
                key: 'VK_V',
              ),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: 'Alt+Tab',
              onPressed: () => _sendCombo(alt: true, key: 'VK_TAB'),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: isMac ? 'Cmd' : 'Win',
              onPressed: () => _sendKey('Meta'),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: '',
              icon: Icons.arrow_upward,
              onPressed: () => _sendKey('VK_UP'),
            ),
            const SizedBox(width: 4),
            _buildShortcutChip(
              label: '',
              icon: Icons.arrow_downward,
              onPressed: () => _sendKey('VK_DOWN'),
            ),
            const SizedBox(width: 4),
            _buildShortcutChip(
              label: '',
              icon: Icons.arrow_back,
              onPressed: () => _sendKey('VK_LEFT'),
            ),
            const SizedBox(width: 4),
            _buildShortcutChip(
              label: '',
              icon: Icons.arrow_forward,
              onPressed: () => _sendKey('VK_RIGHT'),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: 'Enter',
              onPressed: () => _sendKey('VK_RETURN'),
            ),
            const SizedBox(width: 6),
            _buildShortcutChip(
              label: 'Back',
              onPressed: () => _sendKey('VK_BACK'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCollapsedPill() {
    return Positioned(
      left: 12,
      bottom: 14,
      child: Material(
        color: const Color(0xCC181A20),
        borderRadius: BorderRadius.circular(24),
        elevation: 4,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => setState(() => _expanded = true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                color: _dragLocked ? MyTheme.accent : Colors.white24,
                width: 1,
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.mouse,
                  size: 16,
                  color: _dragLocked ? MyTheme.accent : Colors.white,
                ),
                const SizedBox(width: 4),
                const Text(
                  '操控条',
                  style: TextStyle(color: Colors.white, fontSize: 12),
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
    final ffiModel = Provider.of<FfiModel>(context);
    if (ffiModel.isPeerAndroid ||
        ffiModel.viewOnly ||
        !ffiModel.keyboard ||
        ffiModel.pi.displays.isEmpty) {
      return const Offstage();
    }

    if (!_expanded) {
      return Stack(
        children: [
          _buildCollapsedPill(),
        ],
      );
    }

    return Stack(
      children: [
        // Right-side vertical scroll wheel strip for effortless one-handed scrolling.
        Positioned(
          right: 10,
          bottom: 76,
          child: _buildVerticalScrollStrip(),
        ),
        // Bottom collapsible translucent control bar + expandable shortcuts row.
        Positioned(
          left: 10,
          right: 60,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_showShortcuts) _buildShortcutsRow(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xCC181A20),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white24, width: 1),
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildPrimaryButton(
                        label: '',
                        icon: Icons.keyboard_arrow_down,
                        onPressed: () => setState(() => _expanded = false),
                      ),
                      const SizedBox(width: 6),
                      _buildPrimaryButton(
                        label: '左键',
                        onPressed: () => unawaited(_tapLeft()),
                      ),
                      const SizedBox(width: 6),
                      _buildPrimaryButton(
                        label: '右键',
                        onPressed: () => unawaited(_tapRight()),
                      ),
                      const SizedBox(width: 6),
                      _buildPrimaryButton(
                        label: _dragLocked ? '拖拽中' : '拖拽锁',
                        icon: _dragLocked ? Icons.lock : Icons.lock_open,
                        active: _dragLocked,
                        onPressed: () => unawaited(_toggleDragLock()),
                      ),
                      const SizedBox(width: 6),
                      _buildPrimaryButton(
                        label: '快捷键',
                        icon: _showShortcuts
                            ? Icons.keyboard_hide
                            : Icons.keyboard,
                        active: _showShortcuts,
                        onPressed: () =>
                            setState(() => _showShortcuts = !_showShortcuts),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
