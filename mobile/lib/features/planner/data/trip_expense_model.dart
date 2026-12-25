import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';

enum ExpenseSummaryGroup {
  fuel('Fuel & Charging'),
  food('Food & Drinks'),
  hotel('Hotel'),
  tollParking('Toll & Parking'),
  other('Other');

  const ExpenseSummaryGroup(this.label);
  final String label;

  static ExpenseSummaryGroup fromRaw(String? raw) {
    switch ((raw ?? '').trim().toLowerCase()) {
      case 'fuel':
        return ExpenseSummaryGroup.fuel;
      case 'food':
        return ExpenseSummaryGroup.food;
      case 'hotel':
        return ExpenseSummaryGroup.hotel;
      case 'toll_parking':
      case 'tollparking':
        return ExpenseSummaryGroup.tollParking;
      default:
        return ExpenseSummaryGroup.other;
    }
  }
}

class ExpenseCategoryItem {
  const ExpenseCategoryItem({
    required this.key,
    required this.label,
    required this.summaryGroup,
    required this.icon,
    required this.color,
    this.isActive = true,
    this.sortOrder = 100,
  });

  final String key;
  final String label;
  final ExpenseSummaryGroup summaryGroup;
  final IconData icon;
  final Color color;
  final bool isActive;
  final int sortOrder;

  static const List<ExpenseCategoryItem> defaults = [
    ExpenseCategoryItem(
      key: 'petrol',
      label: 'Petrol',
      summaryGroup: ExpenseSummaryGroup.fuel,
      icon: Icons.local_gas_station_rounded,
      color: Color(0xFFE65100),
      sortOrder: 1,
    ),
    ExpenseCategoryItem(
      key: 'diesel',
      label: 'Diesel',
      summaryGroup: ExpenseSummaryGroup.fuel,
      icon: Icons.local_gas_station_rounded,
      color: Color(0xFFD84315),
      sortOrder: 2,
    ),
    ExpenseCategoryItem(
      key: 'cng',
      label: 'CNG',
      summaryGroup: ExpenseSummaryGroup.fuel,
      icon: Icons.propane_tank_rounded,
      color: Color(0xFF2E7D32),
      sortOrder: 3,
    ),
    ExpenseCategoryItem(
      key: 'ev_charging',
      label: 'EV Charging',
      summaryGroup: ExpenseSummaryGroup.fuel,
      icon: Icons.ev_station_rounded,
      color: Color(0xFF0288D1),
      sortOrder: 4,
    ),
    ExpenseCategoryItem(
      key: 'food_drinks',
      label: 'Food & Drinks',
      summaryGroup: ExpenseSummaryGroup.food,
      icon: Icons.restaurant_rounded,
      color: Color(0xFFF57C00),
      sortOrder: 5,
    ),
    ExpenseCategoryItem(
      key: 'hotel',
      label: 'Hotel / Accommodation',
      summaryGroup: ExpenseSummaryGroup.hotel,
      icon: Icons.hotel_rounded,
      color: Color(0xFF7B1FA2),
      sortOrder: 6,
    ),
    ExpenseCategoryItem(
      key: 'toll',
      label: 'Toll Charges',
      summaryGroup: ExpenseSummaryGroup.tollParking,
      icon: Icons.toll_rounded,
      color: Color(0xFF1565C0),
      sortOrder: 7,
    ),
    ExpenseCategoryItem(
      key: 'parking',
      label: 'Parking',
      summaryGroup: ExpenseSummaryGroup.tollParking,
      icon: Icons.local_parking_rounded,
      color: Color(0xFF00838F),
      sortOrder: 8,
    ),
    ExpenseCategoryItem(
      key: 'vehicle_maintenance',
      label: 'Vehicle Maintenance',
      summaryGroup: ExpenseSummaryGroup.other,
      icon: Icons.build_circle_rounded,
      color: Color(0xFF455A64),
      sortOrder: 9,
    ),
    ExpenseCategoryItem(
      key: 'shopping',
      label: 'Shopping',
      summaryGroup: ExpenseSummaryGroup.other,
      icon: Icons.shopping_bag_rounded,
      color: Color(0xFFC2185B),
      sortOrder: 10,
    ),
    ExpenseCategoryItem(
      key: 'tickets',
      label: 'Tickets / Entry Fees',
      summaryGroup: ExpenseSummaryGroup.other,
      icon: Icons.confirmation_number_rounded,
      color: Color(0xFF5E35B1),
      sortOrder: 11,
    ),
    ExpenseCategoryItem(
      key: 'other',
      label: 'Other Expenses',
      summaryGroup: ExpenseSummaryGroup.other,
      icon: Icons.receipt_long_rounded,
      color: Color(0xFF546E7A),
      sortOrder: 12,
    ),
  ];

  static ExpenseCategoryItem resolve(
    String rawKey, [
    List<ExpenseCategoryItem> catalog = defaults,
  ]) {
    final norm = rawKey.trim().toLowerCase();
    for (final c in catalog) {
      if (c.key == norm) return c;
    }
    if (norm == 'fuel') return defaults.first;
    if (norm == 'food' || norm == 'restaurant') return defaults[4];
    for (final c in defaults) {
      if (c.key == norm) return c;
    }
    return ExpenseCategoryItem(
      key: norm.isEmpty ? 'other' : norm,
      label: norm.isEmpty ? 'Other Expenses' : norm.replaceAll('_', ' '),
      summaryGroup: ExpenseSummaryGroup.other,
      icon: Icons.receipt_long_rounded,
      color: const Color(0xFF546E7A),
    );
  }

  factory ExpenseCategoryItem.fromJson(Map<String, dynamic> json) {
    final key = (json['key'] ?? json['categoryKey'] ?? 'other').toString();
    final fallback = resolve(key);
    final hex = (json['colorHex'] ?? '').toString().replaceAll('#', '');
    Color parsedColor = fallback.color;
    if (hex.length == 6) {
      final v = int.tryParse('FF$hex', radix: 16);
      if (v != null) parsedColor = Color(v);
    }
    return ExpenseCategoryItem(
      key: key,
      label: (json['label'] ?? fallback.label).toString(),
      summaryGroup: ExpenseSummaryGroup.fromRaw(json['summaryGroup']?.toString()),
      icon: _iconForKey(json['iconKey']?.toString(), fallback.icon),
      color: parsedColor,
      isActive: json['isActive'] != false,
      sortOrder: (json['sortOrder'] as num?)?.toInt() ?? fallback.sortOrder,
    );
  }

  static IconData _iconForKey(String? iconKey, IconData fallback) {
    switch (iconKey) {
      case 'local_gas_station':
        return Icons.local_gas_station_rounded;
      case 'propane_tank':
        return Icons.propane_tank_rounded;
      case 'ev_station':
        return Icons.ev_station_rounded;
      case 'restaurant':
        return Icons.restaurant_rounded;
      case 'hotel':
        return Icons.hotel_rounded;
      case 'toll':
        return Icons.toll_rounded;
      case 'local_parking':
        return Icons.local_parking_rounded;
      case 'build_circle':
        return Icons.build_circle_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      case 'confirmation_number':
        return Icons.confirmation_number_rounded;
      case 'receipt_long':
      case 'receipt':
        return Icons.receipt_long_rounded;
      default:
        return fallback;
    }
  }
}

enum SplitType { none, equal, custom }

class ExpenseSplitShare {
  const ExpenseSplitShare({
    required this.participant,
    required this.amountOwed,
  });

  final String participant;
  final double amountOwed;

  Map<String, dynamic> toJson() => {
        'participant': participant,
        'amountOwed': double.parse(amountOwed.toStringAsFixed(2)),
      };

  factory ExpenseSplitShare.fromJson(Map<String, dynamic> json) =>
      ExpenseSplitShare(
        participant: (json['participant'] ?? '').toString(),
        amountOwed:
            ((json['amountOwed'] ?? json['amount']) as num?)?.toDouble() ?? 0.0,
      );
}

class TripExpense {
  const TripExpense({
    required this.id,
    required this.tripKey,
    required this.category,
    required this.title,
    required this.amount,
    required this.spentAt,
    this.currency = 'INR',
    this.paymentMethod = 'UPI',
    this.paidBy,
    this.isShared = false,
    this.splitType = SplitType.none,
    this.splits = const [],
    this.locationName,
    this.locationLat,
    this.locationLng,
    this.notes = '',
    this.receiptUrl,
    this.localReceiptPath,
  });

  final String id;
  final String tripKey;
  final String category;
  final String title;
  final double amount;
  final DateTime spentAt;
  final String currency;
  final String paymentMethod;
  final String? paidBy;
  final bool isShared;
  final SplitType splitType;
  final List<ExpenseSplitShare> splits;
  final String? locationName;
  final double? locationLat;
  final double? locationLng;
  final String notes;
  final String? receiptUrl;
  final String? localReceiptPath;

  static const List<String> paymentMethods = [
    'UPI',
    'Cash',
    'Card',
    'FASTag',
    'Wallet',
    'Other',
  ];

  bool get hasReceipt =>
      (receiptUrl != null && receiptUrl!.isNotEmpty) ||
      (localReceiptPath != null && localReceiptPath!.isNotEmpty);

  TripExpense copyWith({
    String? id,
    String? tripKey,
    String? category,
    String? title,
    double? amount,
    DateTime? spentAt,
    String? currency,
    String? paymentMethod,
    String? paidBy,
    bool clearPaidBy = false,
    bool? isShared,
    SplitType? splitType,
    List<ExpenseSplitShare>? splits,
    String? locationName,
    bool clearLocation = false,
    double? locationLat,
    double? locationLng,
    String? notes,
    String? receiptUrl,
    String? localReceiptPath,
    bool clearReceipt = false,
  }) {
    return TripExpense(
      id: id ?? this.id,
      tripKey: tripKey ?? this.tripKey,
      category: category ?? this.category,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      spentAt: spentAt ?? this.spentAt,
      currency: currency ?? this.currency,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paidBy: clearPaidBy ? null : (paidBy ?? this.paidBy),
      isShared: isShared ?? this.isShared,
      splitType: splitType ?? this.splitType,
      splits: splits ?? this.splits,
      locationName: clearLocation ? null : (locationName ?? this.locationName),
      locationLat: clearLocation ? null : (locationLat ?? this.locationLat),
      locationLng: clearLocation ? null : (locationLng ?? this.locationLng),
      notes: notes ?? this.notes,
      receiptUrl: clearReceipt ? null : (receiptUrl ?? this.receiptUrl),
      localReceiptPath:
          clearReceipt ? null : (localReceiptPath ?? this.localReceiptPath),
    );
  }

  Map<String, dynamic> toApiPayload() => {
        'category': category,
        'title': title,
        'amount': double.parse(amount.toStringAsFixed(2)),
        'actualAmount': double.parse(amount.toStringAsFixed(2)),
        'currency': currency,
        'paymentMethod': paymentMethod,
        if (paidBy != null && paidBy!.trim().isNotEmpty) 'paidBy': paidBy!.trim(),
        'isShared': isShared,
        'splitType': isShared ? splitType.name : 'none',
        if (isShared && splits.isNotEmpty)
          'splits': splits.map((s) => s.toJson()).toList(),
        'spentAt': spentAt.toUtc().toIso8601String(),
        if (locationName != null && locationName!.trim().isNotEmpty)
          'locationName': locationName!.trim(),
        if (locationLat != null) 'locationLat': locationLat,
        if (locationLng != null) 'locationLng': locationLng,
        if (notes.trim().isNotEmpty) 'notes': notes.trim(),
        if (receiptUrl != null && receiptUrl!.isNotEmpty)
          'receiptUrl': receiptUrl,
      };

  factory TripExpense.fromJson(Map<String, dynamic> json, {String? fallbackTripKey}) {
    final rawSplit = (json['splitType'] ?? 'none').toString().toLowerCase();
    final splitType = rawSplit == 'equal'
        ? SplitType.equal
        : (rawSplit == 'custom' ? SplitType.custom : SplitType.none);
    final rawSplits = (json['splits'] as List<dynamic>?) ?? const [];
    return TripExpense(
      id: (json['id'] ?? DateTime.now().microsecondsSinceEpoch).toString(),
      tripKey: (json['tripId'] ?? fallbackTripKey ?? '').toString(),
      category: (json['category'] ?? 'other').toString(),
      title: (json['title'] ?? '').toString(),
      amount: ((json['amount'] ?? json['actualAmount']) as num?)?.toDouble() ??
          0.0,
      spentAt: DateTime.tryParse((json['spentAt'] ?? '').toString())?.toLocal() ??
          DateTime.now(),
      currency: (json['currency'] ?? 'INR').toString(),
      paymentMethod: (json['paymentMethod'] ?? 'UPI').toString(),
      paidBy: json['paidBy']?.toString(),
      isShared: json['isShared'] == true,
      splitType: splitType,
      splits: rawSplits
          .whereType<Map<String, dynamic>>()
          .map(ExpenseSplitShare.fromJson)
          .toList(),
      locationName: json['locationName']?.toString(),
      locationLat: (json['locationLat'] as num?)?.toDouble(),
      locationLng: (json['locationLng'] as num?)?.toDouble(),
      notes: (json['notes'] ?? '').toString(),
      receiptUrl: json['receiptUrl']?.toString(),
    );
  }
}

class CategoryBreakdownSlice {
  const CategoryBreakdownSlice({
    required this.category,
    required this.total,
    required this.percentage,
  });

  final ExpenseCategoryItem category;
  final double total;
  final double percentage;
}

class TravelerBalance {
  const TravelerBalance({
    required this.participant,
    required this.paid,
    required this.owed,
    required this.netBalance,
  });

  final String participant;
  final double paid;
  final double owed;
  final double netBalance;
}

class SettlementTransfer {
  const SettlementTransfer({
    required this.from,
    required this.to,
    required this.amount,
  });

  final String from;
  final String to;
  final double amount;
}

class TripExpenseSummary {
  const TripExpenseSummary({
    required this.totalExpenses,
    required this.fuelAndChargingTotal,
    required this.foodTotal,
    required this.hotelTotal,
    required this.tollAndParkingTotal,
    required this.otherTotal,
    required this.breakdown,
    required this.balances,
    required this.transfers,
    required this.hasSharedExpenses,
  });

  final double totalExpenses;
  final double fuelAndChargingTotal;
  final double foodTotal;
  final double hotelTotal;
  final double tollAndParkingTotal;
  final double otherTotal;
  final List<CategoryBreakdownSlice> breakdown;
  final List<TravelerBalance> balances;
  final List<SettlementTransfer> transfers;
  final bool hasSharedExpenses;

  factory TripExpenseSummary.compute(
    List<TripExpense> expenses, {
    List<ExpenseCategoryItem> catalog = ExpenseCategoryItem.defaults,
  }) {
    var total = 0.0;
    var fuel = 0.0;
    var food = 0.0;
    var hotel = 0.0;
    var tollParking = 0.0;
    var other = 0.0;

    final byCat = <String, double>{};
    final paidBy = <String, double>{};
    final owedBy = <String, double>{};
    var shared = false;

    for (final e in expenses) {
      total += e.amount;
      final meta = ExpenseCategoryItem.resolve(e.category, catalog);
      byCat[meta.key] = (byCat[meta.key] ?? 0) + e.amount;

      switch (meta.summaryGroup) {
        case ExpenseSummaryGroup.fuel:
          fuel += e.amount;
          break;
        case ExpenseSummaryGroup.food:
          food += e.amount;
          break;
        case ExpenseSummaryGroup.hotel:
          hotel += e.amount;
          break;
        case ExpenseSummaryGroup.tollParking:
          tollParking += e.amount;
          break;
        case ExpenseSummaryGroup.other:
          other += e.amount;
          break;
      }

      if (e.isShared && e.splits.isNotEmpty) {
        shared = true;
        final payer = (e.paidBy ?? '').trim().isNotEmpty
            ? e.paidBy!.trim()
            : 'Traveler 1';
        paidBy[payer] = (paidBy[payer] ?? 0) + e.amount;
        for (final s in e.splits) {
          final name = s.participant.trim();
          if (name.isEmpty) continue;
          owedBy[name] = (owedBy[name] ?? 0) + s.amountOwed;
          paidBy.putIfAbsent(name, () => 0);
        }
      }
    }

    final breakdown = byCat.entries
        .map((entry) => CategoryBreakdownSlice(
              category: ExpenseCategoryItem.resolve(entry.key, catalog),
              total: double.parse(entry.value.toStringAsFixed(2)),
              percentage: total > 0
                  ? double.parse(((entry.value / total) * 100).toStringAsFixed(1))
                  : 0,
            ))
        .toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    final balances = <TravelerBalance>[];
    final transfers = <SettlementTransfer>[];
    if (shared) {
      final names = {...paidBy.keys, ...owedBy.keys}.toList();
      final debtors = <MapEntry<String, double>>[];
      final creditors = <MapEntry<String, double>>[];
      for (final name in names) {
        final p = paidBy[name] ?? 0;
        final o = owedBy[name] ?? 0;
        final net = p - o;
        balances.add(TravelerBalance(
          participant: name,
          paid: double.parse(p.toStringAsFixed(2)),
          owed: double.parse(o.toStringAsFixed(2)),
          netBalance: double.parse(net.toStringAsFixed(2)),
        ));
        if (net < -0.01) debtors.add(MapEntry(name, -net));
        if (net > 0.01) creditors.add(MapEntry(name, net));
      }
      debtors.sort((a, b) => b.value.compareTo(a.value));
      creditors.sort((a, b) => b.value.compareTo(a.value));
      var di = 0;
      var ci = 0;
      while (di < debtors.length && ci < creditors.length) {
        final amt = math.min(debtors[di].value, creditors[ci].value);
        if (amt > 0.01) {
          transfers.add(SettlementTransfer(
            from: debtors[di].key,
            to: creditors[ci].key,
            amount: double.parse(amt.toStringAsFixed(2)),
          ));
        }
        debtors[di] = MapEntry(debtors[di].key, debtors[di].value - amt);
        creditors[ci] = MapEntry(creditors[ci].key, creditors[ci].value - amt);
        if (debtors[di].value <= 0.01) di++;
        if (creditors[ci].value <= 0.01) ci++;
      }
    }

    return TripExpenseSummary(
      totalExpenses: double.parse(total.toStringAsFixed(2)),
      fuelAndChargingTotal: double.parse(fuel.toStringAsFixed(2)),
      foodTotal: double.parse(food.toStringAsFixed(2)),
      hotelTotal: double.parse(hotel.toStringAsFixed(2)),
      tollAndParkingTotal: double.parse(tollParking.toStringAsFixed(2)),
      otherTotal: double.parse(other.toStringAsFixed(2)),
      breakdown: breakdown,
      balances: balances,
      transfers: transfers,
      hasSharedExpenses: shared,
    );
  }
}

class EstimatedVsActualComparison {
  const EstimatedVsActualComparison({
    required this.estimatedFuelCostInr,
    required this.actualFuelExpensesInr,
    required this.actualOtherExpensesInr,
    required this.actualTotalSpendingInr,
  });

  final double estimatedFuelCostInr;
  final double actualFuelExpensesInr;
  final double actualOtherExpensesInr;
  final double actualTotalSpendingInr;

  /// Positive means spent more than pre-trip fuel estimate; negative means saved.
  double get fuelDifferenceInr =>
      double.parse((actualFuelExpensesInr - estimatedFuelCostInr).toStringAsFixed(2));

  /// Difference between total actual spending and pre-trip fuel estimate.
  double get totalDifferenceInr =>
      double.parse((actualTotalSpendingInr - estimatedFuelCostInr).toStringAsFixed(2));
}
