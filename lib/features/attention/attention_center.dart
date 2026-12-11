import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../shared/session/attention.dart';
import '../../shared/session/attention_source.dart';
import 'attention_server.dart';
import 'native_bridge.dart';

/// Gathers attention from every pane: routes `temae` messages to panes,
/// posts macOS notifications when a pane starts waiting, and keeps the Dock
/// badge at the number of panes waiting for you.
class AttentionCenter extends ChangeNotifier {
  AttentionCenter({required this.bridge, Stream<AttentionEvent>? events}) {
    _sub = events?.listen(_onEvent);
  }

  final NativeBridge bridge;
  final Map<String, AttentionSource> _panes = {};
  final Map<String, AttentionKind> _lastKind = {};
  final Map<String, VoidCallback> _listeners = {};
  StreamSubscription<AttentionEvent>? _sub;

  Iterable<AttentionSource> get panes => _panes.values;

  int get waitingCount => _panes.values
      .where((s) => s.attention.value.kind == AttentionKind.ask)
      .length;

  void register(AttentionSource session) {
    _panes[session.id] = session;
    _lastKind[session.id] = session.attention.value.kind;
    final listener = _listeners[session.id] = () => _onPaneChanged(session);
    session.attention.addListener(listener);
  }

  void unregister(AttentionSource session) {
    final listener = _listeners.remove(session.id);
    if (listener != null) session.attention.removeListener(listener);
    _panes.remove(session.id);
    _lastKind.remove(session.id);
    _updateBadge();
    notifyListeners();
  }

  /// The next pane waiting for you, oldest first; for ⌘⇧U.
  AttentionSource? nextWaiting() {
    final waiting =
        _panes.values
            .where((s) => s.attention.value.kind == AttentionKind.ask)
            .toList()
          ..sort(
            (a, b) => (a.attention.value.at ?? DateTime(0)).compareTo(
              b.attention.value.at ?? DateTime(0),
            ),
          );
    return waiting.isEmpty ? null : waiting.first;
  }

  void _onEvent(AttentionEvent event) {
    _panes[event.paneId]?.setAttention(event.attention);
  }

  void _onPaneChanged(AttentionSource session) {
    final attention = session.attention.value;
    final previous = _lastKind[session.id];
    _lastKind[session.id] = attention.kind;
    if (attention.kind != previous) {
      if (attention.kind == AttentionKind.ask) {
        bridge.notify(
          title:
              '確認待ち · ${attention.source.isEmpty ? 'Temae' : attention.source}',
          body: attention.message.isEmpty
              ? session.displayName
              : attention.message,
          paneId: session.id,
          sound: true,
        );
      } else if (attention.kind == AttentionKind.done) {
        bridge.notify(
          title:
              '終わりました · ${attention.source.isEmpty ? 'Temae' : attention.source}',
          body: session.displayName,
          paneId: session.id,
        );
      }
    }
    _updateBadge();
    notifyListeners();
  }

  void _updateBadge() => bridge.setBadge(waitingCount);

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
