// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Antwortet wie die Haupt-API (/api/sicherungen/…), mit erfundenen Daten
/// (keine echten PCs). Fuer Tests, Bildschirmfotos und Entwicklung ohne Server
/// (--dart-define=RW_ATTRAPPE=1).
class Attrappe implements Transport {
  Attrappe({
    this.gruppen = const ['technik'],
    this.karte = false,
    this.sichernFehlt = const [],
    this.vormerkenFehlt = const [],
    this.pbsFehlt = const [],
    this.pbsLesbar = true,
    this.wiederherstellenFehlt = const [],
    this.umstellenFehlt = const [],
    this.abbildVeraltet = false,
  });

  final List<String> gruppen;

  /// Mit der Karte angemeldet: neu starten, ausschalten und loeschen warten auf
  /// die E-Mail (202).
  final bool karte;

  /// Namen fehlender Einstellungen auf dem Server (wie `einrichtung()` der API).
  final List<String> sichernFehlt;
  final List<String> vormerkenFehlt;
  final List<String> pbsFehlt;
  final bool pbsLesbar;

  /// Meldungen fuer die Benachrichtigungen (GET /api/sicherungen/meldungen), neueste zuerst.
  final List<Map<String, Object?>> meldungen = [];
  final List<String> wiederherstellenFehlt;
  final List<String> umstellenFehlt;

  /// Das Abbild auf dem Netzstart-Server ist aelter als main (Warnung vor dem Sichern).
  final bool abbildVeraltet;

  final anfragen = <({String methode, String pfad, Object? koerper})>[];

  /// 'METHODE /pfad' → Antwort, einmal.
  final erzwungen = <String, ApiAntwort>{};

  static String _vor(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();
  static String _in(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

  late final List<Map<String, dynamic>> pcs = [
    _pc('buero-1', 'Büro-PC 1', mac: 'aa-bb-cc-00-00-01', ip: '10.0.0.21', standort: 'Büro 2. OG', haus: '9'),
    // Windows-PC mit Rosenweg-Agent: der eine Knopf macht alles selbst
    _pc('bibliothek', 'Bibliothek-PC', mac: 'aa-bb-cc-00-00-07', ip: '10.0.0.27', netzstart: true, vorbereiten: true, standort: 'Bibliothek'),
    _pc('werkstatt', 'Werkstatt-PC', eigen: true, vmid: 9002),
    _pc('kasse', 'Kasse-PC', mac: 'aa-bb-cc-00-00-03', ip: '10.0.0.23', vorgemerkt: true, auto: true, netzstart: true, standort: 'Kasse'),
    _pc(
      'archiv',
      'Archiv-PC',
      mac: 'aa-bb-cc-00-00-04',
      ip: '10.0.0.24',
      vorgemerkt: true,
      standort: 'Archiv',
      live: {
        'erreichbar': true,
        'status': {
          'zustand': 'wartet',
          'platten': [
            {'name': 'sda', 'groesse': 512110190592, 'modell': 'Beispiel SSD', 'nur_gelesen': true},
          ],
        },
      },
    ),
    _pc(
      'empfang',
      'Empfang-PC',
      mac: 'aa-bb-cc-00-00-05',
      ip: '10.0.0.25',
      standort: 'Empfang',
      lauf: {'id': 5, 'vmid': 9001, 'zustand': 'laeuft', 'beendet_am': null},
      live: {
        'erreichbar': true,
        'status': {
          'zustand': 'laeuft',
          'schritt': {'nr': 2, 'zahl': 4, 'name': 'Platte sda sichern'},
          'promille': 372,
          'rest_s': 7500,
        },
      },
    ),
    _pc(
      'saal',
      'Saal-PC',
      mac: 'aa-bb-cc-00-00-06',
      ip: '10.0.0.26',
      standort: 'Saal',
      lauf: {'id': 4, 'vmid': 9003, 'zustand': 'erfolg', 'beendet_am': _vor(const Duration(hours: 1))},
      live: {
        'erreichbar': true,
        'status': {'zustand': 'erfolg', 'snapshot': 'vm/9003/2026-12-01T09:00:00Z', 'promille': 1000},
      },
      letztePbs: {'zeit': _vor(const Duration(hours: 1)), 'groesse': 214000000000, 'pruefung': 'ok'},
      vmid: 9003,
      vm: {'vmid': 9003, 'name': 'saal', 'knoten': 'pve1', 'status': 'stopped', 'bus': 'sata', 'netz': 'vmbr0', 'machine': 'pc-q35-11.1'},
    ),
  ];

  static Map<String, dynamic> _pc(
    String id,
    String name, {
    String? mac,
    String? ip,
    bool eigen = false,
    int? vmid,
    bool vorgemerkt = false,
    bool auto = false,
    bool netzstart = false,
    String? standort,
    String? haus,
    Map<String, dynamic>? lauf,
    Map<String, dynamic>? live,
    Map<String, dynamic>? letztePbs,
    bool vorbereiten = false,
    Map<String, dynamic>? vm,
  }) => {
    'id': id,
    'eigen': eigen,
    'hostname': name,
    'role': eigen ? 'eigen' : 'windows',
    'haus': haus,
    'standort': standort,
    'mac': mac,
    'mac_quelle': mac == null ? null : 'eingetragen',
    'mac_vorschlaege': <String>[if (mac == null && !eigen) 'aa-bb-cc-00-99-99'],
    'adresse_eingetragen': null,
    'ip': ip,
    'ip_quelle': ip == null ? null : 'unifi',
    'vmid': vmid,
    'auto_sichern': auto,
    'auto_versuch_am': null,
    'auto_fehler': null,
    'vorgemerkt': vorgemerkt,
    'lauf': lauf,
    'live': live,
    'agent': <String, Object?>{
      'kann_netzstart': netzstart,
      'kann_vorbereiten': vorbereiten || netzstart,
      'vorbereitung': {'zustand': 'offen', 'hinweise': <String>[]},
      'netzstart': null,
    },
    'letzte_pbs': letztePbs,
    'ablauf': null,
    'job': null,
    'vm': vm,
  };

  Map<String, dynamic>? pc(String id) => pcs.where((p) => p['id'] == id).firstOrNull;

  Map<String, dynamic> get _einr => {
    'vormerken': vormerkenFehlt,
    'sichern': sichernFehlt,
    'pbs': pbsFehlt,
    'adressen': <String>[],
    'wiederherstellen': wiederherstellenFehlt,
    'umstellen': umstellenFehlt,
  };

  Map<String, dynamic> get _abbild => {
    'version': {'sicherung_commit': 'a1b2c3d4e5f6', 'bau': _vor(const Duration(days: 3))},
    'soll': {'sha': abbildVeraltet ? 'f6e5d4c3b2a1' : 'a1b2c3d4e5f6', 'titel': 'Sicherung: neues VM-Format'},
    'bewertung': abbildVeraltet
        ? {'stufe': 'warnung', 'veraltet': true, 'text': 'Das Abbild ist älter als der letzte Stand auf main – neu bauen und ausrollen.'}
        : {'stufe': 'ok', 'veraltet': false, 'text': 'Das Abbild ist auf dem Stand von main.'},
  };

  // ── Der eine Knopf: ein Schritt je Abfrage der PC-Liste ──────────────
  static const _schritte = [
    ('vorbereiten', 'PC vorbereiten (Treiber, Gast-Agent)'),
    ('pruefen', 'Prüfen (Secure Boot, BitLocker)'),
    ('vormerken', 'Sicherung vormerken'),
    ('netzstart', 'PC vom Netz starten'),
    ('warten', 'Warten auf das Sicherungs-System'),
    ('starten', 'Sicherung starten'),
  ];
  static const _meldungen = {
    'vorbereiten': 'Der PC holt den Vorbereitungs-Befehl gleich ab (meist innert ein bis zwei Minuten) …',
    'pruefen': 'Secure Boot und BitLocker werden geprüft …',
    'vormerken': 'Der PC wird beim Netzstart-Server vorgemerkt …',
    'netzstart': 'Der PC startet in etwa 2 Minuten neu und meldet sich dann im Sicherungs-System …',
    'warten': 'Der PC startet neu und meldet sich gleich im Sicherungs-System …',
    'starten': 'Die Sicherung wird gestartet …',
  };
  static const _meldungWartenManuell =
      'Bitte jetzt den PC von Hand vom Netz starten: beim Einschalten das Startmenü öffnen (meist F12 oder Esc) und „Netzwerk“ bzw. „PXE“ wählen. Die Seite wartet, bis er sich meldet.';

  /// Schrittliste wie die API (`schritte` in `ablauf`).
  static List<Map<String, dynamic>> _liste(String schritt, String zustand, bool mitAgent, bool manuell) {
    final idx = _schritte.indexWhere((x) => x.$1 == schritt);
    return [
      for (var i = 0; i < _schritte.length; i++)
        {
          'name': _schritte[i].$1,
          'titel': _schritte[i].$1 == 'warten' && manuell ? 'Warten, bis der PC von Hand vom Netz gestartet wird' : _schritte[i].$2,
          'zustand': (!mitAgent && i < 2) || (manuell && _schritte[i].$1 == 'netzstart')
              ? 'uebersprungen'
              : zustand == 'fertig'
              ? 'fertig'
              : i < idx
              ? 'fertig'
              : i == idx
              ? (zustand == 'laeuft' ? 'laeuft' : zustand)
              : 'offen',
        },
    ];
  }

  Map<String, dynamic> _ablauf(String schritt, String zustand, {required bool mitAgent, String? meldung, List<String> hinweise = const [], Object? lauf}) {
    final manuell = !mitAgent;
    return {
      'id': 1,
      'schritt': schritt,
      'zustand': zustand,
      'meldung': meldung ?? (schritt == 'warten' && manuell ? _meldungWartenManuell : _meldungen[schritt]),
      'hinweise': hinweise,
      'schritte': _liste(schritt, zustand, mitAgent, manuell),
      'manuell': manuell,
      'mit_agent': mitAgent,
      'von': 'Test Person',
      'gestartet_am': _vor(const Duration(minutes: 1)),
      'aktualisiert_am': _vor(Duration.zero),
      'beendet_am': zustand == 'laeuft' ? null : _vor(Duration.zero),
      'lauf': lauf,
      'fortschritt': zustand != 'laeuft'
          ? null
          : {
              'anteil': _schritte.indexWhere((x) => x.$1 == schritt) / _schritte.length,
              'text': 'Schritt ${_schritte.indexWhere((x) => x.$1 == schritt) + 1} von ${_schritte.length} · seit 9 Min.',
              'warnung': schritt == 'vorbereiten' ? 'Dauert länger als üblich und steckt vielleicht fest.' : null,
            },
    };
  }

  /// Fuehrt jeden laufenden Ablauf um einen Schritt weiter (je Abfrage der Liste).
  /// Am Ende laeuft die Sicherung wie nach „POST …/start“.
  void _nachfuehren() {
    for (final p in pcs) {
      final a = p['ablauf'];
      if (a is Map && a['zustand'] == 'laeuft') {
        final mitAgent = a['mit_agent'] == true;
        var i = _schritte.indexWhere((x) => x.$1 == a['schritt']) + 1;
        if (!mitAgent && i == 3) i = 4; // Netzstart von Hand: weiter mit „warten“
        if (i >= _schritte.length) {
          _sicherungLaeuft(p, 9010);
          p['ablauf'] = _ablauf('starten', 'fertig', mitAgent: mitAgent, meldung: 'Die Sicherung läuft (VM 9010). Das dauert Stunden; der PC muss so lange an bleiben.', lauf: 9);
        } else {
          if (_schritte[i].$1 == 'vormerken') p['vorgemerkt'] = true;
          p['ablauf'] = _ablauf(_schritte[i].$1, 'laeuft', mitAgent: mitAgent);
        }
      }
      final v = (p['agent'] as Map)['vorbereitung'];
      // Vorbereitung und Auftraege zeigen sich eine Abfrage lang als „laeuft“, dann sind sie fertig.
      if (v is Map && v['zustand'] == 'wartet' && v['gesehen'] != true) {
        v['gesehen'] = true;
      } else if (v is Map && v['zustand'] == 'wartet') {
        (p['agent'] as Map)['vorbereitung'] = {
          'zustand': 'ok',
          'text': 'Treiber und Gast-Agent sind eingespielt.',
          'hinweise': <String>[],
          'erledigt_am': _vor(Duration.zero),
          'ergebnis': {'secure_boot': 'aus', 'bitlocker': 'aus', 'treiber': 'ok', 'gastagent': 'ok'},
        };
      }
      final j = p['job'];
      if (j is Map && j['zustand'] == 'laeuft' && j['gesehen'] != true) {
        j['gesehen'] = true;
      } else if (j is Map && j['zustand'] == 'laeuft') {
        p['job'] = {...j, 'zustand': 'erfolg', 'text': 'Fertig.', 'beendet_am': _vor(Duration.zero)};
      }
    }
  }

  void _sicherungLaeuft(Map<String, dynamic> p, int vmid) {
    p['lauf'] = {'id': 9, 'vmid': vmid, 'zustand': 'laeuft', 'beendet_am': null};
    p['live'] = {
      'erreichbar': true,
      'status': {
        'zustand': 'laeuft',
        'schritt': {'nr': 1, 'zahl': 4, 'name': 'Platten lesen'},
        'promille': 10,
      },
    };
    p['vorgemerkt'] = false;
  }

  List<Map<String, dynamic>> get _hilfe => [
    if (sichernFehlt.isNotEmpty)
      {
        'id': 'sichern',
        'titel': 'Das Starten der Sicherung ist noch nicht eingerichtet',
        'folge': 'Der Knopf „Sicherung starten“ geht nicht, ebenso „PC neu starten“ und „PC ausschalten“ nach der Sicherung.',
        'fehlt': sichernFehlt,
        'wer': 'Der Administrator des Servers richtet das einmal ein; das lässt sich hier nicht anklicken.',
      },
  ];

  Map<String, dynamic> get _pbs {
    if (pbsFehlt.isNotEmpty) return {'eingerichtet': false, 'fehlt': pbsFehlt};
    return {
      'eingerichtet': true,
      'datastore': 'rosenweg',
      'stand': _vor(const Duration(minutes: 3)),
      'warnungen': 1,
      'belegung': {'belegt': 3200000000000, 'gesamt': 8000000000000},
      'bereiche': [
        {
          'ns': 'Rosenweg9',
          'groesse': 900000000000,
          'erwartung_stunden': 36,
          'warnungen': 1,
          'gruppen': [
            {
              'typ': 'vm',
              'id': '101',
              'name': 'mail',
              'letzte': _vor(const Duration(hours: 5)),
              'alter_stunden': 5,
              'anzahl': 14,
              'groesse': 120000000000,
              'pruefung': 'ok',
            },
            {
              'typ': 'ct',
              'id': '135',
              'name': 'pxe',
              'letzte': _vor(const Duration(days: 4)),
              'alter_stunden': 96,
              'anzahl': 9,
              'groesse': 8000000000,
              'pruefung': 'offen',
              'warnung': 'Seit 4 Tagen keine neue Sicherung',
            },
          ],
        },
        {
          'ns': 'Rosenweg9/pc',
          'groesse': 214000000000,
          'erwartung_stunden': 0,
          'warnungen': 0,
          'gruppen': [
            {
              'typ': 'vm',
              'id': '9003',
              'notiz': 'saal – PC-Abbild',
              'letzte': _vor(const Duration(hours: 1)),
              'alter_stunden': 1,
              'anzahl': 1,
              'groesse': 214000000000,
              'pruefung': 'ok',
            },
          ],
        },
      ],
      'ohne_sicherung': [
        {'typ': 'vm', 'vmid': 140, 'name': 'test'},
      ],
    };
  }

  ApiAntwort _ok([Object? j]) => (status: 200, json: j ?? {'ok': true});
  ApiAntwort _fehler(int status, String text) => (status: status, json: {'error': text});
  ApiAntwort get _wartet =>
      (status: 202, json: {'bestaetigung': 'email', 'id': 'kb_1', 'email': 'e…@example.org', 'hinweis': 'Bitte in der E-Mail bestätigen.'});

  @override
  Future<ApiAntwort> senden(String methode, String pfad, {Object? koerper}) async {
    anfragen.add((methode: methode, pfad: pfad, koerper: koerper));
    final schluessel = '$methode ${pfad.split('?').first}';
    final z = erzwungen.remove(schluessel);
    if (z != null) return z;
    final k = koerper is Map ? koerper : const {};
    switch (schluessel) {
      case 'GET /api/auth/me':
        return (
          status: 200,
          json: {
            'user': {
              'id': 7,
              'username': 'test.person',
              'name': 'Test Person',
              'email': 'test.person@example.org',
              'groups': gruppen,
              'permissions': <String, dynamic>{},
              'anmeldung': {'stufe': karte ? 'karte' : 'konto-frisch'},
            },
          },
        );
      case 'GET /api/sicherungen/meldungen':
        return _ok({'meldungen': meldungen});
      case 'GET /api/sicherungen/pbs':
        return pbsLesbar ? _ok(_pbs) : _fehler(502, 'PBS nicht lesbar: connect ECONNREFUSED');
      case 'GET /api/sicherungen/pcs':
        _nachfuehren();
        return _ok({'pcs': pcs, 'einrichtung': _einr, 'hilfe': _hilfe, 'vormerk_fehler': null, 'ns': 'Rosenweg9/pc', 'abbild': _abbild});
      case 'POST /api/sicherungen/pcs':
        final name = '${k['name'] ?? ''}'.trim();
        if (name.isEmpty) return _fehler(400, 'Bitte einen Namen eintragen');
        pcs.add(
          _pc(
            name.toLowerCase().replaceAll(' ', '-'),
            name,
            eigen: true,
            mac: '${k['mac']}'.isEmpty ? null : '${k['mac']}'.replaceAll(':', '-'),
            vmid: int.tryParse('${k['vmid']}'),
          ),
        );
        return (status: 201, json: {'ok': true, 'id': name});
    }
    final t = pfad.split('?').first.split('/'); // '', api, sicherungen, pcs, id, aktion
    if (t.length >= 5 && t[2] == 'sicherungen' && t[3] == 'pcs') {
      final id = Uri.decodeComponent(t[4]);
      final p = pc(id);
      if (p == null) return _fehler(404, 'PC nicht gefunden');
      final aktion = t.length > 5 ? t[5] : '';
      switch ('$methode $aktion') {
        case 'PUT ':
          if (p['eigen'] != true && k.containsKey('name')) return _fehler(400, 'Stationen lassen sich hier nicht umbenennen');
          p['mac'] = '${k['mac'] ?? ''}'.isEmpty ? null : '${k['mac']}'.replaceAll(':', '-');
          p['adresse_eingetragen'] = '${k['adresse'] ?? ''}'.isEmpty ? null : '${k['adresse']}';
          if (p['adresse_eingetragen'] != null) {
            p['ip'] = p['adresse_eingetragen'];
            p['ip_quelle'] = 'eingetragen';
          }
          if (k.containsKey('name') && '${k['name']}'.trim().isNotEmpty) p['hostname'] = '${k['name']}'.trim();
          return _ok();
        case 'DELETE ':
          if (p['eigen'] != true) return _fehler(400, 'Stationen lassen sich hier nicht löschen – sie kommen aus der Stationen-Verwaltung');
          if (karte) return _wartet;
          if (p['vorgemerkt'] == true) return _fehler(409, 'Der PC ist noch vorgemerkt – bitte zuerst die Vormerkung entfernen');
          pcs.remove(p);
          return _ok();
        case 'POST vormerkung':
          if (vormerkenFehlt.isNotEmpty) return _fehler(503, 'Vormerken ist noch nicht eingerichtet');
          if (p['mac'] == null) return _fehler(400, 'Zuerst die MAC-Adresse eintragen');
          p['vorgemerkt'] = true;
          p['auto_sichern'] = k['auto'] != false;
          return _ok();
        case 'DELETE vormerkung':
          p['vorgemerkt'] = false;
          p['auto_sichern'] = false;
          return _ok();
        case 'POST start':
          if (sichernFehlt.isNotEmpty) return _fehler(503, 'Sichern ist noch nicht eingerichtet: ${sichernFehlt.join(', ')}');
          final live = p['live'];
          if (live is! Map || live['erreichbar'] != true) return _fehler(409, 'Das Sicherungs-System antwortet nicht (Zeitüberschreitung)');
          _sicherungLaeuft(p, 9010);
          return _ok({'ok': true, 'lauf': 9, 'vmid': 9010, 'vormerkung': 'ausgetragen'});
        case 'POST ablauf':
          if (vormerkenFehlt.isNotEmpty) return _fehler(503, 'Vormerken ist noch nicht eingerichtet (${vormerkenFehlt.join(', ')}) – das kann die Technik einrichten.');
          if (sichernFehlt.isNotEmpty) return _fehler(503, 'Sichern ist noch nicht eingerichtet (${sichernFehlt.join(', ')}) – das kann die Technik einrichten.');
          if (p['mac'] == null) return _fehler(400, 'Keine MAC-Adresse bekannt – beim PC unter „⚙ Eintrag“ eintragen, dann nochmal.');
          if ((p['lauf'] as Map?)?['beendet_am'] == null && p['lauf'] != null) return _fehler(409, 'Für diesen PC läuft schon eine Sicherung');
          if ((p['ablauf'] as Map?)?['zustand'] == 'laeuft') {
            return _fehler(409, 'Für diesen PC läuft schon ein Ablauf – bitte zuerst abbrechen oder warten, bis er fertig ist');
          }
          if (karte) return _wartet;
          final mitAgent = (p['agent'] as Map)['kann_netzstart'] == true && p['eigen'] != true;
          p['ablauf'] = _ablauf(mitAgent ? 'vorbereiten' : 'vormerken', 'laeuft', mitAgent: mitAgent);
          if (!mitAgent) p['vorgemerkt'] = true;
          return (status: 201, json: {'ok': true, 'ablauf': p['ablauf']});
        case 'DELETE ablauf':
          final a = p['ablauf'];
          if (a is! Map || a['zustand'] != 'laeuft') return _fehler(404, 'Für diesen PC läuft kein Ablauf');
          final mitAgent = a['mit_agent'] == true;
          if (a['schritt'] == 'starten' || (a['schritt'] == 'warten' && mitAgent) || (a['schritt'] == 'netzstart')) {
            return _fehler(409, 'Der PC wurde schon zum Netzstart aufgefordert – abbrechen geht jetzt nicht mehr. Bitte warten, bis er im Sicherungs-System ist.');
          }
          p['ablauf'] = _ablauf(a['schritt'] as String, 'abgebrochen', mitAgent: mitAgent, meldung: 'Abgebrochen von Test Person.');
          p['vorgemerkt'] = false;
          return _ok({'ok': true, 'ablauf': p['ablauf']});
        case 'POST wiederherstellen':
          if (wiederherstellenFehlt.isNotEmpty) return _fehler(503, 'Wiederherstellen ist noch nicht eingerichtet: ${wiederherstellenFehlt.join(', ')}');
          if (karte) return _wartet;
          p['job'] = {
            'art': 'wiederherstellen',
            'vmid': 9100,
            'knoten': 'pve1',
            'zustand': 'laeuft',
            'schritt': 'restore',
            'text': 'Die Sicherung wird eingespielt …',
            'hinweise': <String>[],
            'gestartet_am': _vor(Duration.zero),
            'beendet_am': null,
          };
          return _ok({'ok': true, 'job': 1, 'vmid': 9100, 'knoten': 'pve1', 'umstellen': k['umstellen'] != false});
        case 'POST umstellen':
          if (umstellenFehlt.isNotEmpty) return _fehler(503, 'Umstellen auf virtio ist noch nicht eingerichtet: ${umstellenFehlt.join(', ')}');
          if (karte) return _wartet;
          p['job'] = {
            'art': 'umstellen',
            'vmid': k['vmid'] ?? 9003,
            'knoten': 'pve1',
            'zustand': 'laeuft',
            'schritt': 'umstellen',
            'text': 'Windows startet mit dem neuen Treiber …',
            'hinweise': <String>[],
            'gestartet_am': _vor(Duration.zero),
            'beendet_am': null,
          };
          return _ok({'ok': true, 'job': 2, 'vmid': k['vmid'] ?? 9003, 'knoten': 'pve1'});
        case 'POST neustart':
        case 'POST ausschalten':
          if (sichernFehlt.isNotEmpty) return _fehler(503, 'Der Wartungsschlüssel fehlt auf dem Server – das kann die Technik einrichten');
          if (karte) return _wartet;
          final l = p['lauf'];
          if (l is Map) l['aktion'] = aktion == 'neustart' ? 'neustart' : 'ausschalten';
          p['live'] = null;
          return _ok();
      }
    }
    if (methode == 'POST' && t.length == 7 && t[2] == 'stations' && t[6] == 'befehle') {
      final p = pc(Uri.decodeComponent(t[5]));
      if (p == null) return _fehler(404, 'Station nicht gefunden');
      if (k['art'] == 'sicherung_vorbereiten') {
        (p['agent'] as Map)['vorbereitung'] = {'zustand': 'wartet', 'hinweise': <String>[]};
        return (status: 201, json: {'ok': true});
      }
      (p['agent'] as Map)['netzstart'] = {
        'angelegt_am': _vor(Duration.zero),
        'gueltig_bis': _in(const Duration(minutes: 10)),
        'abgeholt_am': null,
        'erledigt_am': null,
        'ergebnis': null,
      };
      return (status: 201, json: {'ok': true});
    }
    return _fehler(404, 'Nicht gefunden: $methode $pfad');
  }
}
