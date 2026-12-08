/// How much a pane wants your eyes. AI CLIs move a pane between these.
enum AttentionKind {
  /// Nothing to see.
  none,

  /// An AI is working on your request (考え中).
  working,

  /// An AI finished and the result is ready (完了). Quiet: no sound.
  done,

  /// An AI is waiting for you: a permission prompt, a question (確認待ち).
  ask;

  bool get wantsYou => this == ask || this == done;
}

class Attention {
  const Attention(this.kind, {this.message = '', this.source = '', this.at});

  static const Attention none = Attention(AttentionKind.none);

  final AttentionKind kind;

  /// What the program said, e.g. "Claude needs your permission to use Bash".
  final String message;

  /// Who said it: "Claude Code", "Codex", or a terminal notification.
  final String source;
  final DateTime? at;

  String get label => switch (kind) {
    AttentionKind.none => '',
    AttentionKind.working => '考え中',
    AttentionKind.done => '終わりました',
    AttentionKind.ask => '確認待ち',
  };

  @override
  String toString() => 'Attention($kind, $source: $message)';
}
