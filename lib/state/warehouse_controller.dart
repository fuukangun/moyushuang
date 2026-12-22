import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants.dart';

enum FilterKind { process, roastLevel, repurchase, origin, roaster }

class WarehouseFilter {
  const WarehouseFilter({
    this.keyword = '',
    this.appliedKeyword = '',
    this.status,
    this.processes = const {},
    this.roastLevels = const {},
    this.repurchases = const {},
    this.origins = const {},
    this.roasters = const {},
  });

  final String keyword;
  final String appliedKeyword;
  final BagStatus? status;
  final Set<String> processes;
  final Set<String> roastLevels;
  final Set<String> repurchases;
  final Set<String> origins;
  final Set<String> roasters;

  int get filterBadgeCount =>
      processes.length + roastLevels.length + repurchases.length + origins.length + roasters.length;

  bool get hasActiveFilters => filterBadgeCount > 0;

  bool get isDefault =>
      keyword.isEmpty &&
      appliedKeyword.isEmpty &&
      status == null &&
      filterBadgeCount == 0;

  WarehouseFilter copyWith({
    String? keyword,
    String? appliedKeyword,
    BagStatus? status,
    bool clearStatus = false,
    Set<String>? processes,
    Set<String>? roastLevels,
    Set<String>? repurchases,
    Set<String>? origins,
    Set<String>? roasters,
  }) {
    return WarehouseFilter(
      keyword: keyword ?? this.keyword,
      appliedKeyword: appliedKeyword ?? this.appliedKeyword,
      status: clearStatus ? null : (status ?? this.status),
      processes: processes ?? this.processes,
      roastLevels: roastLevels ?? this.roastLevels,
      repurchases: repurchases ?? this.repurchases,
      origins: origins ?? this.origins,
      roasters: roasters ?? this.roasters,
    );
  }
}

class WarehouseController extends StateNotifier<WarehouseFilter> {
  WarehouseController() : super(const WarehouseFilter());

  Timer? _debounce;

  void setKeyword(String value) {
    state = state.copyWith(keyword: value);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 200), () {
      if (!mounted) return;
      state = state.copyWith(appliedKeyword: state.keyword);
    });
  }

  void clearKeyword() {
    _debounce?.cancel();
    state = state.copyWith(keyword: '', appliedKeyword: '');
  }

  void setStatus(BagStatus? status) {
    if (status == null) {
      state = state.copyWith(clearStatus: true);
    } else {
      state = state.copyWith(status: status);
    }
  }

  void applyFilters({
    required Set<String> processes,
    required Set<String> roastLevels,
    required Set<String> repurchases,
    required Set<String> origins,
    required Set<String> roasters,
  }) {
    state = state.copyWith(
      processes: Set.unmodifiable(processes),
      roastLevels: Set.unmodifiable(roastLevels),
      repurchases: Set.unmodifiable(repurchases),
      origins: Set.unmodifiable(origins),
      roasters: Set.unmodifiable(roasters),
    );
  }

  void removeFilter(FilterKind kind, String value) {
    switch (kind) {
      case FilterKind.process:
        state = state.copyWith(processes: {...state.processes}..remove(value));
        break;
      case FilterKind.roastLevel:
        state = state.copyWith(roastLevels: {...state.roastLevels}..remove(value));
        break;
      case FilterKind.repurchase:
        state = state.copyWith(repurchases: {...state.repurchases}..remove(value));
        break;
      case FilterKind.origin:
        state = state.copyWith(origins: {...state.origins}..remove(value));
        break;
      case FilterKind.roaster:
        state = state.copyWith(roasters: {...state.roasters}..remove(value));
        break;
    }
  }

  void clearAll() {
    _debounce?.cancel();
    state = const WarehouseFilter();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
