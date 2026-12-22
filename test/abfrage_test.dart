// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_sicherungen/abfrage.dart';
import 'package:rosenweg_sicherungen/app.dart';
import 'package:rosenweg_sicherungen/attrappe.dart';

Map<String, Object?> m(int id, String art, {String pc = 'buero-pc', String? text}) =>
    {'id': id, 'pc': pc, 'name': pc, 'art': art, 'text': text, 'zeit': '2026-12-22T10:00:00Z'};

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  setUp(() => Benachrichtigung.attrappe = []);

  test('Titel je Art', () {
    String t(String art) => Meldung.aus(m(1, art)).titel;
    expect(t('erfolg'), 'Sicherung fertig – buero-pc');
    expect(t('fehler'), 'Sicherung fehlgeschlagen – buero-pc');
    expect(t('nicht_in_ordnung'), 'Sicherung nicht in Ordnung – buero-pc');
    expect(t('verloren'), 'Sicherung: Verbindung verloren – buero-pc');
    expect(t('auto-fehlgeschlagen'), 'Sicherung startete nicht von selbst – buero-pc');
    expect(t('ablauf-fertig'), 'Sicherung läuft – buero-pc');
  });

  test('Abfrage: erster Lauf still, dann jede neue Meldung einmal, je PC die neueste', () async {
    final a = Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    final k = HintergrundKontext(sitzung: s, speicher: AppSpeicher.imSpeicher(), imHintergrund: true);
    a.meldungen.add(m(1, 'erfolg'));
    await sicherungAbfrage(k);
    expect(Benachrichtigung.attrappe, isEmpty);

    a.meldungen.insertAll(0, [m(3, 'fehler', text: 'VM 900: Fehler – Platte voll'), m(2, 'auto-fehlgeschlagen')]);
    await sicherungAbfrage(k);
    final b = Benachrichtigung.attrappe!.single;
    expect(b.titel, 'Sicherung fehlgeschlagen – buero-pc');
    expect(b.text, 'VM 900: Fehler – Platte voll');
    expect(b.ziel, 'pc/buero-pc');

    Benachrichtigung.attrappe!.clear();
    await sicherungAbfrage(k);
    expect(Benachrichtigung.attrappe, isEmpty, reason: 'nichts doppelt');

    a.meldungen.insert(0, m(4, 'erfolg', pc: 'kasse'));
    await sicherungAbfrage(k);
    expect(Benachrichtigung.attrappe!.single.titel, 'Sicherung fertig – kasse');
  });
}
