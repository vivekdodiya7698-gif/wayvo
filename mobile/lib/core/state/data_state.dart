import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/state_views.dart';

/// Controls the simulated/real data state (ready, loading, empty, error, noInternet)
/// so every screen can demonstrate and recover from all four required states.
class UiStateController extends Notifier<UiStateMode> {
  @override
  UiStateMode build() => UiStateMode.ready;

  void setMode(UiStateMode mode) => state = mode;

  Future<void> retry() async {
    state = UiStateMode.loading;
    await Future<void>.delayed(const Duration(milliseconds: 350));
    state = UiStateMode.ready;
  }
}

final uiStateProvider = NotifierProvider<UiStateController, UiStateMode>(
  UiStateController.new,
);
