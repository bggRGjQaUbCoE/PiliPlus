import 'package:PiliPlus/common/widgets/modal_bottom_sheet_layout.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/models/common/search/user_search_type.dart';
import 'package:PiliPlus/models/search/result.dart';
import 'package:PiliPlus/pages/search/widgets/search_text.dart';
import 'package:PiliPlus/pages/search_panel/controller.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';

class SearchUserController
    extends SearchPanelController<SearchUserData, SearchUserItemModel> {
  SearchUserController({
    required super.keyword,
    required super.searchType,
    required super.tag,
  });

  @override
  void onInit() {
    super.onInit();
    userType = UserType.all.obs;
    userOrderType = UserOrderType.def.obs;
  }

  void onShowFilterDialog(BuildContext context) {
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(),
      builder: (context) {
        final theme = Theme.of(context);
        final child = SingleChildScrollView(
          child: ViewSafeArea.bottom(
            minTop: 20,
            minLeft: 16,
            minRight: 16,
            minBottom: 100,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 10),
                const Text('用户粉丝数及等级排序顺序', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: UserOrderType.values.map(
                    (e) {
                      final isCurr = e == userOrderType!.value;
                      return SearchText(
                        text: e.label,
                        onTap: (_) {
                          userOrderType!.value = e;
                          order = e.order;
                          onSortSearch(label: e.label);
                        },
                        bgColor: isCurr
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        textColor: isCurr
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      );
                    },
                  ).toList(),
                ),
                const SizedBox(height: 20),
                const Text('用户分类', style: TextStyle(fontSize: 16)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: UserType.values.map(
                    (e) {
                      final isCurr = e == userType!.value;
                      return SearchText(
                        text: e.label,
                        onTap: (_) {
                          userType!.value = e;
                          onSortSearch(label: e.label);
                        },
                        bgColor: isCurr
                            ? theme.colorScheme.secondaryContainer
                            : null,
                        textColor: isCurr
                            ? theme.colorScheme.onSecondaryContainer
                            : null,
                      );
                    },
                  ).toList(),
                ),
              ],
            ),
          ),
        );
        return ModalBottomSheetLayout.width(child: child);
      },
    );
  }
}
