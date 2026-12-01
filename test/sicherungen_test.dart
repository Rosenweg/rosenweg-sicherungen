// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter_test/flutter_test.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';
import 'package:rosenweg_sicherungen/aktionen.dart';
import 'package:rosenweg_sicherungen/attrappe.dart';
import 'package:rosenweg_sicherungen/sicherungen.dart';
import 'package:rosenweg_sicherungen/texte.dart';

Pc pc(Map<String, dynamic> j) => Pc.aus({'id': 'x', 'hostname': 'Test-PC', ...j});

void main() {
  group('Stand eines PCs (Schritt n von 6)', () {
    test('ohne MAC: Schritt 1', () {
      expect(pcStand(pc({})).art, PcArt.keineMac);
      expect(pcStand(pc({})).art.schritt, 1);
    });
    test('mit MAC, nicht vorgemerkt: Schritt 2', () => expect(pcStand(pc({'mac': 'aa-bb-cc-dd-ee-ff'})).art, PcArt.nichtVorgemerkt));
    test('vorgemerkt: Schritt 3', () => expect(pcStand(pc({'mac': 'aa', 'vorgemerkt': true})).art, PcArt.vorgemerkt));
    test('im Sicherungs-System und wartet: Bereit zum Sichern, Schritt 4', () {
      final s = pcStand(
        pc({
          'mac': 'aa',
          'vorgemerkt': true,
          'live': {
            'erreichbar': true,
            'status': {'zustand': 'wartet'},
          },
        }),
      );
      expect(s.art, PcArt.bereitZumSichern);
      expect(s.art.schritt, 4);
      expect(schrittTitel(s.art), 'Schritt 4 von 6: Bereit zum Sichern');
      expect(standKurz(s.art), 'Bereit zum Sichern');
    });
    test('Lauf offen: Sicherung laeuft, auch wenn der PC gerade nicht antwortet', () {
      final s = pcStand(
        pc({
          'mac': 'aa',
          'lauf': {
            'id': 1,
            'zustand': 'laeuft',
            'status': {'zustand': 'laeuft', 'promille': 250},
          },
          'live': {'erreichbar': false},
        }),
      );
      expect(s.art, PcArt.laeuft);
      expect(s.status?.promille, 250);
    });
    test('Endzustaende: Erfolg, Abweichung, Fehler (Schritt 6)', () {
      for (final (z, a) in [('erfolg', PcArt.erfolg), ('nicht_in_ordnung', PcArt.abweichung), ('fehler', PcArt.fehler)]) {
        final s = pcStand(
          pc({
            'mac': 'aa',
            'live': {
              'erreichbar': true,
              'status': {'zustand': z},
            },
          }),
        );
        expect(s.art, a);
        expect(s.art.schritt, 6);
      }
    });
    test('aktiv = es geschieht etwas (schnell nachfragen)', () {
      expect(PcArt.keineMac.aktiv, isFalse);
      expect(PcArt.nichtVorgemerkt.aktiv, isFalse);
      for (final a in [PcArt.vorgemerkt, PcArt.bereitZumSichern, PcArt.laeuft, PcArt.erfolg]) {
        expect(a.aktiv, isTrue);
      }
    });
  });

  group('Knoepfe', () {
    final bereit = pc({
      'mac': 'aa',
      'vorgemerkt': true,
      'live': {
        'erreichbar': true,
        'status': {'zustand': 'wartet'},
      },
    });
    final erfolg = pc({
      'mac': 'aa',
      'live': {
        'erreichbar': true,
        'status': {'zustand': 'erfolg'},
      },
    });
    const alles = Einrichtung.leer();
    final ohneSichern = Einrichtung.aus({
      'sichern': ['PC_TOKEN'],
    });

    List<PcAktion> a(Pc p, Einrichtung e) => [for (final k in knoepfeFuer(p, e)) k.aktion];

    test('Bereit zum Sichern: Startknopf ist der Hauptknopf', () {
      final k = knoepfeFuer(bereit, alles);
      expect(k.first.aktion, PcAktion.starten);
      expect(k.first.haupt, isTrue);
      expect(a(bereit, alles), contains(PcAktion.vormerkungEntfernen));
    });
    test('Ohne Einrichtung gibt es keinen Startknopf', () => expect(a(bereit, ohneSichern), isNot(contains(PcAktion.starten))));
    test('Erfolg: neu starten und ausschalten', () => expect(a(erfolg, alles), [PcAktion.neustarten, PcAktion.ausschalten]));
    test(
      'Laeuft: keine Knoepfe',
      () => expect(
        knoepfeFuer(
          pc({
            'mac': 'aa',
            'lauf': {'id': 1, 'zustand': 'laeuft'},
          }),
          alles,
        ),
        isEmpty,
      ),
    );
    test('Vorgemerkt mit Agent: vom Netz starten; laeuft der Befehl, ist der Knopf aus', () {
      final frei = pc({
        'mac': 'aa',
        'vorgemerkt': true,
        'agent': {'kann_netzstart': true},
      });
      expect(knoepfeFuer(frei, alles).first.aktion, PcAktion.netzstart);
      final unterwegs = pc({
        'mac': 'aa',
        'vorgemerkt': true,
        'agent': {
          'kann_netzstart': true,
          'netzstart': {
            'angelegt_am': DateTime.now().toUtc().toIso8601String(),
            'gueltig_bis': DateTime.now().add(const Duration(minutes: 5)).toUtc().toIso8601String(),
          },
        },
      });
      final k = knoepfeFuer(unterwegs, alles).first;
      expect(k.aktion, PcAktion.netzstartUnterwegs);
      expect(k.aktiv, isFalse);
    });
    test('Vorgemerkt ohne Agent: kein Netzstart-Knopf, aber Anleitung', () {
      final p = pc({'mac': 'aa', 'vorgemerkt': true});
      expect(a(p, alles), isNot(contains(PcAktion.netzstart)));
      expect(schrittErklaerung(p, PcArt.vorgemerkt), contains('F12'));
    });
    test('Ohne Vormerken-Einrichtung gibt es keinen Vormerken-Knopf', () {
      final p = pc({'mac': 'aa'});
      expect(a(p, alles), contains(PcAktion.vormerken));
      expect(
        a(
          p,
          Einrichtung.aus({
            'vormerken': ['X'],
          }),
        ),
        isNot(contains(PcAktion.vormerken)),
      );
    });
  });

  group('Texte', () {
    test('Fortschritt und Rest', () {
      final s = LiveStatus.aus({
        'zustand': 'laeuft',
        'promille': 372,
        'rest_s': 7500,
        'schritt': {'nr': 2, 'zahl': 4, 'name': 'Platte sda sichern'},
      });
      expect(fortschrittText(s), '37,2 % · noch etwa 2 h 5 Min.');
      expect(laufSchritt(s), 'Schritt 2/4: Platte sda sichern');
      expect(s.anteil, closeTo(0.372, 1e-9));
    });
    test('Groessen, Alter, Dauer', () {
      expect(groessenText(null), '–');
      expect(groessenText(1536), '1,5 KB');
      expect(groessenText(214000000000), '199 GB');
      expect(alterText(0.5), 'vor 30 Min.');
      expect(alterText(5), 'vor 5 h');
      expect(alterText(96), 'vor 4 Tagen');
      expect(dauerText(2400), '40 Min.');
    });
    test('Netzstart in Worten', () {
      final jetzt = DateTime.now();
      Pc mit(Map<String, dynamic> n) => pc({
        'agent': {
          'kann_netzstart': true,
          'netzstart': {
            'angelegt_am': jetzt.toUtc().toIso8601String(),
            'gueltig_bis': jetzt.add(const Duration(minutes: 10)).toUtc().toIso8601String(),
            ...n,
          },
        },
      });
      expect(netzstartText(mit({'ergebnis': 'ok'}), jetzt), contains('Netzstart gesetzt'));
      expect(netzstartText(mit({'ergebnis': 'fehler', 'text': 'kein Strom'}), jetzt), contains('kein Strom'));
      expect(netzstartText(mit({'abgeholt_am': jetzt.toUtc().toIso8601String()}), jetzt), contains('startet gleich neu'));
      expect(netzstartText(mit({}), jetzt), contains('Befehl gesendet'));
      expect(netzstartText(mit({'ergebnis': 'verfallen'}), jetzt), contains('nicht abgeholt'));
      expect(netzstartText(pc({}), jetzt), isEmpty);
    });
    test('Automatischer Start: Hinweis und Fehlergrund', () {
      expect(autoText(pc({'mac': 'aa', 'vorgemerkt': true, 'auto_sichern': true}), PcArt.vorgemerkt), contains('von selbst'));
      expect(
        autoText(pc({'mac': 'aa', 'vorgemerkt': true, 'auto_sichern': true}), PcArt.bereitZumSichern),
        'Die Sicherung startet gleich von selbst.',
      );
      expect(
        autoText(
          pc({'mac': 'aa', 'vorgemerkt': true, 'auto_sichern': true, 'auto_versuch_am': '2026-12-01T10:00:00Z'}),
          PcArt.bereitZumSichern,
        ),
        isNull,
      );
      final f = autoText(
        pc({'mac': 'aa', 'vorgemerkt': true, 'auto_sichern': true, 'auto_fehler': 'Keine freie VM-Nummer.'}),
        PcArt.bereitZumSichern,
      );
      expect(f, contains('Keine freie VM-Nummer.'));
      expect(f, contains('Sicherung starten'));
    });
  });

  group('Fehlertexte', () {
    String t(int status, String text) => sicherungenFehlerText(ApiFehler(status, text));
    test('Technik wird zu Saetzen', () {
      expect(t(503, 'Sichern ist noch nicht eingerichtet: PC_TOKEN, SSH_SCHLUESSEL'), isNot(contains('PC_TOKEN')));
      expect(t(503, 'Sichern ist noch nicht eingerichtet: PC_TOKEN'), contains('Technik'));
      expect(
        t(502, 'PBS nicht lesbar: connect ECONNREFUSED 100.64.2.23:8007'),
        'Der Backup-Server antwortet gerade nicht. Bitte in ein paar Minuten noch einmal nachsehen.',
      );
      expect(t(409, 'Das Sicherungs-System antwortet nicht (Zeitüberschreitung)'), contains('vom Netz starten'));
      expect(t(502, 'sichern hat nicht gestartet: Exit 3'), isNot(contains('Exit')));
      expect(t(503, 'Der Wartungsschlüssel fehlt auf dem Server – das kann die Technik einrichten'), contains('Neu starten'));
    });
    test('Verstaendliche Saetze der API bleiben', () {
      expect(t(409, 'Für diesen PC läuft schon eine Sicherung'), 'Für diesen PC läuft schon eine Sicherung');
      expect(t(409, 'Diese VM-Nummer gehört schon einem anderen PC'), contains('VM-Nummer'));
    });
  });

  group('Abbild, Vorbereitung, Wiederherstellen und Umstellen', () {
    test('Stand des Abbilds und Einrichtung werden gelesen', () async {
      final l = await SicherungenApi(RosenwegApi(Attrappe(abbildVeraltet: true, umstellenFehlt: ['PVE_KNOTEN_ADRESSEN']))).pcs();
      expect(l.abbild!.veraltet, isTrue);
      expect(l.abbild!.kurz, 'aaaaaaa1');
      expect(l.abbild!.sollTitel, 'Sicherung: SATA zuerst');
      expect(abbildText(l.abbild!), contains('Stand aaaaaaa1'));
      expect(l.einrichtung.kannUmstellen, isFalse);
      expect(l.einrichtung.kannWiederherstellen, isTrue);
      final ok = await SicherungenApi(RosenwegApi(Attrappe())).pcs();
      expect(ok.abbild!.veraltet, isFalse);
      expect(ok.abbild!.stufe, 'ok');
    });

    test('Vorbereitung: Zustaende und Texte', () {
      final v = Vorbereitung.aus({
        'zustand': 'warnung',
        'hinweise': ['Secure Boot ist an'],
        'ergebnis': {'secure_boot': 'an', 'bitlocker': 'an', 'treiber': 'ok', 'gastagent': 'fehlt'},
      });
      expect(v.fertig, isTrue);
      expect(v.secureBootAn, isTrue);
      expect(vorbereitungTitel(v), 'Vorbereitet, mit Hinweisen');
      expect(vorbereitungDetail(v), contains('Secure Boot AN'));
      expect(vorbereitungDetail(v), contains('Gast-Agent fehlt'));
      expect(const Vorbereitung.offen().fertig, isFalse);
      expect(pc({}).vorbereitung.zustand, 'offen');
      expect(Vorbereitung.aus({'zustand': 'wartet'}).wartet, isTrue);
    });

    test('Knoepfe: vorbereiten vor dem Netzstart, wiederherstellen und umstellen nach Lage', () {
      final e = Einrichtung.aus({});
      List<PcAktion> a(Pc p, [Einrichtung? x]) => [for (final k in knoepfeFuer(p, x ?? e)) k.aktion];
      final kasse = pc({
        'mac': 'aa',
        'vorgemerkt': true,
        'agent': {'kann_netzstart': true, 'kann_vorbereiten': true},
      });
      expect(a(kasse), containsAllInOrder([PcAktion.netzstart, PcAktion.vorbereiten]));
      // ohne Agent kein Vorbereiten
      expect(a(pc({'mac': 'aa', 'vorgemerkt': true})), isNot(contains(PcAktion.vorbereiten)));
      // laeuft die Sicherung, gibt es gar nichts
      expect(
        a(
          pc({
            'mac': 'aa',
            'lauf': {'id': 1, 'zustand': 'laeuft'},
            'vmid': 9001,
            'agent': {'kann_vorbereiten': true},
          }),
        ),
        isEmpty,
      );
      // Wiederherstellen: nur mit Sicherung (VM-Nummer), Umstellen: nur bei SATA
      final saal = pc({
        'mac': 'aa',
        'vmid': 9003,
        'vm': {'vmid': 9004, 'bus': 'sata'},
      });
      expect(a(saal), containsAll([PcAktion.wiederherstellen, PcAktion.umstellen]));
      expect(
        a(
          pc({
            'mac': 'aa',
            'vmid': 9003,
            'vm': {'vmid': 9004, 'bus': 'scsi'},
          }),
        ),
        isNot(contains(PcAktion.umstellen)),
      );
      expect(a(pc({'mac': 'aa'})), isNot(contains(PcAktion.wiederherstellen)));
      // laeuft ein Auftrag, kein zweiter
      final job = pc({
        'mac': 'aa',
        'vmid': 9003,
        'vm': {'vmid': 9004, 'bus': 'sata'},
        'job': {'art': 'wiederherstellen', 'zustand': 'laeuft', 'vmid': 9004},
      });
      expect(a(job), isNot(contains(PcAktion.wiederherstellen)));
      expect(a(job), isNot(contains(PcAktion.umstellen)));
      expect(job.jobLaeuft, isTrue);
      // nicht eingerichtet: Knoepfe fehlen
      expect(
        a(
          saal,
          Einrichtung.aus({
            'wiederherstellen': ['X'],
            'umstellen': ['Y'],
          }),
        ),
        isNot(contains(PcAktion.wiederherstellen)),
      );
      expect(
        a(
          saal,
          Einrichtung.aus({
            'umstellen': ['Y'],
          }),
        ),
        isNot(contains(PcAktion.umstellen)),
      );
    });

    test('VM-Zeilen: VM, laufender Auftrag, Ergebnis mit Hinweisen', () {
      final p = pc({
        'vmid': 9001,
        'vm': {'vmid': 9002, 'name': 'r9', 'knoten': 'pve1', 'status': 'running', 'bus': 'scsi', 'machine': 'pc-q35-11.1', 'netz': 'vmbr0'},
        'job': {
          'art': 'wiederherstellen',
          'zustand': 'erfolg',
          'text': 'Wiederhergestellt und auf virtio umgestellt.',
          'hinweise': ['machine war pc-i440fx-11.1, jetzt pc-q35-11.1'],
          'beendet_am': '2026-12-01T10:00:00Z',
        },
      });
      final z = vmZeilen(p);
      expect(z.first, 'VM 9002 „r9“ auf pve1, running, Platten an scsi, Netz vmbr0, pc-q35-11.1');
      expect(z.join('\n'), contains('Wiederherstellung ('));
      expect(z.join('\n'), contains('· machine war pc-i440fx-11.1'));
      expect(vmZeilen(pc({})), isEmpty);
      expect(vmZeilen(pc({'vmid': 9001})), ['Noch keine VM im Cluster.']);
    });

    test('Wiederherstellen und Umstellen: Aufrufe der API', () async {
      final att = Attrappe();
      final api = SicherungenApi(RosenwegApi(att));
      final r = await api.wiederherstellen('saal', umstellen: false);
      expect(att.anfragen.last.pfad, '/api/sicherungen/pcs/saal/wiederherstellen');
      expect(att.anfragen.last.koerper, {'umstellen': false});
      expect(r.vmid, 9005);
      expect(r.knoten, 'pve1');
      await api.umstellen('saal', vmid: 9004);
      expect(att.anfragen.last.koerper, {'vmid': 9004});
      await api.vorbereiten('kasse');
      expect(att.anfragen.last.pfad, '/api/stations/v2/admin/kasse/befehle');
      expect(att.anfragen.last.koerper, {'art': 'sicherung_vorbereiten', 'parameter': <String, dynamic>{}});
      expect((await api.pcs()).pcs.firstWhere((p) => p.id == 'kasse').vorbereitung.fertig, isTrue);
      // mit der Karte: erst nach E-Mail-Bestaetigung
      final k = SicherungenApi(RosenwegApi(Attrappe(karte: true)));
      await expectLater(k.wiederherstellen('saal', umstellen: true), throwsA(isA<BestaetigungPerEmail>()));
      await expectLater(k.umstellen('saal'), throwsA(isA<BestaetigungPerEmail>()));
    });

    test('Fehlertexte: nicht eingerichtet', () {
      expect(
        sicherungenFehlerText(ApiFehler(503, 'Wiederherstellen ist noch nicht eingerichtet: PVE_API_TOKEN')),
        isNot(contains('PVE_API_TOKEN')),
      );
      expect(sicherungenFehlerText(ApiFehler(503, 'Umstellen auf virtio ist noch nicht eingerichtet: Schlüssel x')), contains('Technik'));
    });
  });

  group('API gegen die Attrappe', () {
    late Attrappe att;
    late SicherungenApi api;
    setUp(() {
      att = Attrappe();
      api = SicherungenApi(RosenwegApi(att));
    });

    test('PC-Liste mit allen Staenden', () async {
      final l = await api.pcs();
      final arten = {for (final p in l.pcs) p.id: pcStand(p).art};
      expect(arten['buero-1'], PcArt.nichtVorgemerkt);
      expect(arten['werkstatt'], PcArt.keineMac);
      expect(arten['kasse'], PcArt.vorgemerkt);
      expect(arten['archiv'], PcArt.bereitZumSichern);
      expect(arten['empfang'], PcArt.laeuft);
      expect(arten['saal'], PcArt.erfolg);
      expect(l.ns, 'Rosenweg9/pc');
    });

    test('Vormerken schickt „danach automatisch sichern“', () async {
      await api.vormerken('buero-1', auto: false);
      final r = att.anfragen.last;
      expect(r.pfad, '/api/sicherungen/pcs/buero-1/vormerkung');
      expect(r.koerper, {'auto': false});
      expect((await api.pcs()).pcs.firstWhere((p) => p.id == 'buero-1').vorgemerkt, isTrue);
    });

    test('Starten, danach laeuft der PC und die Vormerkung ist weg', () async {
      final e = await api.starten('archiv');
      expect(e.vmid, 9010);
      expect(e.vormerkungAusgetragen, isTrue);
      final p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'archiv');
      expect(pcStand(p).art, PcArt.laeuft);
      expect(p.vorgemerkt, isFalse);
    });

    test('Starten ohne Sicherungs-System: ganzer Satz statt Technik', () async {
      await expectLater(api.starten('kasse'), throwsA(isA<ApiFehler>()));
      try {
        await api.starten('kasse');
      } catch (e) {
        expect(sicherungenFehlerText(e), contains('Netz starten'));
      }
    });

    test('Neu starten und ausschalten nach Erfolg', () async {
      await api.neustarten('saal');
      expect(att.anfragen.last.pfad, endsWith('/pcs/saal/neustart'));
      await api.ausschalten('saal');
      expect(att.anfragen.last.pfad, endsWith('/pcs/saal/ausschalten'));
    });

    test('Mit der Karte warten Neustart, Ausschalten und Loeschen auf die E-Mail (202)', () async {
      final k = SicherungenApi(RosenwegApi(Attrappe(karte: true)));
      await expectLater(k.neustarten('saal'), throwsA(isA<BestaetigungPerEmail>()));
      await expectLater(k.ausschalten('saal'), throwsA(isA<BestaetigungPerEmail>()));
      await expectLater(k.pcLoeschen('werkstatt'), throwsA(isA<BestaetigungPerEmail>()));
    });

    test('PC anlegen, aendern, loeschen', () async {
      await api.pcAnlegen(name: 'Neuer PC', mac: 'aa:bb:cc:dd:ee:01', adresse: '', vmid: '');
      var l = await api.pcs();
      expect(l.pcs.any((p) => p.hostname == 'Neuer PC' && p.eigen), isTrue);
      await api.pcAendern('neuer-pc', mac: 'aa:bb:cc:dd:ee:02', adresse: '10.0.0.99', name: 'Neuer PC 2', vmid: '9050');
      final put = att.anfragen.last;
      expect(put.methode, 'PUT');
      expect(put.koerper, {'mac': 'aa:bb:cc:dd:ee:02', 'adresse': '10.0.0.99', 'name': 'Neuer PC 2', 'vmid': '9050'});
      await api.pcLoeschen('neuer-pc');
      l = await api.pcs();
      expect(l.pcs.any((p) => p.id == 'neuer-pc'), isFalse);
    });

    test('Loeschen einer Station und eines vorgemerkten PCs wird abgelehnt', () async {
      await expectLater(api.pcLoeschen('buero-1'), throwsA(isA<ApiFehler>().having((e) => e.text, 'text', contains('Stationen'))));
    });

    test('Netzstart geht ueber die Befehle der Stationen', () async {
      await api.netzstart('kasse');
      final r = att.anfragen.last;
      expect(r.pfad, '/api/stations/v2/admin/kasse/befehle');
      expect((r.koerper as Map)['art'], 'netzstart_einmal');
      final p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'kasse');
      expect(netzstartText(p, DateTime.now()), contains('Befehl gesendet'));
    });

    test('Backup-Server: Gruppen, Warnungen, Belegung', () async {
      final p = await api.pbs();
      expect(p.eingerichtet, isTrue);
      expect(p.warnungen, 1);
      expect(p.gruppenZahl, 3);
      expect(p.belegtProzent, 40);
      expect(p.eintraege.where((e) => e.gruppe.warnung != null), hasLength(1));
      expect(p.ohneSicherung.single.text, 'VM 140 test');
    });

    test('Backup-Server nicht angebunden: Hinweis, keine Gruppen', () async {
      final p = await SicherungenApi(RosenwegApi(Attrappe(pbsFehlt: ['PBS_AUDIT_TOKEN']))).pbs();
      expect(p.eingerichtet, isFalse);
      expect(p.fehlt, ['PBS_AUDIT_TOKEN']);
    });

    test('Fehlende Einrichtung kommt als Hinweis mit Folge und Verantwortlichem', () async {
      final l = await SicherungenApi(RosenwegApi(Attrappe(sichernFehlt: ['PC_TOKEN']))).pcs();
      expect(l.einrichtung.kannSichern, isFalse);
      expect(l.hinweise.single.folge, contains('Sicherung starten'));
      expect(l.hinweise.single.wer, contains('Administrator'));
    });
  });
}
