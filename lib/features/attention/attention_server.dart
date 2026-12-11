import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../shared/session/attention.dart';

/// One message from the `temae` command: which pane, and what happened.
class AttentionEvent {
  const AttentionEvent({required this.paneId, required this.attention});

  final String paneId;
  final Attention attention;
}

/// Listens on a Unix socket for the `temae` command (`temae notify`,
/// `temae hook claude`). Each pane's shell gets the socket path in
/// `TEMAE_SOCKET` and its own id in `TEMAE_PANE_ID`.
///
/// Wire format: lines of `key=<base64 value>`, ended by a line `end`.
class AttentionServer {
  AttentionServer(this.socketPath);

  final String socketPath;
  final _events = StreamController<AttentionEvent>.broadcast();
  ServerSocket? _server;

  Stream<AttentionEvent> get events => _events.stream;

  Future<void> start() async {
    final file = File(socketPath);
    await file.parent.create(recursive: true);
    if (await file.exists()) await file.delete();
    final server = await ServerSocket.bind(
      InternetAddress(socketPath, type: InternetAddressType.unix),
      0,
    );
    _server = server;
    server.listen(_handle);
  }

  void _handle(Socket socket) {
    final buffer = StringBuffer();
    late StreamSubscription<String> sub;
    void finish() {
      sub.cancel();
      socket.destroy();
      final event = eventFromFields(parseFields(buffer.toString()));
      if (event != null) _events.add(event);
    }

    sub = socket
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) {
            buffer.write(chunk);
            if (buffer.toString().contains('\nend')) finish();
          },
          onDone: () {
            if (buffer.isNotEmpty) finish();
          },
          onError: (_) => socket.destroy(),
        );
  }

  Future<void> close() async {
    await _server?.close();
    try {
      await File(socketPath).delete();
    } on FileSystemException {
      // Already gone.
    }
    await _events.close();
  }

  /// Decodes `key=<base64>` lines. Lines that do not decode are skipped.
  static Map<String, String> parseFields(String text) {
    final fields = <String, String>{};
    for (final line in const LineSplitter().convert(text)) {
      final eq = line.indexOf('=');
      if (eq <= 0) continue;
      try {
        fields[line.substring(0, eq)] = utf8.decode(
          base64.decode(line.substring(eq + 1)),
          allowMalformed: true,
        );
      } on FormatException {
        continue;
      }
    }
    return fields;
  }

  /// Turns decoded fields into an event, or null if there is nothing to do.
  static AttentionEvent? eventFromFields(
    Map<String, String> f, {
    DateTime? now,
  }) {
    final pane = f['pane'];
    if (pane == null || pane.isEmpty) return null;
    final at = now ?? DateTime.now();
    final Attention? attention = switch (f['event']) {
      'notify' => Attention(
        switch (f['kind']) {
          'done' => AttentionKind.done,
          'working' => AttentionKind.working,
          'clear' => AttentionKind.none,
          _ => AttentionKind.ask,
        },
        message: f['body'] ?? '',
        source: (f['title'] ?? '').isEmpty ? 'temae notify' : f['title']!,
        at: at,
      ),
      'hook' =>
        f['source'] == 'claude'
            ? attentionFromClaudeHook(f['payload'] ?? '', at: at)
            : null,
      _ => null,
    };
    if (attention == null) return null;
    return AttentionEvent(paneId: pane, attention: attention);
  }

  /// Maps a Claude Code hook payload (JSON on the hook's stdin).
  static Attention? attentionFromClaudeHook(String payload, {DateTime? at}) {
    Map<String, dynamic> json;
    try {
      json = jsonDecode(payload) as Map<String, dynamic>;
    } on Object {
      return null;
    }
    const source = 'Claude Code';
    final message = json['message'] as String? ?? '';
    return switch (json['hook_event_name']) {
      'Notification' => Attention(
        AttentionKind.ask,
        message: message.isEmpty ? '確認を待っています' : message,
        source: source,
        at: at,
      ),
      'Stop' => Attention(
        AttentionKind.done,
        message: '応答が終わりました',
        source: source,
        at: at,
      ),
      'UserPromptSubmit' ||
      'PostToolUse' => Attention(AttentionKind.working, source: source, at: at),
      'SessionEnd' => Attention.none,
      _ => null,
    };
  }
}
