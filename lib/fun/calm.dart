import 'package:flutter/widgets.dart';

/// Whether effects should be calm (reduced motion, no particles, soft sounds).
///
/// [calm] is the user's choice: `true` or `false` wins; `null` follows the platform's
/// reduce-motion setting (`MediaQuery.disableAnimations`). Every fun widget takes a
/// `bool? calm` with this meaning; pass `ref.watch(funSettingsProvider).calm` to it.
bool resolveCalm(BuildContext context, bool? calm) =>
    calm ?? MediaQuery.maybeDisableAnimationsOf(context) ?? false;
