import 'package:app_template/core/pagination/base_paginated_controller.dart';

abstract class CreatedIdentifiable extends PaginatedIdentifiable {
  int get created;
}

class BaseCreatedSortedPaginatedList<T extends CreatedIdentifiable>
    extends BasePaginatedController<T>
    implements PaginatedListController<T> {
  List<T>? _sortedModels;

  BaseCreatedSortedPaginatedList(super.dataSource, super.portion);

  @override
  void setLatestTs() {
    super.setLatestTs();
    rebuildSorted();
  }

  void rebuildSorted() {
    if (paginatedData == null && outOfOrderData.isEmpty) {
      _sortedModels = null;
      notifyListeners();
      return;
    }
    final merged = <T>[...?paginatedData];
    if (outOfOrderData.isNotEmpty) {
      merged.addAll(outOfOrderData.values);
      merged.sort((a, b) => -a.created.compareTo(b.created));
    }
    _sortedModels = merged;
    notifyListeners();
  }

  @override
  List<T>? get sortedData => _sortedModels;
}
