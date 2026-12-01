// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_sicherungen/app.dart';
import 'package:rosenweg_sicherungen/attrappe.dart';
import 'package:rosenweg_sicherungen/seiten/haupt.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);

  Future<Attrappe> zeigen(WidgetTester t, {Attrappe? a, Size groesse = const Size(412, 2600)}) async {
    t.view.physicalSize = groesse;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    a ??= Attrappe();
    final s = RosenwegSitzung(appAngaben, transport: a);
    await s.starten();
    await t.pumpWidget(
      RosenwegRahmen(
        sitzung: s,
        inhalt: (_) => Haupt(sitzung: s),
      ),
    );
    await t.pumpAndSettle();
    return a;
  }

  /// Seite wegraeumen, damit keine Zeitgeber (Nachfragen) uebrig bleiben.
  Future<void> ende(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump();
  }

  int posts(Attrappe a, String teil, [String methode = 'POST']) =>
      a.anfragen.where((r) => r.methode == methode && r.pfad.contains(teil)).length;
  int gets(Attrappe a, String pfad) => a.anfragen.where((r) => r.methode == 'GET' && r.pfad == pfad).length;

  /// Knopf im geöffneten Dialog (die Liste dahinter hat oft gleich beschriftete).
  Finder imDialog(String text) => find.descendant(of: find.byType(AlertDialog), matching: find.widgetWithText(FilledButton, text));

  Future<void> zuPcs(WidgetTester t) async {
    await t.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text('PCs')));
    await t.pumpAndSettle();
  }

  test('Immer gruen (Technik): kein Wechsel nach Gruppe', () {
    expect(appAngaben.gruppe, RosenwegGruppe.technik);
    expect(appAngaben.farbGruppen, isEmpty);
    final bewohner = Rechte.ausAuthMe({
      'groups': ['stweg3-eigentuemer'],
    });
    expect(gruppeAusRechten(appAngaben, bewohner), RosenwegGruppe.technik);
    expect(appAngaben.kennung, 'ch.rosenweg4303.sicherungen');
  });

  testWidgets('Backup-Server: Warnungen, Belegung, Computer ohne Sicherung', (t) async {
    final a = await zeigen(t);
    expect(find.text('1 Warnung'), findsOneWidget);
    expect(find.textContaining('Belegt 2,9 TB von 7,3 TB (40 %)'), findsOneWidget);
    expect(find.textContaining('keine Sicherung auf dem Backup-Server: VM 140 test'), findsOneWidget);
    expect(find.text('Seit 4 Tagen keine neue Sicherung'), findsOneWidget);
    expect(gets(a, '/api/sicherungen/pbs'), 1);
    await ende(t);
  });

  testWidgets('Backup-Server nicht lesbar: ganzer Satz, kein Fachtext', (t) async {
    await zeigen(t, a: Attrappe(pbsLesbar: false));
    expect(find.textContaining('Der Backup-Server antwortet gerade nicht'), findsOneWidget);
    expect(find.textContaining('ECONNREFUSED'), findsNothing);
    await ende(t);
  });

  testWidgets('Backup-Server nicht angebunden: Hinweis mit „Wer es einrichtet“', (t) async {
    await zeigen(t, a: Attrappe(pbsFehlt: ['PBS_AUDIT_TOKEN']));
    expect(find.text('Der Backup-Server ist noch nicht angebunden'), findsOneWidget);
    expect(find.textContaining('Wer es einrichtet'), findsOneWidget);
    await ende(t);
  });

  testWidgets('PCs: Schritt n von 6, Bereit zum Sichern und Startknopf', (t) async {
    await zeigen(t);
    await zuPcs(t);
    expect(find.text('Büro-PC 1'), findsOneWidget);
    expect(find.text('Schritt 4 von 6: Bereit zum Sichern'), findsOneWidget);
    expect(find.text('Schritt 1 von 6: MAC-Adresse eintragen'), findsOneWidget);
    expect(find.text('Schritt 2 von 6: Sicherung vormerken'), findsOneWidget);
    expect(find.text('Schritt 3 von 6: PC vom Netz starten'), findsOneWidget);
    expect(find.text('Schritt 5 von 6: Sicherung läuft'), findsOneWidget);
    expect(find.text('Schritt 6 von 6: Fertig: PC neu starten oder ausschalten'), findsOneWidget);
    expect(find.text('Sicherung starten'), findsOneWidget);
    expect(find.textContaining('37,2 %'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Sicherung starten fragt nach und startet', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Archiv-PC jetzt sichern?'), findsOneWidget);
    expect(posts(a, '/start'), 0);
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/archiv/start'), 1);
    expect(find.textContaining('Gestartet (VM 9010)'), findsOneWidget);
    expect(find.text('Schritt 5 von 6: Sicherung läuft'), findsNWidgets(2));
    await ende(t);
  });

  testWidgets('Vormerken mit „danach automatisch sichern“ (Vorgabe an)', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Sicherung vormerken'));
    await t.pumpAndSettle();
    expect(find.text('Danach automatisch sichern'), findsOneWidget);
    await t.tap(imDialog('Vormerken'));
    await t.pumpAndSettle();
    final r = a.anfragen.firstWhere((r) => r.pfad.endsWith('/pcs/buero-1/vormerkung'));
    expect(r.koerper, {'auto': true});
    await ende(t);
  });

  testWidgets('Vormerken ohne Haken schickt auto: false', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Sicherung vormerken'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(imDialog('Vormerken'));
    await t.pumpAndSettle();
    expect(a.anfragen.firstWhere((r) => r.pfad.endsWith('/vormerkung')).koerper, {'auto': false});
    await ende(t);
  });

  testWidgets('Vom Netz starten fragt nach und schickt den Befehl', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('PC vom Netz starten').last);
    await t.pumpAndSettle();
    // Der Kasse-PC ist noch nicht vorbereitet: erst die Rueckfrage
    expect(find.textContaining('noch nicht vorbereitet'), findsOneWidget);
    await t.tap(imDialog('Trotzdem vom Netz starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('in etwa 2 Minuten neu'), findsOneWidget);
    await t.tap(imDialog('Vom Netz starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/api/stations/v2/admin/kasse/befehle'), 1);
    expect(find.text('Befehl ist unterwegs …'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Abbild-Stand: Banner mit Warnung, wenn es aelter ist als main', (t) async {
    await zeigen(t, a: Attrappe(abbildVeraltet: true));
    await zuPcs(t);
    expect(find.textContaining('Abbild auf dem Netzstart-Server: Stand aaaaaaa1'), findsOneWidget);
    expect(find.textContaining('Sicherung: SATA zuerst'), findsOneWidget);
    expect(find.textContaining('älter als der letzte Commit'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Abbild aktuell: keine Warnung', (t) async {
    await zeigen(t);
    await zuPcs(t);
    expect(find.textContaining('Abbild entspricht dem letzten Stand'), findsOneWidget);
    expect(find.textContaining('älter als der letzte Commit'), findsNothing);
    await ende(t);
  });

  testWidgets('Sicherung starten mit veraltetem Abbild fragt zusaetzlich nach', (t) async {
    final a = await zeigen(t, a: Attrappe(abbildVeraltet: true));
    await zuPcs(t);
    await t.tap(find.text('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.text('Das Abbild ist veraltet'), findsOneWidget);
    await t.tap(imDialog('Trotzdem sichern'));
    await t.pumpAndSettle();
    expect(find.textContaining('Archiv-PC jetzt sichern?'), findsOneWidget);
    expect(posts(a, '/start'), 0);
    await ende(t);
  });

  testWidgets('Fuer Sicherung vorbereiten: eigener Schritt vor dem Netzstart, Ergebnis wird gezeigt', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Kasse-PC').first);
    await t.pumpAndSettle();
    expect(find.text('Noch nicht vorbereitet'), findsOneWidget);
    await t.tap(find.text('Für Sicherung vorbereiten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Der PC startet dabei nicht neu'), findsWidgets);
    await t.tap(imDialog('Vorbereiten'));
    await t.pumpAndSettle();
    final r = a.anfragen.lastWhere((r) => r.pfad.endsWith('/api/stations/v2/admin/kasse/befehle'));
    expect(r.koerper, {'art': 'sicherung_vorbereiten', 'parameter': <String, dynamic>{}});
    expect(find.text('Vorbereitet'), findsOneWidget);
    expect(find.textContaining('Secure Boot aus · BitLocker aus'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Secure Boot an: Netzstart wird nicht gesetzt', (t) async {
    final a = await zeigen(t);
    (a.pc('kasse')!['agent'] as Map)['vorbereitung'] = {
      'zustand': 'warnung',
      'text': 'Vorbereitet, mit Hinweisen.',
      'hinweise': ['Secure Boot ist an: der Netzstart wird von der Firmware abgewiesen. Erst im BIOS ausschalten.'],
      'ergebnis': {'treiber': 'ok', 'gastagent': 'ok', 'secure_boot': 'an', 'bitlocker': 'an'},
    };
    await zuPcs(t);
    await t.tap(find.text('PC vom Netz starten').last);
    await t.pumpAndSettle();
    expect(find.textContaining('Secure Boot ist an – der Netzstart würde'), findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(posts(a, '/api/stations/v2/admin/kasse/befehle'), 0);
    await ende(t);
  });

  testWidgets('Als VM wiederherstellen: Haken „danach auf virtio umstellen“ (Vorgabe an), Auftrag laeuft', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Saal-PC').first);
    await t.pumpAndSettle();
    expect(find.textContaining('VM 9004 „saal-pc-vm“ auf pve1, stopped, Platten an sata, Netz vmbr0, pc-q35-11.1'), findsOneWidget);
    await t.tap(find.text('Als VM wiederherstellen'));
    await t.pumpAndSettle();
    expect(find.text('Danach auf virtio umstellen'), findsOneWidget);
    expect(find.textContaining('neuer MAC-Adresse (nie der des PCs)'), findsOneWidget);
    await t.tap(imDialog('Wiederherstellen'));
    await t.pumpAndSettle();
    final r = a.anfragen.firstWhere((r) => r.pfad.endsWith('/pcs/saal/wiederherstellen'));
    expect(r.koerper, {'umstellen': true});
    expect(find.textContaining('Gestartet: VM 9005 auf pve1, danach Umstellung auf virtio'), findsOneWidget);
    expect(find.textContaining('Wiederherstellung läuft (VM 9005 auf pve1)'), findsOneWidget);
    expect(find.text('Als VM wiederherstellen'), findsNothing, reason: 'solange der Auftrag laeuft, kein zweiter');
    await ende(t);
  });

  testWidgets('Wiederherstellen ohne Haken schickt umstellen: false; mit Karte wartet es auf die E-Mail', (t) async {
    final a = await zeigen(t, a: Attrappe(karte: true));
    await zuPcs(t);
    await t.tap(find.text('Saal-PC').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Als VM wiederherstellen'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(imDialog('Wiederherstellen'));
    await t.pumpAndSettle();
    expect(a.anfragen.firstWhere((r) => r.pfad.endsWith('/wiederherstellen')).koerper, {'umstellen': false});
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Auf virtio umstellen: nur bei SATA, fragt nach, schickt die VM-Nummer', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Saal-PC').first);
    await t.pumpAndSettle();
    await t.tap(find.text('Auf virtio umstellen'));
    await t.pumpAndSettle();
    expect(find.textContaining('VM 9004 auf virtio umstellen?'), findsOneWidget);
    await t.tap(imDialog('Umstellen'));
    await t.pumpAndSettle();
    expect(a.anfragen.firstWhere((r) => r.pfad.endsWith('/pcs/saal/umstellen')).koerper, {'vmid': 9004});
    expect(find.textContaining('Umstellung auf virtio läuft (VM 9004'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Wiederherstellen und Umstellen nicht eingerichtet: kein Knopf', (t) async {
    await zeigen(
      t,
      a: Attrappe(wiederherstellenFehlt: ['PVE_API_TOKEN'], umstellenFehlt: ['PVE_KNOTEN_ADRESSEN']),
    );
    await zuPcs(t);
    await t.tap(find.text('Saal-PC').first);
    await t.pumpAndSettle();
    expect(find.text('Als VM wiederherstellen'), findsNothing);
    expect(find.text('Auf virtio umstellen'), findsNothing);
    await ende(t);
  });

  testWidgets('Nach Erfolg: PC neu starten fragt nach; ausschalten ebenso', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('PC neu starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Saal-PC jetzt neu starten?'), findsOneWidget);
    await t.tap(imDialog('Neu starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/saal/neustart'), 1);
    expect(find.text('Der PC startet in wenigen Sekunden neu.'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Mit der Karte: Neustart wartet auf die E-Mail, nichts ist passiert', (t) async {
    final a = await zeigen(t, a: Attrappe(karte: true));
    await zuPcs(t);
    await t.tap(find.text('PC neu starten'));
    await t.pumpAndSettle();
    await t.tap(imDialog('Neu starten'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    expect(find.text('Der PC startet in wenigen Sekunden neu.'), findsNothing);
    expect(posts(a, '/neustart'), 1);
    await ende(t);
  });

  testWidgets('Fehler beim Starten: ganzer Satz', (t) async {
    final a = await zeigen(t);
    a.erzwungen['POST /api/sicherungen/pcs/archiv/start'] = (status: 502, json: {'error': 'sichern hat nicht gestartet: Exit 3'});
    await zuPcs(t);
    await t.tap(find.text('Sicherung starten'));
    await t.pumpAndSettle();
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Das hat nicht geklappt'), findsOneWidget);
    expect(find.textContaining('Exit'), findsNothing);
    await ende(t);
  });

  testWidgets('Fehlende Einrichtung: Hinweis und kein Startknopf', (t) async {
    await zeigen(t, a: Attrappe(sichernFehlt: ['PC_TOKEN']));
    await zuPcs(t);
    expect(find.text('Das Starten der Sicherung ist noch nicht eingerichtet'), findsOneWidget);
    expect(find.textContaining('Wer es einrichtet'), findsOneWidget);
    expect(find.text('Sicherung starten'), findsNothing);
    expect(find.text('PC neu starten'), findsNothing);
    await ende(t);
  });

  testWidgets('Bereit zum Sichern: fragt alle 10 Sekunden nach', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    final vorher = gets(a, '/api/sicherungen/pcs');
    await t.pump(const Duration(seconds: 10));
    await t.pump();
    expect(gets(a, '/api/sicherungen/pcs'), vorher + 1);
    await t.pump(const Duration(seconds: 10));
    await t.pump();
    expect(gets(a, '/api/sicherungen/pcs'), vorher + 2);
    await ende(t);
    final nachher = gets(a, '/api/sicherungen/pcs');
    await t.pump(const Duration(seconds: 30));
    expect(gets(a, '/api/sicherungen/pcs'), nachher, reason: 'ohne sichtbare Seite keine Abfragen');
  });

  testWidgets('PC eintragen: Formular, Speichern, neuer PC in der Liste', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('PC eintragen'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Name'), 'Lager-PC');
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(posts(a, '/api/sicherungen/pcs'), 1);
    expect(find.text('Lager-PC'), findsOneWidget);
    await ende(t);
  });

  testWidgets('PC ohne Namen eintragen: Hinweis statt Absenden', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('PC eintragen'));
    await t.pumpAndSettle();
    await t.tap(find.text('Speichern'));
    await t.pumpAndSettle();
    expect(find.text('Bitte einen Namen für den PC eintragen.'), findsOneWidget);
    expect(posts(a, '/api/sicherungen/pcs'), 0);
    await ende(t);
  });

  testWidgets('Eigenen PC loeschen: Rueckfrage, dann weg', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await t.tap(find.text('Werkstatt-PC'));
    await t.pumpAndSettle();
    await t.tap(find.text('PC-Eintrag löschen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Sicherungen auf dem Backup-Server bleiben unberührt'), findsOneWidget);
    await t.tap(imDialog('Löschen'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/werkstatt', 'DELETE'), 1);
    expect(find.text('Werkstatt-PC'), findsNothing);
    await ende(t);
  });

  testWidgets('Desktop: Tabelle statt Karten, Startknopf in der Zeile', (t) async {
    final a = await zeigen(t, groesse: const Size(1300, 900));
    expect(find.byType(NavigationRail), findsOneWidget);
    await t.tap(find.text('PCs').first);
    await t.pumpAndSettle();
    expect(find.text('Nächster Schritt'), findsOneWidget); // Kopfzeile der Tabelle
    expect(find.text('Adresse'), findsOneWidget);
    await t.tap(find.text('Sicherung starten'));
    await t.pumpAndSettle();
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/archiv/start'), 1);
    await ende(t);
  });

  testWidgets('Ohne Technik kommt niemand hinein', (t) async {
    final a = await zeigen(t, a: Attrappe(gruppen: ['stweg3-eigentuemer']));
    expect(find.text('Keine Berechtigung'), findsOneWidget);
    expect(a.anfragen.any((r) => r.pfad.startsWith('/api/sicherungen')), isFalse);
    await ende(t);
  });
}
