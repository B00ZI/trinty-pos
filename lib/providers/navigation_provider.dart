import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../service/activation_service.dart';

/// Whether the Games section should be visible (controlled by settings).
final showGamesProvider = StateProvider<bool>((ref) => false);

/// P68: the boot activation check, isolated in a provider so the shell
/// awaits one future (and widget tests can boot the shell without the
/// secure-storage platform channels, which don't exist in tests).
final activationGateProvider = FutureProvider<bool>(
  (ref) => ActivationService.isActivated(),
);
