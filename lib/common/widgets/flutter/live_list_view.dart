// Copyright 2014 The Flutter Authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

// ignore_for_file: prefer_initializing_formals

import 'package:flutter/rendering.dart' show RenderSliverList;
import 'package:flutter/widgets.dart';

class LiveListView extends ListView {
  LiveListView.separated({
    super.key,
    super.scrollDirection,
    super.controller,
    super.primary,
    super.physics,
    super.padding,
    required super.itemBuilder,
    super.findItemIndexCallback,
    required super.separatorBuilder,
    required super.itemCount,
    super.addAutomaticKeepAlives,
    super.addRepaintBoundaries,
    super.addSemanticIndexes,
    super.scrollCacheExtent,
    super.dragStartBehavior,
    super.keyboardDismissBehavior,
    super.restorationId,
    super.clipBehavior,
    super.hitTestBehavior,
    this.initialIndex = 0,
  }) : super.separated();

  final int initialIndex;

  @override
  Widget buildChildLayout(BuildContext context) {
    return LiveSliverList(
      delegate: childrenDelegate,
      initialIndex: initialIndex,
    );
  }
}

class LiveSliverList extends SliverList {
  const LiveSliverList({
    super.key,
    required super.delegate,
    this.initialIndex = 0,
  });

  final int initialIndex;

  @override
  RenderSliverList createRenderObject(BuildContext context) {
    final element = context as SliverMultiBoxAdaptorElement;
    return RenderLiveSliverList(
      childManager: element,
      initialIndex: initialIndex,
    );
  }
}

class RenderLiveSliverList extends RenderSliverList {
  RenderLiveSliverList({
    required super.childManager,
    this.initialIndex = 0,
  });

  @override
  int initialIndex;
}
