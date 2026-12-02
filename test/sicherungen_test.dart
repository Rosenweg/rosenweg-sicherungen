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
    List<PcAktion> technik(Pc p, Einrichtung e) => [for (final k in technikKnoepfeFuer(p, e)) k.aktion];

    test('Bereit zum Sichern: nur der letzte Schritt ist der Hauptknopf, Vormerkung entfernen unter Technik', () {
      final k = knoepfeFuer(bereit, alles);
      expect(k.first.aktion, PcAktion.starten);
      expect(k.first.haupt, isTrue);
      expect(a(bereit, alles), isNot(contains(PcAktion.vormerkungEntfernen)));
      expect(technik(bereit, alles), contains(PcAktion.vormerkungEntfernen));
    });
    test('Ohne Einrichtung gibt es keinen Startknopf', () => expect(a(bereit, ohneSichern), isNot(contains(PcAktion.starten))));
    test('Erfolg: neu starten und ausschalten', () => expect(a(erfolg, alles), [PcAktion.neustarten, PcAktion.ausschalten]));
    test('Fehler und Abweichung: erneut starten (nur der letzte Schritt)', () {
      final f = pc({
        'mac': 'aa',
        'live': {
          'erreichbar': true,
          'status': {'zustand': 'fehler'},
        },
      });
      expect(knoepfeFuer(f, alles).first.aktion, PcAktion.erneutStarten);
    });
    test(
      'Laeuft: keine Knoepfe, keine Technik',
      () {
        final l = pc({
          'mac': 'aa',
          'lauf': {'id': 1, 'zustand': 'laeuft'},
        });
        expect(knoepfeFuer(l, alles), isEmpty);
        expect(technikKnoepfeFuer(l, alles), isEmpty);
      },
    );
    test('Nicht vorgemerkt: der eine Knopf „Sicherung starten“ (Ablauf) ist der Hauptknopf', () {
      final p = pc({'mac': 'aa', 'ip': '10.0.0.1'});
      final k = knoepfeFuer(p, alles);
      expect(k.first.aktion, PcAktion.ablaufStarten);
      expect(k.first.text, 'Sicherung starten');
      expect(k.first.haupt, isTrue);
      expect(a(p, alles), contains(PcAktion.bearbeiten));
    });
    test('Ohne MAC: auch der eine Knopf (die API sucht die MAC selbst), dazu „MAC-Adresse eintragen“', () {
      expect(a(pc({}), alles), [PcAktion.ablaufStarten, PcAktion.macEintragen, PcAktion.bearbeiten]);
    });
    test('Der eine Knopf braucht Vormerken und Sichern', () {
      final p = pc({'mac': 'aa'});
      expect(a(p, ohneSichern), isNot(contains(PcAktion.ablaufStarten)));
      expect(
        a(
          p,
          Einrichtung.aus({
            'vormerken': ['X'],
          }),
        ),
        isNot(contains(PcAktion.ablaufStarten)),
      );
    });
    test('Ablauf laeuft: kein Startknopf mehr, nur „Eintrag bearbeiten“; Technik ist weg', () {
      final p = pc({
        'mac': 'aa',
        'ablauf': {'id': 1, 'schritt': 'vorbereiten', 'zustand': 'laeuft'},
      });
      expect(a(p, alles), [PcAktion.bearbeiten]);
      expect(technikKnoepfeFuer(p, alles), isEmpty);
    });
    test('Technik: Einzelknoepfe je nach Stand', () {
      final nicht = pc({'mac': 'aa', 'ip': '10.0.0.1'});
      expect(technik(nicht, alles), [PcAktion.vormerken, PcAktion.starten]);
      final vorgemerkt = pc({
        'mac': 'aa',
        'ip': '10.0.0.1',
        'vorgemerkt': true,
        'agent': {'kann_netzstart': true},
      });
      expect(technik(vorgemerkt, alles), [PcAktion.netzstart, PcAktion.nachsehen, PcAktion.starten, PcAktion.vormerkungEntfernen]);
      // ohne Adresse kein „Nur Sicherung starten“
      expect(technik(pc({'mac': 'aa'}), alles), [PcAktion.vormerken]);
    });
    test('Vorbereitung unter Technik nur mit Agent und im Stand 2/3', () {
      expect(
        zeigtVorbereitung(
          pc({
            'mac': 'aa',
            'agent': {'kann_vorbereiten': true},
          }),
        ),
        isTrue,
      );
      expect(zeigtVorbereitung(pc({'mac': 'aa'})), isFalse);
      expect(
        zeigtVorbereitung(
          pc({
            'mac': 'aa',
            'agent': {'kann_vorbereiten': true},
            'ablauf': {'zustand': 'laeuft', 'schritt': 'vorbereiten'},
          }),
        ),
        isFalse,
      );
    });
    test('Vorgemerkt mit Agent: vom Netz starten (Technik); laeuft der Befehl, ist der Knopf aus', () {
      final frei = pc({
        'mac': 'aa',
        'vorgemerkt': true,
        'agent': {'kann_netzstart': true},
      });
      expect(technikKnoepfeFuer(frei, alles).first.aktion, PcAktion.netzstart);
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
      final k = technikKnoepfeFuer(unterwegs, alles).first;
      expect(k.aktion, PcAktion.netzstartUnterwegs);
      expect(k.aktiv, isFalse);
    });
    test('Vorgemerkt ohne Agent: kein Netzstart-Knopf, aber Anleitung', () {
      final p = pc({'mac': 'aa', 'vorgemerkt': true});
      expect(technik(p, alles), isNot(contains(PcAktion.netzstart)));
      expect(schrittErklaerung(p, PcArt.vorgemerkt), contains('F12'));
    });
    test('Ohne Vormerken-Einrichtung gibt es keinen Vormerken-Knopf', () {
      final p = pc({'mac': 'aa'});
      expect(technik(p, alles), contains(PcAktion.vormerken));
      expect(
        technik(
          p,
          Einrichtung.aus({
            'vormerken': ['X'],
          }),
        ),
        isNot(contains(PcAktion.vormerken)),
      );
    });
    test('VM: Wiederherstellen mit VM-Nummer, Umstellen nur bei SATA', () {
      expect(vmKnoepfeFuer(pc({'vmid': 9003})).wiederherstellen, isTrue);
      expect(vmKnoepfeFuer(pc({})).wiederherstellen, isFalse);
      expect(
        vmKnoepfeFuer(
          pc({
            'vm': {'vmid': 9003, 'bus': 'sata'},
          }),
        ).umstellen,
        isTrue,
      );
      expect(
        vmKnoepfeFuer(
          pc({
            'vm': {'vmid': 9003, 'bus': 'scsi'},
          }),
        ).umstellen,
        isFalse,
      );
    });
  });

  group('Ablauf und Abbild (Modell)', () {
    test('ablauf aus GET /pcs: Schritte, Meldung, Hinweise, Abbrechen nur bis „starten“', () {
      final p = pc({
        'ablauf': {
          'id': 4,
          'schritt': 'warten',
          'zustand': 'laeuft',
          'meldung': 'Bitte jetzt den PC von Hand vom Netz starten',
          'hinweise': ['BIOS-Modus'],
          'manuell': true,
          'mit_agent': false,
          'von': 'Anna',
          'schritte': [
            {'name': 'vormerken', 'titel': 'Sicherung vormerken', 'zustand': 'fertig'},
            {'name': 'netzstart', 'titel': 'PC vom Netz starten', 'zustand': 'uebersprungen'},
            {'name': 'warten', 'titel': 'Warten', 'zustand': 'laeuft'},
          ],
        },
      });
      final a = p.ablauf!;
      expect(p.ablaufLaeuft, isTrue);
      expect(p.imGang, isTrue);
      expect(a.schritte.map((s) => s.zustand), ['fertig', 'uebersprungen', 'laeuft']);
      expect(a.hinweise, ['BIOS-Modus']);
      expect(a.manuell, isTrue);
      expect(a.kannAbbrechen, isTrue);
      expect(PcAblauf.aus({'schritt': 'starten', 'zustand': 'laeuft'}).kannAbbrechen, isFalse);
      expect(PcAblauf.aus({'schritt': 'warten', 'zustand': 'fehler'}).kannAbbrechen, isFalse);
      expect(ablaufTitel('fehler'), 'Das hat nicht geklappt');
    });
    test('Ohne ablauf: nichts im Gang; Vorbereitung „wartet“ und laufender Auftrag zaehlen', () {
      expect(pc({}).imGang, isFalse);
      expect(
        pc({
          'agent': {
            'vorbereitung': {'zustand': 'wartet'},
          },
        }).imGang,
        isTrue,
      );
      expect(
        pc({
          'job': {'art': 'umstellen', 'zustand': 'laeuft'},
        }).imGang,
        isTrue,
      );
    });
    test('Abbild: Stand, Bewertung, Abbild im PC', () {
      final l = PcListe.aus({
        'pcs': [
          {
            'id': 'x',
            'hostname': 'X',
            'live_abbild': {'stufe': 'warnung', 'veraltet': true, 'text': 'alt'},
            'live': {
              'erreichbar': true,
              'status': {
                'zustand': 'wartet',
                'abbild': {'sicherung_commit': '0123456789abcdef', 'bau': '2026-12-01T10:00:00Z'},
              },
            },
          },
        ],
        'abbild': {
          'version': {'commit': 'aaaaaaaaaaaa', 'bau': '2026-12-01T10:00:00Z'},
          'soll': {'sha': 'bbbbbbbbbbbb', 'titel': 'Neu'},
          'bewertung': {'stufe': 'warnung', 'veraltet': true, 'text': 'Das Abbild ist älter.'},
        },
      });
      expect(l.abbild!.bewertung.veraltet, isTrue);
      expect(l.abbild!.version!.kurz, 'aaaaaaaa');
      expect(l.abbild!.sollKurz, 'bbbbbbbb');
      final p = l.pcs.single;
      expect(p.liveAbbild!.veraltet, isTrue);
      expect(p.live!.status!.abbild!.kurz, '01234567');
      expect(abbildKurzText(null), contains('älteres Abbild'));
      expect(abbildKurzText(p.live!.status!.abbild), startsWith('Stand 01234567, gebaut '));
    });
    test('Vorbereitung und VM in Worten', () {
      final p = pc({
        'agent': {
          'kann_vorbereiten': true,
          'vorbereitung': {
            'zustand': 'warnung',
            'ergebnis': {'secure_boot': 'aus', 'bitlocker': 'aus', 'treiber': 'ok', 'gastagent': 'fehlt'},
          },
        },
        'vm': {'vmid': 9003, 'name': 'saal', 'knoten': 'pve1', 'status': 'stopped', 'bus': 'sata', 'netz': 'vmbr0', 'machine': 'pc-q35-11.1'},
      });
      expect(vorbereitungTitel(p.agent!.vorbereitung!.zustand), 'vorbereitet, mit Hinweisen');
      expect(vorbereitungErgebnisText(p.agent!.vorbereitung!.ergebnis), 'Secure Boot aus · BitLocker aus · Treiber ok · Gast-Agent fehlt');
      expect(vmText(p.vm!), 'VM 9003 „saal“ auf pve1, stopped, Platten an sata, Netz vmbr0, pc-q35-11.1');
    });
    test('Einrichtung: Ablauf braucht Vormerken und Sichern; Wiederherstellen und Umstellen getrennt', () {
      expect(const Einrichtung.leer().kannAblauf, isTrue);
      final e = Einrichtung.aus({
        'wiederherstellen': ['PVE_API_TOKEN'],
        'umstellen': ['Schlüssel'],
      });
      expect(e.kannAblauf, isTrue);
      expect(e.kannWiederherstellen, isFalse);
      expect(e.kannUmstellen, isFalse);
      expect(
        Einrichtung.aus({
          'sichern': ['X'],
        }).kannAblauf,
        isFalse,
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

    test('Ein-Knopf-Ablauf: POST …/ablauf, Schritte laufen weiter, am Ende laeuft die Sicherung', () async {
      await api.ablaufStarten('bibliothek');
      expect(att.anfragen.last.methode, 'POST');
      expect(att.anfragen.last.pfad, '/api/sicherungen/pcs/bibliothek/ablauf');
      var p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'bibliothek');
      expect(p.ablauf!.laeuft, isTrue);
      expect(p.ablauf!.mitAgent, isTrue);
      expect(p.ablauf!.schritte, hasLength(6));
      var weiter = 0;
      while (p.ablaufLaeuft && weiter++ < 10) {
        p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'bibliothek');
      }
      expect(p.ablauf!.zustand, 'fertig');
      expect(p.ablauf!.lauf, 9);
      expect(pcStand(p).art, PcArt.laeuft);
    });

    test('Ein-Knopf-Ablauf ohne Agent: Netzstart von Hand (manuell), Schritt „netzstart“ entfaellt', () async {
      await api.ablaufStarten('buero-1');
      final p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'buero-1');
      expect(p.ablauf!.manuell, isTrue);
      expect(p.ablauf!.schritte.map((s) => s.zustand).take(2), ['uebersprungen', 'uebersprungen']);
      expect(p.ablauf!.schritte.firstWhere((s) => s.name == 'netzstart').zustand, 'uebersprungen');
    });

    test('Ablauf abbrechen: DELETE …/ablauf, Vormerkung zurueck; zweiter Start und fehlende MAC werden abgelehnt', () async {
      await api.ablaufStarten('buero-1');
      await expectLater(api.ablaufStarten('buero-1'), throwsA(isA<ApiFehler>().having((e) => e.status, 'status', 409)));
      await expectLater(api.ablaufStarten('werkstatt'), throwsA(isA<ApiFehler>().having((e) => e.text, 'text', contains('MAC'))));
      await api.ablaufAbbrechen('buero-1');
      expect(att.anfragen.last.methode, 'DELETE');
      expect(att.anfragen.last.pfad, '/api/sicherungen/pcs/buero-1/ablauf');
      final p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'buero-1');
      expect(p.ablauf!.zustand, 'abgebrochen');
      expect(p.vorgemerkt, isFalse);
    });

    test('Ablauf abbrechen ohne Ablauf: 404 mit Klartext', () async {
      await expectLater(api.ablaufAbbrechen('buero-1'), throwsA(isA<ApiFehler>().having((e) => e.status, 'status', 404)));
    });

    test('Mit der Karte wartet der Ablauf auf die E-Mail (202)', () async {
      final k = SicherungenApi(RosenwegApi(Attrappe(karte: true)));
      await expectLater(k.ablaufStarten('buero-1'), throwsA(isA<BestaetigungPerEmail>()));
      await expectLater(k.wiederherstellen('saal', umstellen: true), throwsA(isA<BestaetigungPerEmail>()));
      await expectLater(k.umstellen('saal'), throwsA(isA<BestaetigungPerEmail>()));
    });

    test('Vorbereiten ist der Agent-Befehl sicherung_vorbereiten; das Ergebnis erscheint beim PC', () async {
      await api.vorbereiten('bibliothek');
      final r = att.anfragen.last;
      expect(r.pfad, '/api/stations/v2/admin/bibliothek/befehle');
      expect((r.koerper as Map)['art'], 'sicherung_vorbereiten');
      var p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'bibliothek');
      expect(p.agent!.kannVorbereiten, isTrue);
      expect(p.agent!.vorbereitung!.zustand, 'wartet');
      expect(p.vorbereitungWartet, isTrue);
      p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'bibliothek');
      expect(p.agent!.vorbereitung!.zustand, 'ok');
      expect(p.agent!.vorbereitung!.ergebnis!.secureBoot, 'aus');
    });

    test('Als VM wiederherstellen schickt „umstellen“; Auf virtio umstellen schickt die VM-Nummer', () async {
      final w = await api.wiederherstellen('saal', umstellen: false);
      expect(att.anfragen.last.pfad, '/api/sicherungen/pcs/saal/wiederherstellen');
      expect(att.anfragen.last.koerper, {'umstellen': false});
      expect(w.vmid, 9100);
      var p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'saal');
      expect(p.job!.laeuft, isTrue);
      expect(p.job!.artText, 'Wiederherstellung');
      final u = await api.umstellen('saal', vmid: 9003);
      expect(att.anfragen.last.koerper, {'vmid': 9003});
      expect(u.knoten, 'pve1');
      p = (await api.pcs()).pcs.firstWhere((p) => p.id == 'saal');
      expect(p.job!.art, 'umstellen');
      expect(p.vm!.bus, 'sata');
    });

    test('Wiederherstellen ohne Einrichtung: ganzer Satz der API', () async {
      final k = SicherungenApi(RosenwegApi(Attrappe(wiederherstellenFehlt: ['PVE_API_TOKEN'])));
      await expectLater(k.wiederherstellen('saal', umstellen: true), throwsA(isA<ApiFehler>().having((e) => e.status, 'status', 503)));
      expect((await k.pcs()).einrichtung.kannWiederherstellen, isFalse);
    });

    test('Abbild-Stand kommt mit der Liste', () async {
      final l = await api.pcs();
      expect(l.abbild!.bewertung.stufe, 'ok');
      final v = await SicherungenApi(RosenwegApi(Attrappe(abbildVeraltet: true))).pcs();
      expect(v.abbild!.bewertung.veraltet, isTrue);
    });
  });
}
