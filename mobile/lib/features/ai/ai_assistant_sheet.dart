import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/network/api_client.dart';
import '../../core/services/permission_service.dart';
import '../../core/services/voice_guidance_service.dart';
import '../../core/theme/app_colors.dart';
import '../privacy/presentation/privacy_consent_provider.dart';

class AiDaySuggestion {
  const AiDaySuggestion({
    required this.day,
    required this.title,
    required this.focus,
    this.breakTip = '',
    this.overnightRecommendation,
  });

  final int day;
  final String title;
  final String focus;
  final String breakTip;
  final String? overnightRecommendation;

  factory AiDaySuggestion.fromJson(Map<String, dynamic> j) => AiDaySuggestion(
        day: (j['day'] as num?)?.toInt() ?? 1,
        title: j['title']?.toString() ?? '',
        focus: j['focus']?.toString() ?? '',
        breakTip: j['breakTip']?.toString() ?? '',
        overnightRecommendation: j['overnightRecommendation']?.toString(),
      );
}

class AiPlanResult {
  const AiPlanResult({
    required this.summary,
    required this.dayWisePlan,
    required this.budgetNote,
    required this.disclaimer,
    this.aiPowered = false,
  });

  final String summary;
  final List<AiDaySuggestion> dayWisePlan;
  final String budgetNote;
  final String disclaimer;
  final bool aiPowered;

  factory AiPlanResult.fromJson(Map<String, dynamic> j) => AiPlanResult(
        summary: j['summary']?.toString() ?? '',
        dayWisePlan: ((j['dayWisePlan'] as List<dynamic>?) ?? [])
            .whereType<Map<String, dynamic>>()
            .map(AiDaySuggestion.fromJson)
            .toList(),
        budgetNote: j['budgetNote']?.toString() ?? '',
        disclaimer: j['disclaimer']?.toString() ??
            'Guidance only — distances and live weather are fetched separately.',
        aiPowered: j['aiPowered'] == true,
      );
}

Future<void> showAiAssistantSheet(
  BuildContext context, {
  String initialFrom = 'Ahmedabad',
  String initialTo = 'Mumbai',
  List<String> stops = const [],
  int days = 2,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => _AiAssistantSheet(
      initialFrom: initialFrom,
      initialTo: initialTo,
      stops: stops,
      days: days,
    ),
  );
}

class _AiAssistantSheet extends ConsumerStatefulWidget {
  const _AiAssistantSheet({
    required this.initialFrom,
    required this.initialTo,
    required this.stops,
    required this.days,
  });

  final String initialFrom;
  final String initialTo;
  final List<String> stops;
  final int days;

  @override
  ConsumerState<_AiAssistantSheet> createState() => _AiAssistantSheetState();
}

class _AiAssistantSheetState extends ConsumerState<_AiAssistantSheet> {
  late final TextEditingController _fromCtrl;
  late final TextEditingController _toCtrl;
  final _budgetCtrl = TextEditingController(text: '15000');
  String _mode = 'car';
  int _days = 2;
  bool _loading = false;
  AiPlanResult? _result;
  String? _voiceFallbackNote;

  Future<void> _activateVoicePrompt() async {
    final lang = ref.read(privacyConsentProvider).preferredLang;
    final status = await ref
        .read(permissionProvider.notifier)
        .requestWithContext(
          context,
          AppPermissionType.microphone,
          lang: lang,
          forcePromptIfPreviouslyDenied: true,
        );
    if (!mounted) return;
    if (status != AppPermissionStatus.granted) {
      setState(() {
        _voiceFallbackNote =
            'Microphone access is turned off — type your origin, destination & budget below instead.';
      });
      return;
    }
    setState(() {
      _voiceFallbackNote =
          'Voice Assistant ready. Tap "Generate AI Suggestions" or refine text fields anytime.';
    });
    await ref
        .read(privacyConsentProvider.notifier)
        .updateConsents(voiceAssistantConsent: true, source: 'voice_prompt');
    await ref.read(voiceGuidanceServiceProvider).speak(
          'Planning trip from ${_fromCtrl.text} to ${_toCtrl.text}.',
          enabled: true,
        );
  }

  @override
  void initState() {
    super.initState();
    _fromCtrl = TextEditingController(text: widget.initialFrom);
    _toCtrl = TextEditingController(text: widget.initialTo);
    _days = widget.days;
    _generate();
  }

  @override
  void dispose() {
    _fromCtrl.dispose();
    _toCtrl.dispose();
    _budgetCtrl.dispose();
    super.dispose();
  }

  Future<void> _generate() async {
    setState(() => _loading = true);
    try {
      final res = await ApiClient.instance.dio.post<Map<String, dynamic>>(
        '/ai/plan',
        data: {
          'fromName': _fromCtrl.text.trim(),
          'toName': _toCtrl.text.trim(),
          'stops': widget.stops,
          'days': _days,
          'budgetInr': double.tryParse(_budgetCtrl.text.trim()),
          'travelMode': _mode,
        },
      );
      final data = res.data?['data'] as Map<String, dynamic>?;
      if (data != null && mounted) {
        setState(() {
          _result = AiPlanResult.fromJson(data);
          _loading = false;
        });
        return;
      }
    } catch (_) {}

    // Offline graceful fallback using local structured summary
    if (!mounted) return;
    setState(() {
      _loading = false;
      _result = AiPlanResult(
        summary:
            '$_days-day ${_mode.toUpperCase()} route outline from ${_fromCtrl.text} to ${_toCtrl.text}. Check OSRM route and live weather before starting.',
        dayWisePlan: [
          for (var d = 1; d <= _days; d++)
            AiDaySuggestion(
              day: d,
              title: 'Day $d: ${_fromCtrl.text} → ${_toCtrl.text}',
              focus: 'Schedule key sightseeing & check weather advisories.',
              breakTip: 'Take a 15-min rest break every ~2.5 hours.',
            ),
        ],
        budgetNote: 'Track fuel, stays & meals in Trip Summary.',
        disclaimer: 'Curated local trip guidance (backend offline fallback).',
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (ctx, scrollCtrl) {
        return ListView(
          controller: scrollCtrl,
          padding: EdgeInsets.fromLTRB(
            18,
            16,
            18,
            MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'WAYVO AI Travel Assistant',
                    style: Theme.of(ctx).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Voice Assistant (optional mic)',
                  icon: const Icon(Icons.mic_none_rounded,
                      color: AppColors.primary),
                  onPressed: _activateVoicePrompt,
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            if (_voiceFallbackNote != null) ...[
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _voiceFallbackNote!,
                  style: const TextStyle(fontSize: 12),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _fromCtrl,
                    decoration: const InputDecoration(labelText: 'From'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _toCtrl,
                    decoration: const InputDecoration(labelText: 'To'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _days,
                    decoration: const InputDecoration(labelText: 'Days'),
                    items: [1, 2, 3, 4, 5, 7]
                        .map((d) => DropdownMenuItem(value: d, child: Text('$d Days')))
                        .toList(),
                    onChanged: (v) => setState(() => _days = v ?? 2),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _mode,
                    decoration: const InputDecoration(labelText: 'Mode'),
                    items: const [
                      DropdownMenuItem(value: 'car', child: Text('Car')),
                      DropdownMenuItem(value: 'bike', child: Text('Bike')),
                      DropdownMenuItem(value: 'public_transport', child: Text('Public')),
                    ],
                    onChanged: (v) => setState(() => _mode = v ?? 'car'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _budgetCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Budget ₹'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _loading ? null : _generate,
              icon: const Icon(Icons.auto_awesome_rounded),
              label: Text(_loading ? 'Planning...' : 'Generate AI Suggestions'),
            ),
            const SizedBox(height: 16),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else if (_result != null) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _result!.aiPowered ? 'Gemini AI Plan' : 'Curated Grounded Plan',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(_result!.summary),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              for (final d in _result!.dayWisePlan)
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.title,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(d.focus),
                        if (d.breakTip.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            'Break Tip: ${d.breakTip}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                        if (d.overnightRecommendation != null)
                          Text(
                            'Overnight: ${d.overnightRecommendation}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                _result!.budgetNote,
                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                _result!.disclaimer,
                style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
              ),
            ],
          ],
        );
      },
    );
  }
}
