import 'package:equatable/equatable.dart';

import 'product_entity.dart';

/// App-wide stock defaults. Products override them one by one.
class StockSettings extends Equatable {
  /// What happens when stock runs out: [OutOfStockRule.allow] (warn and
  /// allow, stock may go negative) or [OutOfStockRule.block].
  final OutOfStockRule defaultRule;
  final double defaultLowThreshold;
  final double defaultReserve;
  final bool showLowStockOnHome;
  final bool trackStockByDefault;

  const StockSettings({
    this.defaultRule = OutOfStockRule.allow,
    this.defaultLowThreshold = 5,
    this.defaultReserve = 0,
    this.showLowStockOnHome = true,
    this.trackStockByDefault = true,
  });

  /// [defaultRule] never resolves to [OutOfStockRule.useDefault].
  OutOfStockRule get resolvedDefaultRule =>
      defaultRule == OutOfStockRule.block ? OutOfStockRule.block : OutOfStockRule.allow;

  StockSettings copyWith({
    OutOfStockRule? defaultRule,
    double? defaultLowThreshold,
    double? defaultReserve,
    bool? showLowStockOnHome,
    bool? trackStockByDefault,
  }) {
    return StockSettings(
      defaultRule: defaultRule ?? this.defaultRule,
      defaultLowThreshold: defaultLowThreshold ?? this.defaultLowThreshold,
      defaultReserve: defaultReserve ?? this.defaultReserve,
      showLowStockOnHome: showLowStockOnHome ?? this.showLowStockOnHome,
      trackStockByDefault: trackStockByDefault ?? this.trackStockByDefault,
    );
  }

  @override
  List<Object?> get props => [
        defaultRule,
        defaultLowThreshold,
        defaultReserve,
        showLowStockOnHome,
        trackStockByDefault,
      ];
}
