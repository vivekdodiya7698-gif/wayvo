import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import '../../../core/network/api_client.dart';
import '../../auth/presentation/auth_provider.dart';
import 'tour_model.dart';
import 'trip_expense_model.dart';

String resolveTripExpenseKey(Tour tour) =>
    tour.backendTripId != null ? 'db_${tour.backendTripId}' : tour.id;

class ExpenseCategoriesNotifier extends Notifier<List<ExpenseCategoryItem>> {
  @override
  List<ExpenseCategoryItem> build() {
    if (Zone.current[#test.declarer] == null) {
      Future.microtask(refresh);
    }
    return ExpenseCategoryItem.defaults;
  }

  Future<void> refresh() async {
    if (Zone.current[#test.declarer] != null) return;
    try {
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/expense-categories');
      final raw = (res.data?['data'] as List<dynamic>?) ?? const [];
      if (raw.isNotEmpty && ref.mounted) {
        final parsed = raw
            .whereType<Map<String, dynamic>>()
            .map(ExpenseCategoryItem.fromJson)
            .where((c) => c.isActive)
            .toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
        if (parsed.isNotEmpty) {
          state = parsed;
        }
      }
    } catch (_) {
      // Fall back cleanly to built-in 12 categories when offline
    }
  }
}

final expenseCategoriesProvider =
    NotifierProvider<ExpenseCategoriesNotifier, List<ExpenseCategoryItem>>(
  ExpenseCategoriesNotifier.new,
);

class TripExpensesState {
  const TripExpensesState({
    this.expensesByTrip = const {},
    this.loadingTrips = const {},
  });

  final Map<String, List<TripExpense>> expensesByTrip;
  final Set<String> loadingTrips;

  List<TripExpense> expensesFor(Tour tour) =>
      expensesByTrip[resolveTripExpenseKey(tour)] ??
      expensesByTrip[tour.id] ??
      const [];

  TripExpensesState copyWith({
    Map<String, List<TripExpense>>? expensesByTrip,
    Set<String>? loadingTrips,
  }) {
    return TripExpensesState(
      expensesByTrip: expensesByTrip ?? this.expensesByTrip,
      loadingTrips: loadingTrips ?? this.loadingTrips,
    );
  }
}

class TripExpensesNotifier extends Notifier<TripExpensesState> {
  static int _idCounter = 0;

  @override
  TripExpensesState build() {
    // Enforce strict user-level data isolation across logout & account switching
    ref.listen<AuthState>(authProvider, (prev, next) {
      if (prev != null &&
          (prev.sessionEpoch != next.sessionEpoch ||
              (prev.isAuthenticated && !next.isAuthenticated) ||
              prev.user.email != next.user.email)) {
        state = const TripExpensesState();
      }
    });
    return const TripExpensesState();
  }

  /// Moves locally cached expenses if a local tour later gets its MySQL trip id.
  void migrateKeyIfNeeded(Tour tour) {
    if (tour.backendTripId == null) return;
    final dbKey = resolveTripExpenseKey(tour);
    if (dbKey == tour.id) return;
    final legacy = state.expensesByTrip[tour.id];
    if (legacy == null || legacy.isEmpty) return;
    final existing = state.expensesByTrip[dbKey] ?? const [];
    final merged = [...existing];
    for (final e in legacy) {
      if (!merged.any((x) => x.id == e.id)) {
        merged.add(e.copyWith(tripKey: dbKey));
      }
    }
    final nextMap = {...state.expensesByTrip}
      ..remove(tour.id)
      ..[dbKey] = merged;
    state = state.copyWith(expensesByTrip: nextMap);
  }

  Future<void> loadForTour(Tour tour) async {
    if (Zone.current[#test.declarer] != null) return;
    migrateKeyIfNeeded(tour);
    final tripId = tour.backendTripId ?? int.tryParse(tour.id);
    if (tripId == null) return;

    final key = resolveTripExpenseKey(tour);
    state = state.copyWith(loadingTrips: {...state.loadingTrips, key});
    final expectedEpoch = ref.read(authProvider).sessionEpoch;

    try {
      final res = await ApiClient.instance.dio
          .get<Map<String, dynamic>>('/trips/$tripId/expenses');
      if (!ref.mounted ||
          ref.read(authProvider).sessionEpoch != expectedEpoch) {
        return;
      }
      final raw = (res.data?['data']?['items'] as List<dynamic>?) ?? const [];
      final loaded = raw
          .whereType<Map<String, dynamic>>()
          .map((m) => TripExpense.fromJson(m, fallbackTripKey: key))
          .toList();
      final nextMap = {...state.expensesByTrip, key: loaded};
      final nextLoading = {...state.loadingTrips}..remove(key);
      state = state.copyWith(
        expensesByTrip: nextMap,
        loadingTrips: nextLoading,
      );
    } catch (_) {
      if (!ref.mounted) return;
      final nextLoading = {...state.loadingTrips}..remove(key);
      state = state.copyWith(loadingTrips: nextLoading);
    }
  }

  Future<String?> uploadReceiptIfNeeded(Tour tour, String? localPath) async {
    if (localPath == null || localPath.trim().isEmpty) return null;
    if (Zone.current[#test.declarer] != null) return null;
    final tripId = tour.backendTripId ?? int.tryParse(tour.id);
    if (tripId == null) return null;

    try {
      final file = File(localPath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty || bytes.length > 5 * 1024 * 1024) return null;

      final lower = localPath.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : (lower.endsWith('.webp') ? 'image/webp' : 'image/jpeg');
      final dataUrl = 'data:$mime;base64,${base64Encode(bytes)}';

      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/trips/$tripId/expenses/receipt',
        data: {
          'filename': file.uri.pathSegments.last,
          'dataBase64': dataUrl,
        },
      );
      return res.data?['data']?['url']?.toString();
    } catch (_) {
      return null;
    }
  }

  Future<TripExpense> addExpense(Tour tour, TripExpense draft) async {
    migrateKeyIfNeeded(tour);
    final key = resolveTripExpenseKey(tour);
    var entry = draft.copyWith(
      id: draft.id.isEmpty
          ? 'exp_${DateTime.now().microsecondsSinceEpoch}_${++_idCounter}'
          : draft.id,
      tripKey: key,
    );

    if (entry.localReceiptPath != null &&
        (entry.receiptUrl == null || entry.receiptUrl!.isEmpty)) {
      final uploadedUrl =
          await uploadReceiptIfNeeded(tour, entry.localReceiptPath);
      if (uploadedUrl != null) {
        entry = entry.copyWith(receiptUrl: uploadedUrl);
      }
    }

    final tripId = tour.backendTripId ?? int.tryParse(tour.id);
    if (tripId != null && Zone.current[#test.declarer] == null) {
      try {
        final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
          '/trips/$tripId/expenses',
          data: entry.toApiPayload(),
        );
        final saved = res.data?['data'] as Map<String, dynamic>?;
        if (saved != null) {
          entry = TripExpense.fromJson(saved, fallbackTripKey: key).copyWith(
            localReceiptPath: entry.localReceiptPath,
          );
        }
      } catch (_) {}
    }

    final existing = state.expensesByTrip[key] ?? const [];
    final updated = [entry, ...existing]
      ..sort((a, b) => b.spentAt.compareTo(a.spentAt));
    state = state.copyWith(
      expensesByTrip: {...state.expensesByTrip, key: updated},
    );
    return entry;
  }

  Future<TripExpense> updateExpense(Tour tour, TripExpense updatedDraft) async {
    migrateKeyIfNeeded(tour);
    final key = resolveTripExpenseKey(tour);
    var entry = updatedDraft.copyWith(tripKey: key);

    if (entry.localReceiptPath != null &&
        (entry.receiptUrl == null || entry.receiptUrl!.isEmpty)) {
      final uploadedUrl =
          await uploadReceiptIfNeeded(tour, entry.localReceiptPath);
      if (uploadedUrl != null) {
        entry = entry.copyWith(receiptUrl: uploadedUrl);
      }
    }

    final tripId = tour.backendTripId ?? int.tryParse(tour.id);
    final expNumId = int.tryParse(entry.id);
    if (tripId != null &&
        expNumId != null &&
        Zone.current[#test.declarer] == null) {
      try {
        final res = await ApiClient.instance.dio.put<Map<String, dynamic>>(
          '/trips/$tripId/expenses/$expNumId',
          data: entry.toApiPayload(),
        );
        final saved = res.data?['data'] as Map<String, dynamic>?;
        if (saved != null) {
          entry = TripExpense.fromJson(saved, fallbackTripKey: key).copyWith(
            localReceiptPath: entry.localReceiptPath,
          );
        }
      } catch (_) {}
    }

    final existing = state.expensesByTrip[key] ?? const [];
    final nextList = existing
        .map((e) => e.id == entry.id ? entry : e)
        .toList()
      ..sort((a, b) => b.spentAt.compareTo(a.spentAt));
    state = state.copyWith(
      expensesByTrip: {...state.expensesByTrip, key: nextList},
    );
    return entry;
  }

  Future<void> deleteExpense(Tour tour, String expenseId) async {
    migrateKeyIfNeeded(tour);
    final key = resolveTripExpenseKey(tour);
    final tripId = tour.backendTripId ?? int.tryParse(tour.id);
    final expNumId = int.tryParse(expenseId);
    if (tripId != null &&
        expNumId != null &&
        Zone.current[#test.declarer] == null) {
      try {
        await ApiClient.instance.dio
            .delete<Map<String, dynamic>>('/trips/$tripId/expenses/$expNumId');
      } catch (_) {}
    }

    final existing = state.expensesByTrip[key] ?? const [];
    final nextList = existing.where((e) => e.id != expenseId).toList();
    state = state.copyWith(
      expensesByTrip: {...state.expensesByTrip, key: nextList},
    );
  }
}

final tripExpensesProvider =
    NotifierProvider<TripExpensesNotifier, TripExpensesState>(
  TripExpensesNotifier.new,
);

class TripExpensePdfExporter {
  static String _inr(double val) => 'Rs. ${val.toStringAsFixed(0)}';

  static Future<File> generatePdfFile({
    required Tour tour,
    required List<TripExpense> expenses,
    required TripExpenseSummary summary,
    required EstimatedVsActualComparison comparison,
    required List<ExpenseCategoryItem> catalog,
  }) async {
    final doc = pw.Document();
    final stopNames = tour.visibleStops
        .asMap()
        .entries
        .map((e) => '${e.key + 1}. ${e.value.destination.name} (${e.value.status.name})')
        .join('\n');

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'WAYVO - Trip Expense Report',
                    style: pw.TextStyle(
                      fontSize: 20,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromInt(0xFF1668E3),
                    ),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    tour.title,
                    style: pw.TextStyle(
                      fontSize: 14,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text('${tour.dateLabel}  |  ${tour.totalKm.toStringAsFixed(1)} km'),
                ],
              ),
              pw.Text(
                'Total: ${_inr(summary.totalExpenses)}',
                style: pw.TextStyle(
                  fontSize: 16,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromInt(0xFF122B52),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Divider(),
          pw.SizedBox(height: 10),
          pw.Text(
            'Trip Expense Summary',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Group', 'Amount'],
            data: [
              ['Total Expenses', _inr(summary.totalExpenses)],
              ['Fuel & EV Charging', _inr(summary.fuelAndChargingTotal)],
              ['Food & Drinks', _inr(summary.foodTotal)],
              ['Hotel / Accommodation', _inr(summary.hotelTotal)],
              ['Toll & Parking', _inr(summary.tollAndParkingTotal)],
              ['Other Expenses', _inr(summary.otherTotal)],
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Text(
            'Estimated vs Actual Cost (Only user-confirmed expenses count as actual)',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.TableHelper.fromTextArray(
            headers: ['Metric', 'Amount'],
            data: [
              ['Pre-Trip Estimated Fuel / EV Cost', _inr(comparison.estimatedFuelCostInr)],
              ['Actual Fuel / EV Expenses', _inr(comparison.actualFuelExpensesInr)],
              ['Actual Other Expenses', _inr(comparison.actualOtherExpensesInr)],
              ['Actual Total Trip Spending', _inr(comparison.actualTotalSpendingInr)],
              [
                'Fuel Variance (Actual - Estimated)',
                '${comparison.fuelDifferenceInr >= 0 ? '+' : ''}${_inr(comparison.fuelDifferenceInr)}',
              ],
            ],
          ),
          if (summary.hasSharedExpenses && summary.transfers.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              'Multi-Traveler Settlement Summary',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            ...summary.transfers.map(
              (t) => pw.Text('• ${t.from} pays ${t.to} ${_inr(t.amount)}'),
            ),
          ],
          pw.SizedBox(height: 14),
          pw.Text(
            'Itemized Expenses (${expenses.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (expenses.isEmpty)
            pw.Text('No itemized expenses recorded for this trip.')
          else
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Title', 'Category', 'Payment', 'Paid By', 'Amount'],
              data: expenses.map((e) {
                final cat = ExpenseCategoryItem.resolve(e.category, catalog);
                final dt =
                    '${e.spentAt.day.toString().padLeft(2, '0')}/${e.spentAt.month.toString().padLeft(2, '0')}/${e.spentAt.year}';
                return [
                  dt,
                  e.title,
                  cat.label,
                  e.paymentMethod,
                  e.paidBy ?? 'Self',
                  _inr(e.amount),
                ];
              }).toList(),
            ),
          if (stopNames.isNotEmpty) ...[
            pw.SizedBox(height: 14),
            pw.Text(
              'Stops Covered',
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Text(stopNames, style: const pw.TextStyle(fontSize: 10)),
          ],
        ],
      ),
    );

    final dir = Directory.systemTemp;
    final safeName = tour.title
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_|_$'), '');
    final file = File(
      '${dir.path}/wayvo_expenses_${safeName.isEmpty ? 'trip' : safeName}_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
    await file.writeAsBytes(await doc.save());
    return file;
  }

  static Future<void> sharePdfReport({
    required Tour tour,
    required List<TripExpense> expenses,
    required TripExpenseSummary summary,
    required EstimatedVsActualComparison comparison,
    required List<ExpenseCategoryItem> catalog,
  }) async {
    final file = await generatePdfFile(
      tour: tour,
      expenses: expenses,
      summary: summary,
      comparison: comparison,
      catalog: catalog,
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path)],
        subject: 'WAYVO Expense Report - ${tour.title}',
        text:
            'WAYVO Trip Expense Report for ${tour.title}\nTotal Spent: ₹${summary.totalExpenses.toStringAsFixed(0)} (${expenses.length} items)',
      ),
    );
  }
}
