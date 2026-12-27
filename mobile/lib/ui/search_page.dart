import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/chat_logic.dart';
import '../core/models.dart';
import '../core/timeline.dart';
import '../l10n/app_localizations.dart';
import '../state/chat_state.dart';
import '../state/providers.dart';
import 'avatar.dart';
import 'bots_page.dart';
import 'chat_page.dart';
import 'chat_widgets.dart';
import 'manage_widgets.dart';
import 'theme.dart';

/// The bots whose name or handle has the words typed, and the messages of the chats that hold them all
/// (`messages/search`), newest first. A message opens its chat there.
class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _text = TextEditingController();
  Timer? _soon;

  /// What was asked last; an answer to anything else comes too late.
  String _asked = '';

  /// What the last search found, and its words; it stays until the next one answers.
  ChatHits? _hits;
  String _hitsFor = '';
  bool _failed = false;

  @override
  void dispose() {
    _soon?.cancel();
    _text.dispose();
    super.dispose();
  }

  void _typed() {
    final q = _text.text.trim();
    if (q == _asked) return setState(() {});
    _asked = q;
    _soon?.cancel();
    setState(() {
      _failed = false;
      if (!searchable(q)) _hits = null;
    });
    if (searchable(q) && ref.read(stopAndSearchProvider)) _soon = Timer(const Duration(milliseconds: 300), () => unawaited(_search(q)));
  }

  Future<void> _search(String q) async {
    ChatHits? hits;
    try {
      // Asked anew each time: what was said changes.
      hits = await ref.refresh(chatSearchProvider(q).future);
    } on ApiException {
      // The note under the heading says so.
    }
    if (!mounted || _asked != q) return;
    setState(() {
      _failed = hits == null;
      _hits = hits;
      _hitsFor = q;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final view = ref.watch(botsProvider);
    final s = view.shown;
    final api = ref.watch(currentLinkProvider)?.api;
    final q = _text.text.trim();
    final low = q.toLowerCase();
    final bots = [
      for (final b in s?.bots ?? const <Bot>[])
        if (q.isNotEmpty && ('${b.displayName}\n@${b.handle}'.toLowerCase().contains(low))) b,
    ];
    final hits = _hits;
    final String note;
    if (!ref.watch(stopAndSearchProvider)) {
      note = l.searchNeedsBots(kStopAndSearchSince);
    } else if (_failed) {
      note = l.chatHitsFailed;
    } else if (hits == null) {
      note = l.loading;
    } else if (hits.items.isEmpty) {
      note = l.chatHitsNone;
    } else {
      note = hits.total > hits.items.length ? l.chatHitsMore(hits.items.length) : '';
    }
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _text,
          autofocus: true,
          autocorrect: false,
          textInputAction: TextInputAction.search,
          onChanged: (_) => _typed(),
          decoration: InputDecoration(hintText: l.searchHint, border: InputBorder.none, enabledBorder: InputBorder.none, focusedBorder: InputBorder.none, filled: false),
        ),
        actions: [
          if (_text.text.isNotEmpty)
            IconButton(
              tooltip: l.clear,
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _text.clear();
                _typed();
              },
            ),
        ],
      ),
      body: Column(children: [
        const LinkBanner(),
        Expanded(
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.only(top: 8, bottom: 32),
            children: [
              if (bots.isNotEmpty && api != null) Group(indent: 76, children: [for (final b in bots) BotTile(bot: b, work: view.workOf(b), api: api)]),
              if (searchable(q)) ...[
                GroupHeader(hits != null && hits.total > 0 ? '${l.chatHits} · ${hits.total}' : l.chatHits),
                if (hits != null && hits.items.isNotEmpty)
                  Group(indent: 60, children: [for (final h in hits.items) _HitTile(key: ValueKey('hit-${h.id}'), hit: h, state: s, api: api, words: _hitsFor)]),
                if (note.isNotEmpty) GroupFooter(note),
              ],
            ],
          ),
        ),
      ]),
    );
  }
}

/// A message found: the chat it is in, when, who said it (unless the chat's bot), and the line with its words marked.
class _HitTile extends StatelessWidget {
  const _HitTile({super.key, required this.hit, required this.state, required this.api, required this.words});

  final ChatHit hit;
  final BotsState? state;
  final BotsApi? api;
  final String words;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final bot = state?.bot(hit.bot);
    final said = hit.from == 'user' ? (hit.who.isNotEmpty ? hit.who : l.you) : (hit.from == hit.bot ? '' : state?.bot(hit.from)?.displayName ?? '');
    return ListTile(
      onTap: () => openChat(context, hit.bot, at: hit.id),
      contentPadding: const EdgeInsets.only(left: 14, right: 14),
      horizontalTitleGap: 12,
      leading: bot == null ? null : BotAvatarView(bot: bot, api: api, size: 34),
      title: Row(children: [
        Expanded(child: Text(bot?.displayName ?? hit.bot, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600))),
        const SizedBox(width: 8),
        Text(fmtAgo(context, hit.at), style: TextStyle(fontSize: 12, color: cs.outline)),
      ]),
      subtitle: Text.rich(
        TextSpan(children: [
          if (said.isNotEmpty) TextSpan(text: l.hitBy(said), style: TextStyle(color: cs.outline)),
          for (final (part, marked) in markWords(hit.text, words)) TextSpan(text: part, style: marked ? TextStyle(color: cs.primary, fontWeight: FontWeight.w700) : null),
        ]),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 13.5, height: 1.4, color: cs.onSurfaceVariant),
      ),
    );
  }
}
