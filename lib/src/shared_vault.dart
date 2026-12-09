import 'package:flutter/foundation.dart';

import 'controllers/vault_fill_controller.dart';

/// The controller set up by `VaultFill.initialize`, or null.
final ValueNotifier<VaultFillController?> sharedVault = ValueNotifier(null);
