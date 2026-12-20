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

import 'package:PiliPlus/common/widgets/slotted_layout_helper.dart';
import 'package:material_ui/material_ui.dart';

enum TeamInfoType { home, status, away }

class TeamInfoLayout
    extends SlottedMultiChildRenderObjectWidget<TeamInfoType, RenderBox> {
  const TeamInfoLayout({
    super.key,
    required this.homeTeam,
    required this.status,
    required this.awayTeam,
  });

  final Widget homeTeam;
  final Widget status;
  final Widget awayTeam;

  @override
  Widget childForSlot(TeamInfoType slot) => switch (slot) {
    .home => homeTeam,
    .status => status,
    .away => awayTeam,
  };

  @override
  RenderTeamInfoLayout createRenderObject(BuildContext context) {
    return RenderTeamInfoLayout();
  }

  @override
  Iterable<TeamInfoType> get slots => TeamInfoType.values;
}

const _spacing = 40.0;

class RenderTeamInfoLayout extends RenderBox
    with
        SlottedContainerRenderObjectMixin<TeamInfoType, RenderBox>,
        SlottedLayoutMixin {
  RenderBox get home => childForSlot(.home)!;
  RenderBox get status => childForSlot(.status)!;
  RenderBox get away => childForSlot(.away)!;

  @override
  Iterable<TeamInfoType> get slots => TeamInfoType.values;

  @override
  void performLayout() {
    final constraints = this.constraints;
    final c = constraints..loosen();

    final home = this.home;
    final homeSize = (home..layout(c, parentUsesSize: true)).size;

    final status = this.status;
    final statusSize = (status..layout(c, parentUsesSize: true)).size;

    final away = this.away;
    final awaySize = (away..layout(c, parentUsesSize: true)).size;

    final height = math.max(
      awaySize.height,
      math.max(homeSize.height, statusSize.height),
    );
    final maxTeamWidth = math.max(homeSize.width, awaySize.width);
    final width = (maxTeamWidth + _spacing) * 2 + statusSize.width;

    final maxWidth = constraints.maxWidth;
    double dx = maxWidth > width ? 0 : (maxWidth - width) / 2;
    setOffset(
      home,
      Offset(
        dx +
            (maxTeamWidth > homeSize.width
                ? (maxTeamWidth - homeSize.width) / 2
                : 0),
        (height - homeSize.height) / 2,
      ),
    );
    dx += maxTeamWidth + _spacing;
    setOffset(
      status,
      Offset(
        dx,
        (height - statusSize.height) / 2,
      ),
    );
    dx +=
        statusSize.width +
        _spacing +
        (maxTeamWidth > awaySize.width
            ? (maxTeamWidth - awaySize.width) / 2
            : 0);
    setOffset(
      away,
      Offset(
        dx,
        (height - awaySize.height) / 2,
      ),
    );

    size = constraints.constrainDimensions(width, height);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    for (final child in children) {
      context.paintChild(child, getOffset(child) + offset);
    }
  }
}
