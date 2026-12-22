import 'dart:async';

import 'package:app_template/core/encoding/paginated_list.dart';
import 'package:app_template/core/models/identifiable.dart';
import 'package:app_template/core/models/snapshot.dart';
import 'package:app_template/core/network/network.dart';
import 'package:app_template/core/state/base_controller.dart';
import 'package:app_template/widgets/build_context_extensions.dart';
import 'package:flutter/foundation.dart';

abstract class PaginatedIdentifiable extends Identifiable<String> {
  String get essenceId;
}

abstract class PaginationDataSource<T extends PaginatedIdentifiable> {
  Future<PaginatedList<T>> fetchNext(String? lastId, int limit, dynamic args);
}

abstract class PaginatedListController<T> implements ChangeNotifier {
  Future<void> loadNext();

  Future<void> reload();

  List<T>? get sortedData;

  AppError? get initialError;

  bool get loadingMore;

  bool get hasMore;
}

class BasePaginatedController<T extends PaginatedIdentifiable>
    extends SafeChangeNotifier
    with UIErrorMixin {
  final PaginationDataSource<T> dataSource;

  int? latestTimestampFetched;

  dynamic _args;

  void setArgs(dynamic args) {
    _args = args;
  }

  Completer<void>? _reloadingCompleter;
  Completer<void>? _loadingNextCompleter;

  @protected
  List<T>? paginatedData;

  // Sometimes an item arrives out of order and has to be kept aside. Putting
  // it directly into [paginatedData] would complicate merging on the next page.
  @protected
  final Map<String, T> _outOfOrderData = {};

  void addToOutOfOrder(T data) {
    _outOfOrderData[data.essenceId] = data;
  }

  Map<String, T> get outOfOrderData => _outOfOrderData;

  bool _hasMore = false;
  int? _totalRemote;

  bool get hasMore {
    if (paginatedData == null && outOfOrderData.isEmpty) {
      return false;
    }
    if (_totalRemote != null) {
      final sum = (paginatedData?.length ?? 0) + outOfOrderData.length;
      if (_totalRemote == sum) {
        return false;
      }
    }
    return _hasMore;
  }

  bool get loadingMore => _loadingNext;

  bool get initialLoading {
    if (paginatedData == null && outOfOrderData.isEmpty) {
      return loading;
    }
    return false;
  }

  AppError? get initialError => _initialError;
  AppError? _initialError;

  int get fetchedCount => paginatedData?.length ?? 0;

  final int portion;

  Future<List<T>> processData(List<T> items) async {
    return SynchronousFuture(items);
  }

  BasePaginatedController(this.dataSource, this.portion);

  bool get _loadingNext => _loadingNextCompleter != null;
  bool get _reloading => _reloadingCompleter != null;

  bool get loading => _loadingNext || _reloading;

  Future<void> initialLoadIfNeed() {
    if (latestTimestampFetched == null) {
      return loadNext();
    }
    return SynchronousFuture<void>(null);
  }

  void clean() {
    paginatedData = null;
    _outOfOrderData.clear();
    latestTimestampFetched = null;
    _reloadingCompleter?.complete();
    _loadingNextCompleter?.complete();
    _reloadingCompleter = null;
    _loadingNextCompleter = null;
  }

  void extractFromOutOfOrderIfNeed(List<T> data) {
    for (final item in data) {
      outOfOrderData.remove(item.essenceId);
    }
  }

  Future<void> reload() async {
    if (_reloadingCompleter != null) {
      return _reloadingCompleter!.future;
    }
    if (_loadingNext) {
      return;
    }
    _initialError = null;
    final completer = Completer<void>();
    _reloadingCompleter = completer;
    notifyListeners();
    dataSource
        .fetchNext(null, portion, _args)
        .then((value) async {
          if (_reloadingCompleter == null) {
            return;
          }
          final items = await processData(value.items);
          paginatedData = items;
          _outOfOrderData.clear();
          _totalRemote = value.total;
          _hasMore = value.hasMore;
          setLatestTs();
        })
        .onError((error, stackTrace) {
          handleError(error);
        })
        .whenComplete(() {
          if (!completer.isCompleted) {
            completer.complete();
          }
          if (identical(_reloadingCompleter, completer)) {
            _reloadingCompleter = null;
          }
          notifyListeners();
        });
    return completer.future;
  }

  void handleError(dynamic error) {
    if (error is APIException) {
      if (paginatedData == null && outOfOrderData.isEmpty) {
        _initialError = AppError.fromApiException(error);
      } else {
        this.showError(error.verbose);
      }
    } else {
      throw error;
    }
  }

  void setLatestTs() {
    latestTimestampFetched = DateTime.now().millisecondsSinceEpoch;
  }

  void loadSuccessful() {}

  Future<void> loadNext() async {
    if (_loadingNextCompleter != null) {
      return _loadingNextCompleter!.future;
    }
    if (_reloading) {
      return;
    }
    _initialError = null;
    final completer = Completer<void>();
    _loadingNextCompleter = completer;
    notifyListeners();
    dataSource
        .fetchNext(paginatedData?.lastOrNull?.id, portion, _args)
        .then((value) async {
          if (_loadingNextCompleter == null) {
            return;
          }
          _hasMore = value.hasMore;
          _totalRemote = value.total;
          final items = await processData(value.items);
          paginatedData ??= [];
          extractFromOutOfOrderIfNeed(items);
          paginatedData!.addAll(items);
          setLatestTs();
        })
        .onError((error, stackTrace) {
          handleError(error);
        })
        .whenComplete(() {
          if (!completer.isCompleted) {
            completer.complete();
          }
          if (identical(_loadingNextCompleter, completer)) {
            _loadingNextCompleter = null;
          }
          notifyListeners();
        });
    return completer.future;
  }
}
