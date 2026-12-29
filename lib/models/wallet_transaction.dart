import 'dart:math' as math;

import 'price_snapshot.dart';

enum WalletTxType {
  buy,
  sell,
  deposit,
  withdraw,
  depositLyd,
  withdrawLyd;

  bool get isLydOnly =>
      this == WalletTxType.depositLyd || this == WalletTxType.withdrawLyd;

  bool get isUsdtInflow =>
      this == WalletTxType.buy || this == WalletTxType.deposit;

  bool get isUsdtOutflow =>
      this == WalletTxType.sell || this == WalletTxType.withdraw;
}

enum FeeCurrency { usdt, lyd }

/// Tracks whether a buy/sell settles against external capital (bank/pocket)
/// or against the internal Wallet LYD Cash pool for dip-trading cycles.
enum TxFundingMode { external, walletCash }

class WalletTransaction {
  const WalletTransaction({
    this.id,
    required this.timestampUtc,
    required this.timestampLibya,
    required this.type,
    required this.usdtAmount,
    required this.priceLyd,
    this.feeAmount = 0.0,
    this.feeCurrency = FeeCurrency.usdt,
    this.fundingMode = TxFundingMode.external,
    this.note = '',
  });

  final int? id;
  final DateTime timestampUtc;
  final String timestampLibya;
  final WalletTxType type;
  final double usdtAmount;
  final double priceLyd;
  final double feeAmount;
  final FeeCurrency feeCurrency;
  final TxFundingMode fundingMode;
  final String note;

  /// Gross notional value in LYD before fees.
  /// For pure LYD cash movements (`depositLyd` / `withdrawLyd`), [priceLyd]
  /// stores the LYD cash amount directly while [usdtAmount] is 0.
  double get grossLyd => type.isLydOnly ? math.max(0.0, priceLyd) : usdtAmount * priceLyd;

  /// Effective LYD cash movement including LYD fees (if any).
  double get totalLyd {
    final lydFee = feeCurrency == FeeCurrency.lyd ? math.max(0.0, feeAmount) : 0.0;
    if (type == WalletTxType.depositLyd) {
      return grossLyd;
    }
    if (type == WalletTxType.withdrawLyd) {
      return math.max(0.0, grossLyd - lydFee);
    }
    if (type == WalletTxType.buy || type == WalletTxType.deposit) {
      return grossLyd + lydFee;
    }
    final net = grossLyd - lydFee;
    return net < 0 ? 0.0 : net;
  }

  WalletTransaction copyWith({
    int? id,
    DateTime? timestampUtc,
    String? timestampLibya,
    WalletTxType? type,
    double? usdtAmount,
    double? priceLyd,
    double? feeAmount,
    FeeCurrency? feeCurrency,
    TxFundingMode? fundingMode,
    String? note,
  }) =>
      WalletTransaction(
        id: id ?? this.id,
        timestampUtc: timestampUtc ?? this.timestampUtc,
        timestampLibya: timestampLibya ?? this.timestampLibya,
        type: type ?? this.type,
        usdtAmount: usdtAmount ?? this.usdtAmount,
        priceLyd: priceLyd ?? this.priceLyd,
        feeAmount: feeAmount ?? this.feeAmount,
        feeCurrency: feeCurrency ?? this.feeCurrency,
        fundingMode: fundingMode ?? this.fundingMode,
        note: note ?? this.note,
      );

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'tx_type': type.name,
        'usdt_amount': usdtAmount,
        'price_lyd': priceLyd,
        'fee_amount': feeAmount,
        'fee_currency': feeCurrency.name,
        'funding_mode': fundingMode.name,
        'note': note,
      };

  Map<String, dynamic> toJson() => {
        'timestamp_utc': timestampUtc.toIso8601String(),
        'timestamp_libya': timestampLibya,
        'tx_type': type.name,
        'usdt_amount': usdtAmount,
        'price_lyd': priceLyd,
        'fee_amount': feeAmount,
        'fee_currency': feeCurrency.name,
        'funding_mode': fundingMode.name,
        'note': note,
      };

  factory WalletTransaction.fromMap(Map<String, Object?> map) {
    final rawUtc = (map['timestamp_utc'] as String?) ??
        DateTime.now().toUtc().toIso8601String();
    final parsedUtc =
        DateTime.tryParse(rawUtc)?.toUtc() ?? DateTime.now().toUtc();
    final rawType = (map['tx_type'] as String?) ?? 'buy';
    final rawFeeCur = (map['fee_currency'] as String?) ?? 'usdt';
    final rawFunding = (map['funding_mode'] as String?) ?? 'external';

    return WalletTransaction(
      id: map['id'] as int?,
      timestampUtc: parsedUtc,
      timestampLibya: (map['timestamp_libya'] as String?) ??
          PriceSnapshot.formatLibyaTime(parsedUtc),
      type: WalletTxType.values.firstWhere(
        (e) => e.name == rawType,
        orElse: () => WalletTxType.buy,
      ),
      usdtAmount: (map['usdt_amount'] as num?)?.toDouble() ?? 0.0,
      priceLyd: (map['price_lyd'] as num?)?.toDouble() ?? 0.0,
      feeAmount: (map['fee_amount'] as num?)?.toDouble() ?? 0.0,
      feeCurrency: FeeCurrency.values.firstWhere(
        (e) => e.name == rawFeeCur,
        orElse: () => FeeCurrency.usdt,
      ),
      fundingMode: TxFundingMode.values.firstWhere(
        (e) => e.name == rawFunding,
        orElse: () => TxFundingMode.external,
      ),
      note: (map['note'] as String?) ?? '',
    );
  }
}
