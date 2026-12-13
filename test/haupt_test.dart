// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_sicherungen/app.dart';
import 'package:rosenweg_sicherungen/attrappe.dart';
import 'package:rosenweg_sicherungen/seiten/bausteine.dart';
import 'package:rosenweg_sicherungen/seiten/haupt.dart';
import 'package:rosenweg_sicherungen/sicherungen.dart';

void main() {
  setUpAll(() => Protokoll.nurKonsole = true);
  Attrappe? zuletzt;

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

  /// Einen PC auf dem Handy oeffnen (Einzelseite mit allen Knoepfen).
  Future<void> oeffnen(WidgetTester t, String name) async {
    await t.tap(find.text(name));
    await t.pumpAndSettle();
  }

  Finder knopf(String text) => find.widgetWithText(FilledButton, text);

  testWidgets('PCs: Schritt n von 6, Bereit zum Sichern und Startknopf', (t) async {
    await zeigen(t);
    await zuPcs(t);
    expect(find.text('Büro-PC 1'), findsOneWidget);
    expect(find.text('Schritt 4 von 6: Bereit zum Sichern'), findsOneWidget);
    expect(find.text('Schritt 1 von 6: MAC-Adresse eintragen'), findsOneWidget);
    expect(find.text('Schritt 2 von 6: Sicherung vormerken'), findsNWidgets(2)); // Büro-PC 1 und Bibliothek-PC
    expect(find.text('Schritt 3 von 6: PC vom Netz starten'), findsOneWidget);
    expect(find.text('Schritt 5 von 6: Sicherung läuft'), findsOneWidget);
    expect(find.text('Schritt 6 von 6: Fertig: PC neu starten oder ausschalten'), findsOneWidget);
    expect(find.text('Sicherung starten'), findsWidgets);
    expect(find.textContaining('37,2 %'), findsOneWidget);
    // Die Einzelknöpfe stehen nicht mehr in der Liste
    expect(find.text('PC vom Netz starten'), findsNothing);
    expect(find.text('Sicherung vormerken'), findsNothing);
    await ende(t);
  });

  testWidgets('Bereit zum Sichern: nur der letzte Schritt fragt nach und startet', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Archiv-PC');
    await t.tap(knopf('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Archiv-PC jetzt sichern?'), findsOneWidget);
    expect(posts(a, '/start'), 0);
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/archiv/start'), 1);
    expect(find.textContaining('Gestartet (VM 9010)'), findsOneWidget);
    expect(find.text('Schritt 5 von 6: Sicherung läuft'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Der eine Knopf: Rückfrage, POST …/ablauf, Schrittliste mit Abbrechen', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Bibliothek-PC');
    expect(find.text('Technik'), findsOneWidget);
    await t.tap(knopf('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Bibliothek-PC jetzt sichern?'), findsOneWidget);
    expect(find.textContaining('startet dabei in etwa 2 Minuten einmal neu'), findsOneWidget);
    expect(posts(a, '/ablauf'), 0);
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/bibliothek/ablauf'), 1);
    expect(find.textContaining('Gestartet. Unter dem PC steht'), findsOneWidget);
    expect(find.text('Sicherung wird vorbereitet und gestartet'), findsOneWidget);
    expect(find.textContaining('PC vorbereiten (Treiber, Gast-Agent)'), findsOneWidget);
    expect(find.textContaining('Prüfen (Secure Boot, BitLocker)'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Abbrechen'), findsOneWidget);
    expect(find.text('Technik'), findsNothing, reason: 'während des Ablaufs keine Einzelknöpfe');
    // Abbrechen: fragt nach, DELETE, Kasten „Abgebrochen“
    await t.tap(find.widgetWithText(OutlinedButton, 'Abbrechen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Den Ablauf für Bibliothek-PC abbrechen?'), findsOneWidget);
    await t.tap(imDialog('Abbrechen'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/bibliothek/ablauf', 'DELETE'), 1);
    expect(find.text('Abgebrochen'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Der eine Knopf ohne Agent: Netzstart von Hand, Hinweis steht beim Schritt „warten“', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Büro-PC 1');
    await t.tap(knopf('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('keinen Rosenweg-Agenten'), findsOneWidget);
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/buero-1/ablauf'), 1);
    expect(find.textContaining('Warten, bis der PC von Hand vom Netz gestartet wird'), findsOneWidget);
    expect(find.textContaining('beim Einschalten das Startmenü öffnen'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Mit der Karte wartet der eine Knopf auf die E-Mail', (t) async {
    final a = await zeigen(t, a: Attrappe(karte: true));
    await zuPcs(t);
    await oeffnen(t, 'Bibliothek-PC');
    await t.tap(knopf('Sicherung starten'));
    await t.pumpAndSettle();
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.text('Bestätigung per E-Mail nötig'), findsOneWidget);
    expect(posts(a, '/pcs/bibliothek/ablauf'), 1);
    expect(find.text('Sicherung wird vorbereitet und gestartet'), findsNothing);
    await ende(t);
  });

  testWidgets('Veraltetes Abbild: Warnkarte und Warnung vor dem Sichern', (t) async {
    await zeigen(t, a: Attrappe(abbildVeraltet: true));
    await zuPcs(t);
    expect(find.text('Abbild auf dem Netzstart-Server: veraltet'), findsOneWidget);
    expect(find.textContaining('älter als der letzte Stand auf main'), findsOneWidget);
    await t.tap(find.text('Abbild auf dem Netzstart-Server: veraltet'));
    await t.pumpAndSettle();
    expect(find.textContaining('älter als der letzte Stand auf main'), findsNothing, reason: 'eingeklappt');
    await oeffnen(t, 'Bibliothek-PC');
    await t.tap(knopf('Sicherung starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Achtung: Das Abbild auf dem Netzstart-Server ist älter'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Aktuelles Abbild: eine Zeile, Einzelheiten erst nach Antippen', (t) async {
    await zeigen(t);
    await zuPcs(t);
    expect(find.textContaining('letzter Stand von sicherung/'), findsNothing);
    await t.tap(find.text('Abbild auf dem Netzstart-Server: aktuell'));
    await t.pumpAndSettle();
    expect(find.textContaining('letzter Stand von sicherung/'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Fortschritt: Balken, Dauer und Warnung; ohne „nicht vorgemerkt“ daneben', (t) async {
    final pc = Pc.aus({
      'id': 'x', 'hostname': 'X', 'mac': 'aa-bb-cc-dd-ee-ff',
      'ablauf': {
        'zustand': 'laeuft', 'schritt': 'vorbereiten',
        'fortschritt': {'anteil': 0, 'text': 'Schritt 1 von 6 · seit 9 Min.', 'warnung': 'steckt vielleicht fest'},
      },
    });
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StandAnzeige(pc: pc, ausfuehrlich: false))));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.text('Schritt 1 von 6 · seit 9 Min.'), findsOneWidget);
    expect(find.textContaining('steckt vielleicht fest'), findsOneWidget);
    expect(find.text('nicht vorgemerkt'), findsNothing);
  });

  testWidgets('Technik: eingeklappt; Vormerken mit „danach automatisch sichern“ (Vorgabe an)', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Büro-PC 1');
    expect(find.text('Sicherung vormerken'), findsNothing, reason: 'Technik ist eingeklappt');
    await t.tap(find.text('Technik'));
    await t.pumpAndSettle();
    expect(find.textContaining('Die Einzelschritte, die „Sicherung starten“ sonst selbst'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, 'Sicherung vormerken'));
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
    await oeffnen(t, 'Büro-PC 1');
    await t.tap(find.text('Technik'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(OutlinedButton, 'Sicherung vormerken'));
    await t.pumpAndSettle();
    await t.tap(find.byType(CheckboxListTile));
    await t.pump();
    await t.tap(imDialog('Vormerken'));
    await t.pumpAndSettle();
    expect(a.anfragen.firstWhere((r) => r.pfad.endsWith('/vormerkung')).koerper, {'auto': false});
    await ende(t);
  });

  testWidgets('Technik: Vom Netz starten fragt nach und schickt den Befehl', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Kasse-PC');
    await t.tap(find.text('Technik'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(OutlinedButton, 'PC vom Netz starten'));
    await t.pumpAndSettle();
    expect(find.textContaining('in etwa 2 Minuten neu'), findsOneWidget);
    await t.tap(imDialog('Vom Netz starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/api/stations/v2/admin/kasse/befehle'), 1);
    expect(find.text('Befehl ist unterwegs …'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Technik: Für Sicherung vorbereiten schickt den Agent-Befehl, danach das Ergebnis', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Bibliothek-PC');
    await t.tap(find.text('Technik'));
    await t.pumpAndSettle();
    expect(find.text('noch nicht vorbereitet'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, 'Für Sicherung vorbereiten'));
    await t.pumpAndSettle();
    expect(find.textContaining('Der PC startet dabei nicht neu'), findsOneWidget);
    await t.tap(imDialog('Vorbereiten'));
    await t.pumpAndSettle();
    expect((a.anfragen.lastWhere((r) => r.pfad.endsWith('/befehle')).koerper as Map)['art'], 'sicherung_vorbereiten');
    expect(find.text('wird vorbereitet …'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('vorbereitet'), findsOneWidget);
    expect(find.textContaining('Secure Boot aus · BitLocker aus · Treiber ok · Gast-Agent ok'), findsOneWidget);
    await ende(t);
  });

  testWidgets('VM im Cluster: Als VM wiederherstellen (mit Haken), Auf virtio umstellen', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Saal-PC');
    expect(find.textContaining('VM 9003 „saal“ auf pve1, stopped, Platten an sata'), findsOneWidget);
    expect(find.text('danach auf virtio umstellen'), findsOneWidget);
    await t.tap(find.widgetWithText(OutlinedButton, 'Als VM wiederherstellen'));
    await t.pumpAndSettle();
    expect(find.textContaining('Die neueste Sicherung von Saal-PC (VM 9003)'), findsOneWidget);
    expect(find.textContaining('von SATA auf virtio umgestellt'), findsOneWidget);
    await t.tap(imDialog('Wiederherstellen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((r) => r.pfad.endsWith('/wiederherstellen')).koerper, {'umstellen': true});
    expect(find.textContaining('Gestartet: VM 9100 auf pve1, danach Umstellung auf virtio'), findsOneWidget);
    expect(find.text('Wiederherstellung läuft'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(OutlinedButton, 'Auf virtio umstellen'));
    await t.pumpAndSettle();
    expect(find.textContaining('VM 9003 von SATA auf virtio umstellen?'), findsOneWidget);
    await t.tap(imDialog('Umstellen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((r) => r.pfad.endsWith('/umstellen')).koerper, {'vmid': 9003});
    await ende(t);
  });

  testWidgets('Wiederherstellen ohne Haken schickt umstellen: false', (t) async {
    final a = await zeigen(t);
    await zuPcs(t);
    await oeffnen(t, 'Saal-PC');
    await t.tap(find.byType(Checkbox));
    await t.pump();
    await t.tap(find.widgetWithText(OutlinedButton, 'Als VM wiederherstellen'));
    await t.pumpAndSettle();
    await t.tap(imDialog('Wiederherstellen'));
    await t.pumpAndSettle();
    expect(a.anfragen.lastWhere((r) => r.pfad.endsWith('/wiederherstellen')).koerper, {'umstellen': false});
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
    await oeffnen(t, 'Archiv-PC');
    await t.tap(knopf('Sicherung starten'));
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

  Future<void> zuPcsDesktop(WidgetTester t, {Attrappe? a}) async {
    final att = await zeigen(t, a: a, groesse: const Size(1400, 4200));
    expect(find.byType(NavigationRail), findsNothing, reason: 'Desktop: Reiter statt Seitenleiste');
    expect(find.byType(NavigationBar), findsNothing);
    await t.tap(find.descendant(of: find.byType(ReiterLeiste), matching: find.text('PCs')));
    await t.pumpAndSettle();
    zuletzt = att;
  }

  testWidgets('Desktop: Kopf ohne Querlinks, Reiter, Tabelle, Filterleiste, Abbild-Stand', (t) async {
    await zuPcsDesktop(t);
    expect(find.byType(RosenwegKopf), findsOneWidget);
    expect(find.byType(KontoMenue), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Backup-Server'), findsOneWidget); // Reiter
    for (final k in ['Rechner', 'MAC / Adresse', 'Stand', 'Aktion']) {
      expect(find.text(k), findsOneWidget);
    }
    expect(find.byType(FilterLeiste), findsOneWidget);
    expect(find.text('PC hinzufügen'), findsOneWidget);
    expect(find.text('7 von 7'), findsOneWidget);
    expect(find.text('Abbild auf dem Netzstart-Server: aktuell'), findsOneWidget);
    expect(find.byType(StatusSchild), findsWidgets);
    await ende(t);
  });

  testWidgets('Desktop: Suche und „nur vorgemerkte / laufende“ filtern die Tabelle', (t) async {
    await zuPcsDesktop(t);
    await t.enterText(find.byType(TextField).first, 'saal');
    await t.pumpAndSettle();
    expect(find.text('1 von 7'), findsOneWidget);
    expect(find.text('Saal-PC'), findsOneWidget);
    expect(find.text('Büro-PC 1'), findsNothing);
    await t.enterText(find.byType(TextField).first, '');
    await t.pumpAndSettle();
    await t.tap(find.text('nur vorgemerkte / laufende'));
    await t.pumpAndSettle();
    expect(find.text('Büro-PC 1'), findsNothing);
    expect(find.text('Kasse-PC'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Desktop: der eine Knopf in der Zeile, Schrittliste, Technik eingeklappt', (t) async {
    final a = (await (() async {
      await zuPcsDesktop(t);
      return zuletzt!;
    })());
    // Technik ist je PC eingeklappt: Einzelknoepfe nicht sichtbar
    expect(find.text('Sicherung vormerken'), findsNothing);
    final zeile = find.ancestor(of: find.text('Bibliothek-PC'), matching: find.byType(InkWell)).first;
    final start = find.descendant(of: zeile, matching: find.widgetWithText(FilledButton, 'Sicherung starten'));
    expect(start, findsOneWidget);
    await t.tap(start);
    await t.pumpAndSettle();
    await t.tap(imDialog('Sicherung starten'));
    await t.pumpAndSettle();
    expect(posts(a, '/pcs/bibliothek/ablauf'), 1);
    expect(find.text('Sicherung wird vorbereitet und gestartet'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Abbrechen'), findsOneWidget);
    await ende(t);
  });

  testWidgets('Desktop: Technik aufklappen zeigt die Einzelknoepfe; nur der letzte Schritt startet direkt', (t) async {
    await zuPcsDesktop(t);
    final a = zuletzt!;
    await t.tap(find.text('Technik').first);
    await t.pumpAndSettle();
    expect(find.textContaining('Die Einzelschritte, die „Sicherung starten“ sonst selbst'), findsWidgets);
    final archiv = find.ancestor(of: find.text('Archiv-PC'), matching: find.byType(InkWell)).first;
    await t.tap(find.descendant(of: archiv, matching: find.widgetWithText(FilledButton, 'Sicherung starten')));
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
