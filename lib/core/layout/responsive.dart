import 'package:flutter/widgets.dart';

/// 响应式布局断点工具：统一判断当前窗口是否使用桌面端宽屏布局
class Responsive {
  const Responsive._();

  /// 桌面端布局宽度阈值（>= 840px 启用左侧导航与多栏工作区）
  static const double desktopBreakpoint = 840.0;

  static bool isDesktop(BuildContext context) =>
      isDesktopWidth(MediaQuery.sizeOf(context).width);

  static bool isDesktopWidth(double width) => width >= desktopBreakpoint;
}
