import 'dart:io';
import 'dart:math' as math;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/maps/map_providers.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/permission_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/location_formatter.dart';
import '../../../core/widgets/app_card.dart';
import '../../auth/presentation/auth_provider.dart';
import '../data/fuel_calculator_model.dart';
import '../data/tour_model.dart';
import '../data/trip_expense_model.dart';
import '../data/trip_expense_service.dart';

String _formatDateTimeShort(DateTime dt) {
  final day = dt.day.toString().padLeft(2, '0');
  const months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final mon = months[dt.month - 1];
  final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final m = dt.minute.toString().padLeft(2, '0');
  final ap = dt.hour >= 12 ? 'PM' : 'AM';
  return '$day $mon · $h:$m $ap';
}

String _resolveReceiptFullUrl(String url) {
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  final root = ApiClient.instance.dio.options.baseUrl
      .replaceFirst(RegExp(r'/api/?$'), '');
  return '$root$url';
}

class AddEditExpenseSheet extends ConsumerStatefulWidget {
  const AddEditExpenseSheet({
    super.key,
    required this.tour,
    this.existing,
  });

  final Tour tour;
  final TripExpense? existing;

  static Future<TripExpense?> show(
    BuildContext context, {
    required Tour tour,
    TripExpense? existing,
  }) {
    return showModalBottomSheet<TripExpense>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AddEditExpenseSheet(tour: tour, existing: existing),
    );
  }

  @override
  ConsumerState<AddEditExpenseSheet> createState() =>
      _AddEditExpenseSheetState();
}

class _AddEditExpenseSheetState extends ConsumerState<AddEditExpenseSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleCtrl;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _notesCtrl;
  late final TextEditingController _paidByCtrl;
  late final TextEditingController _participantsCtrl;

  late String _categoryKey;
  late String _paymentMethod;
  late DateTime _spentAt;
  double? _locationLat;
  double? _locationLng;
  String? _localReceiptPath;
  String? _remoteReceiptUrl;

  bool _isShared = false;
  SplitType _splitType = SplitType.equal;
  final Map<String, TextEditingController> _customSplitCtrls = {};
  bool _saving = false;
  bool _fetchingGps = false;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final userName = ref.read(authProvider).user.name.trim();
    final defaultSelf = userName.isNotEmpty ? userName : 'You';

    _titleCtrl = TextEditingController(text: e?.title ?? '');
    _amountCtrl = TextEditingController(
      text: e != null ? e.amount.toStringAsFixed(0) : '',
    );
    _locationCtrl = TextEditingController(text: e?.locationName ?? '');
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
    _paidByCtrl = TextEditingController(text: e?.paidBy ?? defaultSelf);

    final defaultTravelers = <String>[
      defaultSelf,
      if (widget.tour.travellersCount > 1)
        for (var i = 2; i <= widget.tour.travellersCount; i++) 'Traveler $i',
    ];
    final existingParticipants = e != null && e.splits.isNotEmpty
        ? e.splits.map((s) => s.participant).toList()
        : (defaultTravelers.length > 1
            ? defaultTravelers
            : [defaultSelf, 'Traveler 2']);
    _participantsCtrl = TextEditingController(
      text: existingParticipants.join(', '),
    );

    _categoryKey = e?.category ?? 'petrol';
    _paymentMethod = e?.paymentMethod ?? 'UPI';
    _spentAt = e?.spentAt ?? DateTime.now();
    _locationLat = e?.locationLat;
    _locationLng = e?.locationLng;
    _localReceiptPath = e?.localReceiptPath;
    _remoteReceiptUrl = e?.receiptUrl;

    _isShared = e?.isShared ?? (widget.tour.travellersCount > 1);
    _splitType = (e?.splitType == SplitType.custom)
        ? SplitType.custom
        : SplitType.equal;
    if (e != null) {
      for (final s in e.splits) {
        _customSplitCtrls[s.participant] = TextEditingController(
          text: s.amountOwed.toStringAsFixed(0),
        );
      }
    }
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _amountCtrl.dispose();
    _locationCtrl.dispose();
    _notesCtrl.dispose();
    _paidByCtrl.dispose();
    _participantsCtrl.dispose();
    for (final c in _customSplitCtrls.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _participants => _participantsCtrl.text
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toSet()
      .toList();

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _spentAt,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_spentAt),
    );
    if (!mounted) return;
    setState(() {
      _spentAt = DateTime(
        date.year,
        date.month,
        date.day,
        time?.hour ?? _spentAt.hour,
        time?.minute ?? _spentAt.minute,
      );
    });
  }

  Future<void> _useCurrentGps() async {
    setState(() => _fetchingGps = true);
    try {
      final gps = ref.read(gpsProvider);
      var pos = gps.position;
      if (pos == null) {
        await ref
            .read(gpsProvider.notifier)
            .refreshCurrentLocation(requestPermission: true);
        pos = ref.read(gpsProvider).position;
      }
      if (pos == null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('GPS unavailable — enter location manually.'),
            ),
          );
        }
        return;
      }
      _locationLat = pos.latitude;
      _locationLng = pos.longitude;
      final rev = await ref
          .read(geocodingServiceProvider)
          .reverseGeocode(pos.latitude, pos.longitude);
      if (!mounted) return;
      setState(() {
        _locationCtrl.text = LocationFormatter.formatLocationName(
          rev.displayName,
          fallback: 'Current Location',
        );
      });
    } finally {
      if (mounted) setState(() => _fetchingGps = false);
    }
  }

  Future<void> _pickReceipt(ImageSource source) async {
    final permType = source == ImageSource.camera
        ? AppPermissionType.camera
        : AppPermissionType.photos;
    final permStatus = await ref
        .read(permissionProvider.notifier)
        .requestWithContext(
          context,
          permType,
          forcePromptIfPreviouslyDenied: true,
        );
    if (source == ImageSource.camera &&
        permStatus != AppPermissionStatus.granted) {
      return;
    }
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          _localReceiptPath = picked.path;
          _remoteReceiptUrl = null;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not pick image on this device.'),
          ),
        );
      }
    }
  }

  List<ExpenseSplitShare> _buildSplits(double amount) {
    if (!_isShared) return const [];
    final people = _participants;
    if (people.isEmpty) return const [];
    if (_splitType == SplitType.equal) {
      final per = double.parse((amount / people.length).toStringAsFixed(2));
      return [
        for (var i = 0; i < people.length; i++)
          ExpenseSplitShare(
            participant: people[i],
            amountOwed: i == people.length - 1
                ? double.parse(
                    (amount - per * (people.length - 1)).toStringAsFixed(2),
                  )
                : per,
          ),
      ];
    }
    return people
        .map((p) => ExpenseSplitShare(
              participant: p,
              amountOwed: double.tryParse(
                      (_customSplitCtrls[p]?.text ?? '').trim()) ??
                  0.0,
            ))
        .toList();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = double.tryParse(_amountCtrl.text.trim()) ?? 0;
    if (amount <= 0) return;

    setState(() => _saving = true);
    try {
      final splits = _buildSplits(amount);
      final draft = TripExpense(
        id: widget.existing?.id ?? '',
        tripKey: resolveTripExpenseKey(widget.tour),
        category: _categoryKey,
        title: _titleCtrl.text.trim(),
        amount: amount,
        spentAt: _spentAt,
        paymentMethod: _paymentMethod,
        paidBy: _paidByCtrl.text.trim().isNotEmpty
            ? _paidByCtrl.text.trim()
            : 'You',
        isShared: _isShared && splits.isNotEmpty,
        splitType: _isShared ? _splitType : SplitType.none,
        splits: splits,
        locationName: _locationCtrl.text.trim().isNotEmpty
            ? _locationCtrl.text.trim()
            : null,
        locationLat: _locationLat,
        locationLng: _locationLng,
        notes: _notesCtrl.text.trim(),
        receiptUrl: _remoteReceiptUrl,
        localReceiptPath: _localReceiptPath,
      );

      final notifier = ref.read(tripExpensesProvider.notifier);
      final saved = widget.existing != null
          ? await notifier.updateExpense(widget.tour, draft)
          : await notifier.addExpense(widget.tour, draft);

      if (mounted) Navigator.of(context).pop(saved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categories = ref.watch(expenseCategoriesProvider);
    final selectedExists = categories.any((c) => c.key == _categoryKey);
    final activeCategoryKey =
        selectedExists ? _categoryKey : categories.first.key;
    final amountVal = double.tryParse(_amountCtrl.text.trim()) ?? 0.0;
    final people = _participants;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.existing != null
                          ? 'Edit Trip Expense'
                          : 'Add Trip Expense',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: activeCategoryKey,
                decoration: const InputDecoration(
                  labelText: 'Expense Category',
                ),
                items: categories
                    .map(
                      (c) => DropdownMenuItem<String>(
                        value: c.key,
                        child: Row(
                          children: [
                            Icon(c.icon, size: 18, color: c.color),
                            const SizedBox(width: 8),
                            Text(c.label),
                          ],
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _categoryKey = v);
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _titleCtrl,
                decoration: const InputDecoration(
                  labelText: 'Expense Title',
                  hintText: 'e.g. Petrol Pump Refill, Lunch, Toll',
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Title required' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    flex: 5,
                    child: TextFormField(
                      controller: _amountCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: 'Amount (₹)',
                        prefixText: '₹ ',
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (v) {
                        final n = double.tryParse((v ?? '').trim());
                        if (n == null || n <= 0) return 'Enter amount > 0';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 6,
                    child: InkWell(
                      onTap: _pickDateTime,
                      borderRadius: BorderRadius.circular(12),
                      child: InputDecorator(
                        decoration: const InputDecoration(
                          labelText: 'Date & Time',
                          suffixIcon: Icon(Icons.edit_calendar_rounded, size: 18),
                        ),
                        child: Text(
                          _formatDateTimeShort(_spentAt),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                'Payment Method',
                style: Theme.of(context).textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: TripExpense.paymentMethods
                    .map(
                      (m) => ChoiceChip(
                        label: Text(m),
                        selected: _paymentMethod == m,
                        onSelected: (_) => setState(() => _paymentMethod = m),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _locationCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Location (optional)',
                        hintText: 'Highway / City',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                      onPressed: _fetchingGps ? null : _useCurrentGps,
                      icon: _fetchingGps
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.my_location_rounded, size: 18),
                      label: const Text('GPS'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _notesCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Text(
                    'Receipt / Bill Photo (optional)',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                  const Spacer(),
                  IconButton(
                    tooltip: 'Capture bill photo',
                    onPressed: () => _pickReceipt(ImageSource.camera),
                    icon: const Icon(Icons.photo_camera_outlined),
                  ),
                  IconButton(
                    tooltip: 'Choose receipt from gallery',
                    onPressed: () => _pickReceipt(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                  ),
                ],
              ),
              if ((_localReceiptPath != null && _localReceiptPath!.isNotEmpty) ||
                  (_remoteReceiptUrl != null && _remoteReceiptUrl!.isNotEmpty))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: _localReceiptPath != null &&
                                _localReceiptPath!.isNotEmpty
                            ? Image.file(
                                File(_localReceiptPath!),
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                              )
                            : Image.network(
                                _resolveReceiptFullUrl(_remoteReceiptUrl!),
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) => Container(
                                  width: 64,
                                  height: 64,
                                  color: AppColors.primaryLight,
                                  child: const Icon(Icons.receipt_long_rounded),
                                ),
                              ),
                      ),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text(
                          'Receipt attached',
                          style: TextStyle(fontSize: 12),
                        ),
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          _localReceiptPath = null;
                          _remoteReceiptUrl = null;
                        }),
                        child: const Text('Remove'),
                      ),
                    ],
                  ),
                ),
              const Divider(height: 18),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Shared / Multi-Traveler Expense'),
                subtitle: const Text(
                  'Track who paid and split equally or custom (optional)',
                  style: TextStyle(fontSize: 12),
                ),
                value: _isShared,
                onChanged: (v) => setState(() => _isShared = v),
              ),
              if (_isShared) ...[
                TextFormField(
                  controller: _paidByCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Paid By',
                    hintText: 'Traveler name (e.g. You)',
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _participantsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Split Between (comma-separated)',
                    hintText: 'You, Raj, Priya',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Equal Split'),
                      selected: _splitType == SplitType.equal,
                      onSelected: (_) =>
                          setState(() => _splitType = SplitType.equal),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: const Text('Custom Split'),
                      selected: _splitType == SplitType.custom,
                      onSelected: (_) =>
                          setState(() => _splitType = SplitType.custom),
                    ),
                  ],
                ),
                if (people.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  if (_splitType == SplitType.equal)
                    Text(
                      amountVal > 0
                          ? 'Each owes ₹${(amountVal / people.length).toStringAsFixed(2)} (${people.length} travelers)'
                          : 'Equal split across ${people.length} travelers',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primary,
                      ),
                    )
                  else
                    Column(
                      children: people.map((p) {
                        final ctrl = _customSplitCtrls.putIfAbsent(
                          p,
                          () => TextEditingController(),
                        );
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(child: Text(p)),
                              SizedBox(
                                width: 120,
                                child: TextField(
                                  controller: ctrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  decoration: const InputDecoration(
                                    prefixText: '₹ ',
                                    isDense: true,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                ],
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed:
                          _saving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                      ),
                      onPressed: _saving ? null : _save,
                      child: Text(_saving
                          ? 'Saving...'
                          : (widget.existing != null ? 'Update Expense' : 'Save Expense')),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class TripExpenseTrackerCard extends ConsumerStatefulWidget {
  const TripExpenseTrackerCard({
    super.key,
    required this.tour,
  });

  final Tour tour;

  @override
  ConsumerState<TripExpenseTrackerCard> createState() =>
      _TripExpenseTrackerCardState();
}

class _TripExpenseTrackerCardState
    extends ConsumerState<TripExpenseTrackerCard> {
  String _selectedCategoryFilter = 'all';
  DateTime? _selectedDateFilter;
  bool _exportingPdf = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(tripExpensesProvider.notifier).loadForTour(widget.tour),
    );
  }

  @override
  void didUpdateWidget(covariant TripExpenseTrackerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tour.id != widget.tour.id ||
        oldWidget.tour.backendTripId != widget.tour.backendTripId) {
      Future.microtask(
        () => ref.read(tripExpensesProvider.notifier).loadForTour(widget.tour),
      );
    }
  }

  Future<void> _confirmDelete(TripExpense expense) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense?'),
        content: Text(
          'Remove "${expense.title}" (₹${expense.amount.toStringAsFixed(0)}) from this trip?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref
          .read(tripExpensesProvider.notifier)
          .deleteExpense(widget.tour, expense.id);
    }
  }

  void _viewReceipt(TripExpense expense) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppBar(
              title: Text(expense.title),
              automaticallyImplyLeading: false,
              actions: [
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 420),
              child: expense.localReceiptPath != null &&
                      expense.localReceiptPath!.isNotEmpty
                  ? Image.file(
                      File(expense.localReceiptPath!),
                      fit: BoxFit.contain,
                    )
                  : Image.network(
                      _resolveReceiptFullUrl(expense.receiptUrl ?? ''),
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => const Padding(
                        padding: EdgeInsets.all(24),
                        child: Text('Unable to load receipt image'),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final expState = ref.watch(tripExpensesProvider);
    final categories = ref.watch(expenseCategoriesProvider);
    final allExpenses = expState.expensesFor(widget.tour);
    final summary = TripExpenseSummary.compute(allExpenses, catalog: categories);

    final estimatedFuel = widget.tour.estimatedFuelCostInr ??
        ref.watch(fuelCalculatorProvider).fuelExpenseInr(widget.tour.totalKm);
    final comparison = EstimatedVsActualComparison(
      estimatedFuelCostInr: estimatedFuel,
      actualFuelExpensesInr: summary.fuelAndChargingTotal,
      actualOtherExpensesInr:
          double.parse((summary.totalExpenses - summary.fuelAndChargingTotal).toStringAsFixed(2)),
      actualTotalSpendingInr: summary.totalExpenses,
    );

    final filtered = allExpenses.where((e) {
      if (_selectedCategoryFilter != 'all' &&
          e.category != _selectedCategoryFilter) {
        return false;
      }
      if (_selectedDateFilter != null) {
        final d = e.spentAt;
        if (d.year != _selectedDateFilter!.year ||
            d.month != _selectedDateFilter!.month ||
            d.day != _selectedDateFilter!.day) {
          return false;
        }
      }
      return true;
    }).toList();

    final fuelVarSign = comparison.fuelDifferenceInr >= 0 ? '+' : '-';
    final fuelVarAbs = comparison.fuelDifferenceInr.abs().toStringAsFixed(0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Trip Expense Summary Card + Chart
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Trip Expense Summary',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 36),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    onPressed: () => AddEditExpenseSheet.show(
                      context,
                      tour: widget.tour,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add Expense'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Expenses: ₹${summary.totalExpenses.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.navy,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      children: [
                        _GroupStatPill(
                          label: 'Fuel',
                          amount: summary.fuelAndChargingTotal,
                        ),
                        _GroupStatPill(
                          label: 'Food',
                          amount: summary.foodTotal,
                        ),
                        _GroupStatPill(
                          label: 'Hotel',
                          amount: summary.hotelTotal,
                        ),
                        _GroupStatPill(
                          label: 'Toll & Parking',
                          amount: summary.tollAndParkingTotal,
                        ),
                        _GroupStatPill(
                          label: 'Other',
                          amount: summary.otherTotal,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (summary.breakdown.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Category Breakdown',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    SizedBox(
                      width: 96,
                      height: 96,
                      child: CustomPaint(
                        painter: _ExpenseDonutPainter(summary.breakdown),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        children: summary.breakdown
                            .map(
                              (b) => Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: b.category.color,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        b.category.label,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    Text(
                                      '₹${b.total.toStringAsFixed(0)} (${b.percentage.toStringAsFixed(0)}%)',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // 2. Estimated vs Actual Cost Card
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Estimated vs Actual Cost',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              _MetricRow(
                label: 'Estimated Fuel / EV Cost (Pre-Trip)',
                value: '₹${comparison.estimatedFuelCostInr.toStringAsFixed(0)}',
              ),
              _MetricRow(
                label: 'Actual Fuel / EV Expenses Entered',
                value:
                    '₹${comparison.actualFuelExpensesInr.toStringAsFixed(0)}',
              ),
              _MetricRow(
                label: 'Actual Other Expenses',
                value: '₹${comparison.actualOtherExpensesInr.toStringAsFixed(0)}',
              ),
              const Divider(height: 14),
              _MetricRow(
                label: 'Actual Total Trip Spending',
                value: '₹${comparison.actualTotalSpendingInr.toStringAsFixed(0)}',
                bold: true,
              ),
              _MetricRow(
                label: 'Fuel Difference (Actual - Estimated)',
                value: '$fuelVarSign₹$fuelVarAbs',
                valueColor: comparison.fuelDifferenceInr > 0
                    ? AppColors.danger
                    : AppColors.success,
                bold: true,
              ),
              const SizedBox(height: 6),
              const Text(
                'Note: Pre-trip fuel estimate is never added automatically as an actual expense.',
                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),

        // 3. Multi-Traveler Settlement Summary (shown when shared expenses exist)
        if (summary.hasSharedExpenses) ...[
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Group Split & Settlement Summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...summary.balances.map(
                  (b) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            b.participant,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          'Paid ₹${b.paid.toStringAsFixed(0)} · Share ₹${b.owed.toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                if (summary.transfers.isNotEmpty) ...[
                  const Divider(height: 14),
                  ...summary.transfers.map(
                    (t) => Padding(
                      padding: const EdgeInsets.only(bottom: 2),
                      child: Text(
                        '• ${t.from} pays ${t.to} ₹${t.amount.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],

        const SizedBox(height: 12),

        // 4. Filterable Expense List + PDF Export
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recorded Expenses (${filtered.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  IconButton(
                    tooltip: _selectedDateFilter == null
                        ? 'Filter by date'
                        : 'Clear date filter',
                    onPressed: () async {
                      if (_selectedDateFilter != null) {
                        setState(() => _selectedDateFilter = null);
                        return;
                      }
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.now(),
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null && mounted) {
                        setState(() => _selectedDateFilter = picked);
                      }
                    },
                    icon: Icon(
                      _selectedDateFilter != null
                          ? Icons.event_busy_rounded
                          : Icons.calendar_today_rounded,
                      size: 19,
                    ),
                  ),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 34),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _exportingPdf
                        ? null
                        : () async {
                            setState(() => _exportingPdf = true);
                            try {
                              await TripExpensePdfExporter.sharePdfReport(
                                tour: widget.tour,
                                expenses: allExpenses,
                                summary: summary,
                                comparison: comparison,
                                catalog: categories,
                              );
                            } catch (err) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('PDF export error: $err'),
                                  ),
                                );
                              }
                            } finally {
                              if (mounted) setState(() => _exportingPdf = false);
                            }
                          },
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 16),
                    label: Text(_exportingPdf ? 'PDF...' : 'PDF'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: _selectedCategoryFilter == 'all',
                      onSelected: (_) =>
                          setState(() => _selectedCategoryFilter = 'all'),
                    ),
                    const SizedBox(width: 6),
                    for (final c in categories) ...[
                      ChoiceChip(
                        label: Text(c.label),
                        selected: _selectedCategoryFilter == c.key,
                        onSelected: (_) =>
                            setState(() => _selectedCategoryFilter = c.key),
                      ),
                      const SizedBox(width: 6),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Center(
                    child: Text(
                      allExpenses.isEmpty
                          ? 'No expenses recorded yet. Tap "Add Expense" to log fuel, food, stays, or tolls.'
                          : 'No expenses match your selected category or date filter.',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                )
              else
                ...filtered.map((e) {
                  final cat = ExpenseCategoryItem.resolve(e.category, categories);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            radius: 18,
                            backgroundColor: cat.color.withValues(alpha: 0.14),
                            child: Icon(cat.icon, size: 18, color: cat.color),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        e.title,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                    ),
                                    Text(
                                      '₹${e.amount.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15,
                                        color: AppColors.navy,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${cat.label} · ${_formatDateTimeShort(e.spentAt)} · ${e.paymentMethod}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                                if (e.locationName != null &&
                                    LocationFormatter.formatLocationName(
                                      e.locationName,
                                      fallback: '',
                                    ).isNotEmpty)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'Location: ${LocationFormatter.formatLocationName(e.locationName)}',
                                      style:
                                          Theme.of(context).textTheme.bodySmall,
                                    ),
                                  ),
                                if (e.isShared)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 2),
                                    child: Text(
                                      'Shared · Paid by ${e.paidBy ?? "You"} (${e.splitType.name} split)',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.primary,
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    if (e.hasReceipt)
                                      TextButton.icon(
                                        style: TextButton.styleFrom(
                                          minimumSize: const Size(0, 30),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                        ),
                                        onPressed: () => _viewReceipt(e),
                                        icon: const Icon(
                                          Icons.receipt_outlined,
                                          size: 15,
                                        ),
                                        label: const Text('Receipt'),
                                      ),
                                    const Spacer(),
                                    IconButton(
                                      tooltip: 'Edit expense',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () =>
                                          AddEditExpenseSheet.show(
                                        context,
                                        tour: widget.tour,
                                        existing: e,
                                      ),
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 18,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Delete expense',
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _confirmDelete(e),
                                      icon: const Icon(
                                        Icons.delete_outline_rounded,
                                        size: 18,
                                        color: AppColors.danger,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        ),
      ],
    );
  }
}

class _GroupStatPill extends StatelessWidget {
  const _GroupStatPill({required this.label, required this.amount});
  final String label;
  final double amount;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        '$label: ₹${amount.toStringAsFixed(0)}',
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _MetricRow extends StatelessWidget {
  const _MetricRow({
    required this.label,
    required this.value,
    this.bold = false,
    this.valueColor,
  });

  final String label;
  final String value;
  final bool bold;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseDonutPainter extends CustomPainter {
  const _ExpenseDonutPainter(this.slices);
  final List<CategoryBreakdownSlice> slices;

  @override
  void paint(Canvas canvas, Size size) {
    final total = slices.fold<double>(0, (s, x) => s + x.total);
    if (total <= 0) return;
    final rect = Offset.zero & size;
    const stroke = 16.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.butt;

    var start = -math.pi / 2;
    for (final s in slices) {
      final sweep = (s.total / total) * math.pi * 2;
      paint.color = s.category.color;
      canvas.drawArc(
        rect.deflate(stroke / 2),
        start,
        sweep,
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _ExpenseDonutPainter old) => old.slices != slices;
}
