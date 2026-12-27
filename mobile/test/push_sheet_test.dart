// The notifications sheet on a phone that cannot get them: Android without Google Play services.
import 'dart:async';

import 'package:dsh_bots/l10n/app_localizations.dart';
import 'package:dsh_bots/push/push.dart';
import 'package:dsh_bots/push/push_sheet.dart';
import 'package:dsh_bots/push/push_state.dart';
import 'package:dsh_bots/state/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support.dart';

/// An Android phone without Google Play services: no token can be had.
class NoGmsPush extends FakePush {
  @override
  String get platform => 'android';
  @override
  Future<String> permission() async => 'granted';
  @override
  Future<({String token, String env})?> token() async => via.getui ? null : throw const PushException('nogms');
}

void main() {
  testWidgets('a phone without Google services is told so, and offered Feishu', (tester) async {
    final api = await openApp(tester, push: NoGmsPush());
    api.gets['mobile/push'] = () => {'ok': true, 'relay': 'https://relay.test', 'vapid': 'BPub'};
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await container.read(pushProvider.notifier).sync('c1', api);
    await settle(tester);
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    final c = (await container.read(computersProvider.future)).active!;
    unawaited(showPushSheet(tester.element(find.byType(Scaffold).first), c));
    await settle(tester);
    expect(find.text(l.pushNoGms), findsOneWidget);
    expect(find.text(l.pushUseFeishu), findsOneWidget);
  });

  testWidgets('with Getui in the build it is offered too, and starts only after the person agrees', (tester) async {
    final native = NoGmsPush()..via = const PushChannels(channel: 'fcm', available: ['fcm', 'getui']);
    final api = await openApp(tester, push: native);
    api.gets['mobile/push'] = () => {'ok': true, 'relay': 'https://relay.test', 'vapid': 'BPub'};
    final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
    await container.read(pushProvider.notifier).sync('c1', api);
    await settle(tester);
    final l = AppLocalizations.of(tester.element(find.byType(Scaffold).first));
    final c = (await container.read(computersProvider.future)).active!;
    unawaited(showPushSheet(tester.element(find.byType(Scaffold).first), c));
    await settle(tester);
    expect(find.text(l.pushNoGmsGetui), findsOneWidget);
    expect(find.text(l.pushUseFeishu), findsOneWidget);
    // Not agreed: nothing starts.
    await tester.tap(find.byKey(const Key('push-use-getui')));
    await settle(tester);
    expect(find.text(l.pushGetuiBody), findsOneWidget);
    expect(find.text(l.pushGetuiPrivacy), findsOneWidget);
    await tester.tap(find.text(l.cancel));
    await settle(tester);
    expect(native.via.channel, 'fcm');
    await tester.tap(find.byKey(const Key('push-use-getui')));
    await settle(tester);
    await tester.tap(find.byKey(const Key('push-getui-agree')));
    await settle(tester);
    expect(native.via.channel, 'getui');
    expect(find.byKey(const Key('push-use-getui')), findsNothing);
    // Back to Google, which needs no questions.
    await tester.ensureVisible(find.byKey(const Key('push-via-fcm')));
    await tester.tap(find.byKey(const Key('push-via-fcm')));
    await settle(tester);
    expect(native.via.channel, 'fcm');
  });
}
