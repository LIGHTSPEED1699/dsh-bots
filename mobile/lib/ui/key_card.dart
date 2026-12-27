import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../core/manage.dart';
import '../core/timeline.dart';
import '../l10n/app_localizations.dart';
import '../state/manage_state.dart';
import 'apps_page.dart';
import 'chat_widgets.dart';
import 'manage_widgets.dart';

/// Where a bot's request for an app's key stands, as the panel's `KeyCard` has it: `gone` (the bot no longer uses
/// the app), `missing` (it needs something still), `ready` (filled in since) or `check` (the key it has may not work).
String keyState(AskKey ask, TeamApp? app, AppEntry? entry, {required String botId, required int at}) {
  if (app == null || !app.usedBy.contains(botId)) return 'gone';
  if ((entry?.missingIn(app.values) ?? const []).isNotEmpty || app.issue.isNotEmpty) return 'missing';
  return ask.missing || app.changedAt > at ? 'ready' : 'check';
}

/// An app's name as lists show it: its catalog name, unless it was given one of its own ("GitHub · Forge").
String appLabel(TeamApp app, AppEntry? entry, String lang) {
  final own = app.name.trim();
  return entry != null && !entry.custom && (own.isEmpty || own == entry.name.en || own == entry.name.zh) ? entry.name.of(lang) : own;
}

/// A bot's request for an app's key (`bot_ask_key`): the app, what it still needs, and a button that opens its form.
/// The key goes into the form only, never into the conversation. Once it is in, a tap tells the bot to go on ([onTell],
/// true when that went through).
class KeyCard extends ConsumerStatefulWidget {
  const KeyCard({super.key, required this.ask, required this.botId, required this.at, this.answered = false, this.onTell});

  final AskKey ask;
  final String botId;
  final int at;
  final bool answered;
  final Future<bool> Function(String text)? onTell;

  @override
  ConsumerState<KeyCard> createState() => _KeyCardState();
}

class _KeyCardState extends ConsumerState<KeyCard> {
  bool _busy = false;
  bool _told = false;

  Future<void> _tell(String text) async {
    setState(() => _busy = true);
    final ok = await widget.onTell!(text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _told = ok;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final lang = langOf(context);
    final catalog = ref.watch(catalogProvider).value;
    final app = ref.watch(teamAppsProvider).where((a) => a.id == widget.ask.app).firstOrNull;
    final entry = app == null ? null : catalog?.template(app.template);
    final state = keyState(widget.ask, app, entry, botId: widget.botId, at: widget.at);
    final name = app != null ? appLabel(app, entry, lang) : (widget.ask.name.isNotEmpty ? widget.ask.name : widget.ask.app);
    final fields = app == null || entry == null ? '' : entry.missingIn(app.values).map((f) => f.label.of(lang)).join(l.listSep);
    final open = state == 'missing' || state == 'check';
    final line = switch (state) {
      'missing' => fields.isNotEmpty ? l.askKeyNeeds(fields) : l.needsSetup,
      'ready' => l.askKeyReady,
      'check' => l.askKeyCheckWhy,
      _ => l.askKeyGone,
    };
    const compact = ButtonStyle(visualDensity: VisualDensity.compact);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: open ? warnColor(context).withValues(alpha: 0.45) : cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
        Row(children: [
          AppIcon(entry: entry, name: name, size: 32),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              const SizedBox(height: 1),
              Text(line, style: TextStyle(fontSize: 12.5, height: 1.4, color: state == 'ready' ? okColor(context) : cs.onSurfaceVariant)),
            ]),
          ),
        ]),
        if (open)
          FilledButton(
            style: compact,
            // Its form is laid out from the catalog.
            onPressed: catalog == null ? null : () => unawaited(push<void>(context, AppEditPage(appId: widget.ask.app), dialog: true)),
            child: Text(state == 'missing' ? l.fillKey : l.askKeyCheck),
          )
        else if (state == 'ready' && widget.onTell != null && !widget.answered && !_told)
          FilledButton(style: compact, onPressed: _busy ? null : () => unawaited(_tell(l.askKeyFilled(name))), child: Text(l.askKeyTell)),
      ]),
    );
  }
}
