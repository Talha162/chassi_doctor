import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:motorsport/config/theme/theme_controller.dart';
import 'package:motorsport/constants/app_colors.dart';
import 'package:motorsport/models/geometry_tool.dart';
import 'package:motorsport/services/account_service.dart';
import 'package:motorsport/services/supabase/supabase_client_service.dart';
import 'package:motorsport/utils/app_error.dart';
import 'package:motorsport/utils/app_snackbar.dart';
import 'package:motorsport/utils/motion.dart';
import 'package:motorsport/utils/validators.dart';
import 'package:motorsport/view/screens/geometry/geometry_calculator_screen.dart';
import 'package:motorsport/view/screens/geometry/setup_sheets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:motorsport/services/analytics_service.dart';

/// The car's track type ("Oval" / "Circuit/Road Course"), for session names.
Future<String?> _trackType() async {
  final uid = Supabase.instance.client.auth.currentUser?.id;
  if (uid == null) return null;
  try {
    final c = await SupabaseService.instance.getLatestTrackConfigurationForUser(uid);
    return c?.trackType;
  } catch (_) {
    return null;
  }
}

/// Opens the Setup Log for the current event, or asks "New event?" first when
/// there is none or it is older than yesterday.
Future<void> openSetupLog(BuildContext context, {bool newEvent = false}) async {
  final account = AccountService.instance;
  var event = account.currentEvent.value ?? await account.loadCurrentEvent();
  if (!context.mounted) return;
  if (newEvent || event == null || !event.isCurrent) {
    event = await showEventSheet(context, previous: event);
    if (event == null || !context.mounted) return;
  }
  final current = event;
  var log = await account.setupLogFor(current).catchError((_) => null);
  Analytics.log('setup_log_open', {
    'new_event': newEvent,
    'has_log': log != null,
  });
  await Get.to(
    () => GeometryCalculatorScreen(
      tool: GeometryTool.setupRecord,
      initialSetup: log,
      event: current,
    ),
  );
}

/// Makes sure there is a current event, asking once if needed. With
/// [allowSkip], a driver who isn't at an event can say so; they are not asked
/// again today.
Future<CurrentEvent?> ensureCurrentEvent(
  BuildContext context, {
  bool allowSkip = false,
}) async {
  final account = AccountService.instance;
  final event = account.currentEvent.value ?? await account.loadCurrentEvent();
  if (event != null && event.isCurrent) return event;
  if (allowSkip && _skippedToday()) return null;
  if (!context.mounted) return null;
  final saved = await showEventSheet(context, previous: event, allowSkip: allowSkip);
  if (saved == null && allowSkip) _skippedOn = DateUtils.dateOnly(DateTime.now());
  return saved;
}

DateTime? _skippedOn;
bool _skippedToday() =>
    _skippedOn != null && _skippedOn == DateUtils.dateOnly(DateTime.now());

/// "New event?": event name, track, day and session. The last track is ready
/// to pick. Saves to the account and returns the new current event.
Future<CurrentEvent?> showEventSheet(
  BuildContext context, {
  CurrentEvent? previous,
  bool allowSkip = false,
}) async {
  final trackType = await _trackType();
  if (!context.mounted) return null;
  return showModalBottomSheet<CurrentEvent>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: appSheetFrame(
        ctx,
        child: _EventForm(
          previous: previous,
          sessions: SessionNames.forTrackType(trackType),
          allowSkip: allowSkip,
        ),
      ),
    ),
  );
}

class _EventForm extends StatefulWidget {
  const _EventForm({
    required this.previous,
    required this.sessions,
    required this.allowSkip,
  });

  final CurrentEvent? previous;
  final List<String> sessions;
  final bool allowSkip;

  @override
  State<_EventForm> createState() => _EventFormState();
}

class _EventFormState extends State<_EventForm> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController();
  late final _track = TextEditingController(text: widget.previous?.trackName);
  final _other = TextEditingController();
  DateTime _date = DateUtils.dateOnly(DateTime.now());
  late String? _session = widget.sessions.first;
  bool _otherSelected = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _track.dispose();
    _other.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 1, 12, 31),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: ColorScheme.dark(
            primary: kSecondaryColor,
            surface: kPrimaryColor,
            onSurface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await AccountService.instance.saveCurrentEvent(
        eventName: _name.text,
        trackName: _track.text,
        eventDate: _date,
        session: _otherSelected ? _other.text : _session,
      );
      Analytics.log('event_started', {
        'session': _otherSelected ? 'Other' : _session,
      });
      HapticFeedback.mediumImpact();
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = friendlyError(e, fallback: "Couldn't save the event. Please try again.");
        });
      }
    }
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    final gold = kSecondaryColor;
    final isDark = ThemeController.instance.isDarkMode;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: _saving
          ? null
          : (_) {
              HapticFeedback.selectionClick();
              onTap();
            },
      showCheckmark: false,
      selectedColor: gold,
      backgroundColor: kPrimaryColor.withValues(alpha: 0.55),
      side: BorderSide(color: selected ? gold : kBorderColor2),
      labelStyle: TextStyle(
        color: selected ? (isDark ? Colors.black : kPrimaryColor) : kTertiaryColor,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final gold = kSecondaryColor;
    final isDark = ThemeController.instance.isDarkMode;
    final previousTrack = widget.previous?.trackName;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'New event?',
              style: TextStyle(color: kWhiteColor, fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              'Saved to your account, so Setup Help, the calculators and the '
              'Setup Log (here and on the website) start filled in.',
              style: TextStyle(
                color: kTertiaryColor.withValues(alpha: 0.75),
                fontSize: 13.5,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 18),
            TextFormField(
              controller: _name,
              enabled: !_saving,
              maxLength: 80,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.next,
              style: TextStyle(color: kWhiteColor),
              cursorColor: gold,
              decoration: appSheetDecoration('Event', hint: 'e.g. Club meeting'),
              validator: AppValidators.requiredText(label: 'the event', max: 80),
            ),
            const SizedBox(height: 8),
            TextFormField(
              controller: _track,
              enabled: !_saving,
              maxLength: 80,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.done,
              style: TextStyle(color: kWhiteColor),
              cursorColor: gold,
              decoration: appSheetDecoration('Track', hint: 'e.g. Mendips Raceway'),
              validator: AppValidators.requiredText(label: 'the track', max: 80),
            ),
            if (previousTrack != null && _track.text != previousTrack)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() => _track.text = previousTrack),
                  icon: Icon(Icons.history_rounded, size: 18, color: gold),
                  label: Text('Same track: $previousTrack', style: TextStyle(color: gold)),
                ),
              ),
            const SizedBox(height: 8),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _saving ? null : _pickDate,
              child: InputDecorator(
                decoration: appSheetDecoration('Day').copyWith(
                  suffixIcon: Icon(Icons.calendar_today_rounded,
                      color: kTertiaryColor.withValues(alpha: 0.6), size: 20),
                ),
                child: Text(
                  formatSetupDate(_date),
                  style: TextStyle(color: kWhiteColor, fontSize: 16),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Next session',
              style: TextStyle(color: kTertiaryColor, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in widget.sessions)
                  _chip(s, !_otherSelected && _session == s, () => setState(() {
                        _otherSelected = false;
                        _session = s;
                      })),
                _chip('Other', _otherSelected, () => setState(() => _otherSelected = true)),
              ],
            ),
            if (_otherSelected) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _other,
                enabled: !_saving,
                autofocus: true,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: kWhiteColor),
                cursorColor: gold,
                decoration: appSheetDecoration('Session name', hint: 'e.g. Heat 3, Consolation'),
                validator: AppValidators.requiredText(label: 'a session name', max: 40),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: Color(0xffFF6B6B))),
            ],
            const SizedBox(height: 18),
            PressScale(
              child: ElevatedButton(
                onPressed: _saving ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: gold,
                  foregroundColor: isDark ? Colors.black : kPrimaryColor,
                  elevation: 0,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.4),
                      )
                    : const Text(
                        'Start event',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                      ),
              ),
            ),
            if (widget.allowSkip)
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: Text(
                  "Not at an event, skip",
                  style: TextStyle(color: kTertiaryColor.withValues(alpha: 0.8)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Keeps a Setup Help tip in the current event's Setup Log, asking for the
/// event first if needed. Returns true when kept.
Future<bool> keepTipInSetupLog(
  BuildContext context,
  Map<String, dynamic> Function() entry,
) async {
  final event = await ensureCurrentEvent(context);
  if (event == null) return false;
  try {
    await AccountService.instance.addAdviceToSetupLog(event: event, entry: entry());
    HapticFeedback.mediumImpact();
    showSuccessSnackbar(
      'Next session, the Setup Log asks whether it helped.',
      title: 'Kept in your Setup Log',
    );
    return true;
  } catch (e) {
    showErrorSnackbar(friendlyError(e), title: "Couldn't keep this tip");
    return false;
  }
}
