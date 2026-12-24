/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

import 'dart:math' as math;

import 'package:PiliPlus/common/widgets/custom_offset.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/rendering.dart'
    show
        ClipRectLayer,
        RenderSliverPersistentHeader,
        SliverConstraints,
        SliverGeometry;
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

part 'rendering/sliver_persistent_header.dart';

typedef DynAppBarLayoutCallback = void Function(
  double height,
  double topPadding,
);

/// [SliverAppBar]
class DynamicSliverAppBar extends StatelessWidget {
  const DynamicSliverAppBar({
    super.key,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.title,
    this.actions,
    this.automaticallyImplyActions = true,
    this.flexibleSpace,
    this.bottom,
    this.elevation,
    this.scrolledUnderElevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.forceElevated = false,
    this.backgroundColor,
    this.foregroundColor,
    this.iconTheme,
    this.actionsIconTheme,
    this.primary = true,
    this.centerTitle,
    this.excludeHeaderSemantics = false,
    this.titleSpacing,
    this.shape,
    this.toolbarHeight = kToolbarHeight,
    this.leadingWidth,
    this.toolbarTextStyle,
    this.titleTextStyle,
    this.systemOverlayStyle,
    this.forceMaterialTransparency = false,
    this.useDefaultSemanticsOrder = true,
    this.clipBehavior,
    this.actionsPadding,
    this.layoutCallback,
    double? maxExtent,
  }) : _variant = SliverAppVariant.small,
       maxExtent = maxExtent ?? .infinity;

  const DynamicSliverAppBar.medium({
    super.key,
    this.leading,
    this.automaticallyImplyLeading = true,
    this.title,
    this.actions,
    this.automaticallyImplyActions = true,
    this.flexibleSpace,
    this.bottom,
    this.elevation,
    this.scrolledUnderElevation,
    this.shadowColor,
    this.surfaceTintColor,
    this.forceElevated = false,
    this.backgroundColor,
    this.foregroundColor,
    this.iconTheme,
    this.actionsIconTheme,
    this.primary = true,
    this.centerTitle,
    this.excludeHeaderSemantics = false,
    this.titleSpacing,
    this.shape,
    this.toolbarHeight = kToolbarHeight,
    this.leadingWidth,
    this.toolbarTextStyle,
    this.titleTextStyle,
    this.systemOverlayStyle,
    this.forceMaterialTransparency = false,
    this.useDefaultSemanticsOrder = true,
    this.clipBehavior,
    this.actionsPadding,
    this.layoutCallback,
    double? maxExtent,
  }) : _variant = SliverAppVariant.medium,
       maxExtent = maxExtent ?? .infinity;

  final DynAppBarLayoutCallback? layoutCallback;
  final Widget? leading;
  final bool automaticallyImplyLeading;
  final Widget? title;
  final List<Widget>? actions;
  final bool automaticallyImplyActions;
  final Widget? flexibleSpace;
  final PreferredSizeWidget? bottom;
  final double? elevation;
  final double? scrolledUnderElevation;
  final Color? shadowColor;
  final Color? surfaceTintColor;
  final bool forceElevated;
  final Color? backgroundColor;
  final Color? foregroundColor;
  final IconThemeData? iconTheme;
  final IconThemeData? actionsIconTheme;
  final bool primary;
  final bool? centerTitle;
  final bool excludeHeaderSemantics;
  final double? titleSpacing;
  final ShapeBorder? shape;
  final double toolbarHeight;
  final double? leadingWidth;
  final TextStyle? toolbarTextStyle;
  final TextStyle? titleTextStyle;
  final SystemUiOverlayStyle? systemOverlayStyle;
  final bool forceMaterialTransparency;
  final bool useDefaultSemanticsOrder;
  final Clip? clipBehavior;
  final EdgeInsetsGeometry? actionsPadding;
  final double maxExtent;
  final SliverAppVariant _variant;

  @override
  Widget build(BuildContext context) {
    final double bottomHeight = bottom?.preferredSize.height ?? 0.0;
    final double topPadding = primary
        ? MediaQuery.viewPaddingOf(context).top
        : 0.0;
    final double effectiveCollapsedHeight =
        topPadding + toolbarHeight + bottomHeight;

    return _SliverPinnedHeader(
      layoutCallback: layoutCallback == null
          ? null
          : (height) => layoutCallback!(height, topPadding),
      delegate: _SliverAppBarDelegate(
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        title: title,
        actions: actions,
        automaticallyImplyActions: automaticallyImplyActions,
        flexibleSpace: flexibleSpace,
        bottom: bottom,
        elevation: elevation,
        scrolledUnderElevation: scrolledUnderElevation,
        shadowColor: shadowColor,
        surfaceTintColor: surfaceTintColor,
        forceElevated: forceElevated,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        iconTheme: iconTheme,
        actionsIconTheme: actionsIconTheme,
        primary: primary,
        centerTitle: centerTitle,
        excludeHeaderSemantics: excludeHeaderSemantics,
        titleSpacing: titleSpacing,
        collapsedHeight: effectiveCollapsedHeight,
        topPadding: topPadding,
        shape: shape,
        toolbarHeight: toolbarHeight,
        leadingWidth: leadingWidth,
        toolbarTextStyle: toolbarTextStyle,
        titleTextStyle: titleTextStyle,
        systemOverlayStyle: systemOverlayStyle,
        forceMaterialTransparency: forceMaterialTransparency,
        useDefaultSemanticsOrder: useDefaultSemanticsOrder,
        clipBehavior: clipBehavior,
        variant: _variant,
        actionsPadding: actionsPadding,
        maxExtent: maxExtent,
      ),
    );
  }
}

class _SliverAppBarDelegate extends SliverAppBarDelegate {
  _SliverAppBarDelegate({
    required super.leading,
    required super.automaticallyImplyLeading,
    required super.title,
    required super.actions,
    required super.automaticallyImplyActions,
    required super.flexibleSpace,
    required super.bottom,
    required super.elevation,
    required super.scrolledUnderElevation,
    required super.shadowColor,
    required super.surfaceTintColor,
    required super.forceElevated,
    required super.backgroundColor,
    required super.foregroundColor,
    required super.iconTheme,
    required super.actionsIconTheme,
    required super.primary,
    required super.centerTitle,
    required super.excludeHeaderSemantics,
    required super.titleSpacing,
    required super.collapsedHeight,
    required super.topPadding,
    required super.shape,
    required super.toolbarHeight,
    required super.leadingWidth,
    required super.toolbarTextStyle,
    required super.titleTextStyle,
    required super.systemOverlayStyle,
    required super.forceMaterialTransparency,
    required super.useDefaultSemanticsOrder,
    required super.clipBehavior,
    required super.variant,
    required super.actionsPadding,
    this.maxExtent = .infinity,
  }) : super(
         vsync: null,
         pinned: true,
         floating: false,
         expandedHeight: null,
         snapConfiguration: null,
         stretchConfiguration: null,
         showOnScreenConfiguration: null,
         accessibleNavigation: false,
       );

  @override
  double get minExtent => collapsedHeight;

  @override
  final double maxExtent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent, {
    double? childExtent,
  }) {
    childExtent ??= maxExtent;
    final bool isScrolledUnder =
        overlapsContent ||
        forceElevated ||
        (shrinkOffset > childExtent - minExtent - .1);
    final effectiveTitle = switch (variant) {
      SliverAppVariant.small => title,
      _ => AnimatedOpacity(
        opacity: isScrolledUnder ? 1 : 0,
        duration: const Duration(milliseconds: 500),
        curve: const Cubic(0.2, 0.0, 0.0, 1.0),
        child: title,
      ),
    };

    return FlexibleSpaceBar.createSettings(
      minExtent: minExtent,
      maxExtent: childExtent,
      currentExtent: math.max(minExtent, childExtent - shrinkOffset),
      isScrolledUnder: isScrolledUnder,
      hasLeading: leading != null || automaticallyImplyLeading,
      child: AppBar(
        clipBehavior: clipBehavior,
        leading: leading,
        automaticallyImplyLeading: automaticallyImplyLeading,
        title: effectiveTitle,
        actions: actions,
        automaticallyImplyActions: automaticallyImplyActions,
        flexibleSpace: flexibleSpace == null
            ? null
            : IgnorePointer(
                ignoring: isScrolledUnder,
                child: DynamicFlexibleSpaceBar(background: flexibleSpace!),
              ),
        bottom: bottom,
        elevation: isScrolledUnder ? elevation : 0.0,
        scrolledUnderElevation: scrolledUnderElevation,
        shadowColor: shadowColor,
        surfaceTintColor: surfaceTintColor,
        backgroundColor: backgroundColor,
        foregroundColor: foregroundColor,
        iconTheme: iconTheme,
        actionsIconTheme: actionsIconTheme,
        primary: primary,
        centerTitle: centerTitle,
        excludeHeaderSemantics: excludeHeaderSemantics,
        titleSpacing: titleSpacing,
        shape: shape,
        leadingWidth: leadingWidth,
        toolbarTextStyle: toolbarTextStyle,
        titleTextStyle: titleTextStyle,
        systemOverlayStyle: systemOverlayStyle,
        forceMaterialTransparency: forceMaterialTransparency,
        useDefaultSemanticsOrder: useDefaultSemanticsOrder,
        actionsPadding: actionsPadding,
      ),
    );
  }
}

/// ref [FlexibleSpaceBar]
class DynamicFlexibleSpaceBar extends StatelessWidget {
  const DynamicFlexibleSpaceBar({
    super.key,
    required this.background,
    this.collapseMode = CollapseMode.parallax,
  });

  final Widget background;

  final CollapseMode collapseMode;

  static double _getCollapsePadding(
    CollapseMode collapseMode,
    double t,
    FlexibleSpaceBarSettings settings,
  ) {
    switch (collapseMode) {
      case CollapseMode.pin:
        return -(settings.maxExtent - settings.currentExtent);
      case CollapseMode.none:
        return 0.0;
      case CollapseMode.parallax:
        final double deltaExtent = settings.maxExtent - settings.minExtent;
        return -Tween<double>(begin: 0.0, end: deltaExtent / 4.0).transform(t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = context
        .dependOnInheritedWidgetOfExactType<FlexibleSpaceBarSettings>()!;

    final double opacity;
    final double topPadding;

    if (settings.maxExtent == .infinity) {
      opacity = 1.0;
      topPadding = 0.0;
    } else {
      final double deltaExtent = settings.maxExtent - settings.minExtent;

      // 0.0 -> Expanded
      // 1.0 -> Collapsed to toolbar
      final double t = clampDouble(
        1.0 - (settings.currentExtent - settings.minExtent) / deltaExtent,
        0.0,
        1.0,
      );

      final double fadeStart = math.max(
        0.0,
        1.0 - kToolbarHeight / deltaExtent,
      );
      const fadeEnd = 1.0;
      assert(fadeStart <= fadeEnd);
      // If the min and max extent are the same, the app bar cannot collapse
      // and the content should be visible, so opacity = 1.
      opacity = settings.maxExtent == settings.minExtent
          ? 1.0
          : 1.0 - Interval(fadeStart, fadeEnd).transform(t);

      topPadding = _getCollapsePadding(collapseMode, t, settings);
    }

    return CustomOffset(
      offset: Offset(0.0, topPadding),
      child: FlexibleSpaceHeaderOpacity(
        // IOS is relying on this semantics node to correctly traverse
        // through the app bar when it is collapsed.
        alwaysIncludeSemantics: true,
        opacity: opacity,
        child: background,
      ),
    );
  }
}
