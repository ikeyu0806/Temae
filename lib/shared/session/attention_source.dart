import 'package:flutter/foundation.dart';

import 'attention.dart';

/// Something that can want your eyes: a terminal pane.
abstract interface class AttentionSource {
  String get id;

  /// A short name for notifications.
  String get displayName;
  ValueListenable<Attention> get attention;
  void setAttention(Attention value);
}
