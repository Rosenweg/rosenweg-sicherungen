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
  final List<String> wiederherstellenFehlt;
  final List<String> umstellenFehlt;

  /// Das Abbild auf dem Netzstart-Server ist aelter als main (Warnung).
  final bool abbildVeraltet;

  final anfragen = <({String methode, String pfad, Object? koerper})>[];

  /// 'METHODE /pfad' → Antwort, einmal.
  final erzwungen = <String, ApiAntwort>{};

  static String _vor(Duration d) => DateTime.now().subtract(d).toUtc().toIso8601String();
  static String _in(Duration d) => DateTime.now().add(d).toUtc().toIso8601String();

  late final List<Map<String, dynamic>> pcs = [
    _pc('buero-1', 'Büro-PC 1', mac: 'aa-bb-cc-00-00-01', ip: '10.0.0.21', standort: 'Büro 2. OG', haus: '9'),
    _pc('werkstatt', 'Werkstatt-PC', eigen: true, vmid: 9002),
    _pc(
      'kasse',
      'Kasse-PC',
      mac: 'aa-bb-cc-00-00-03',
      ip: '10.0.0.23',
      vorgemerkt: true,
      auto: true,
      netzstart: true,
      vorbereiten: true,
      standort: 'Kasse',
    ),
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
      vm: {
        'vmid': 9004,
        'name': 'saal-pc-vm',
        'knoten': 'pve1',
        'status': 'stopped',
        'bus': 'sata',
        'machine': 'pc-q35-11.1',
        'netz': 'vmbr0',
      },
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
    bool vorbereiten = false,
    Map<String, dynamic>? vm,
    String? standort,
    String? haus,
    Map<String, dynamic>? lauf,
    Map<String, dynamic>? live,
    Map<String, dynamic>? letztePbs,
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
      'kann_vorbereiten': vorbereiten,
      'vorbereitung': <String, Object?>{'zustand': 'offen', 'hinweise': <String>[], 'text': 'Noch nicht vorbereitet.'},
      'netzstart': null,
    },
    'letzte_pbs': letztePbs,
    'vm': vm,
    'job': null,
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
    'version': {'commit': 'aaaaaaa1', 'sicherung_commit': 'aaaaaaa1', 'bau': _vor(const Duration(days: 5)), 'ungespeichert': false},
    'soll': {'sha': 'b' * 40, 'titel': 'Sicherung: SATA zuerst'},
    'bewertung': abbildVeraltet
        ? {
            'stufe': 'warnung',
            'veraltet': true,
            'text': 'Abbild ist älter als der letzte Commit unter sicherung/ auf main – vor dem Sichern neu bauen und ausrollen.',
          }
        : {'stufe': 'ok', 'veraltet': false, 'text': 'Abbild entspricht dem letzten Stand von sicherung/ auf main.'},
  };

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
      case 'GET /api/sicherungen/pbs':
        return pbsLesbar ? _ok(_pbs) : _fehler(502, 'PBS nicht lesbar: connect ECONNREFUSED');
      case 'GET /api/sicherungen/pcs':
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
          p['lauf'] = {'id': 9, 'vmid': 9010, 'zustand': 'laeuft', 'beendet_am': null};
          p['live'] = {
            'erreichbar': true,
            'status': {
              'zustand': 'laeuft',
              'schritt': {'nr': 1, 'zahl': 4, 'name': 'Platten lesen'},
              'promille': 10,
            },
          };
          p['vorgemerkt'] = false;
          return _ok({'ok': true, 'lauf': 9, 'vmid': 9010, 'vormerkung': 'ausgetragen'});
        case 'POST wiederherstellen':
          if (wiederherstellenFehlt.isNotEmpty)
            return _fehler(503, 'Wiederherstellen ist noch nicht eingerichtet: ${wiederherstellenFehlt.join(', ')}');
          if (karte) return _wartet;
          if (p['vmid'] == null) return _fehler(400, 'Dieser PC hat noch keine Sicherung (keine VM-Nummer)');
          final umst = k['umstellen'] != false;
          p['job'] = {
            'art': 'wiederherstellen',
            'zustand': 'laeuft',
            'vmid': 9005,
            'knoten': 'pve1',
            'text': 'Restore läuft …',
            'hinweise': <String>[],
            'gestartet_am': _vor(Duration.zero),
          };
          return _ok({'ok': true, 'job': 1, 'vmid': 9005, 'knoten': 'pve1', 'umstellen': umst});
        case 'POST umstellen':
          if (umstellenFehlt.isNotEmpty)
            return _fehler(503, 'Umstellen auf virtio ist noch nicht eingerichtet: ${umstellenFehlt.join(', ')}');
          if (karte) return _wartet;
          p['job'] = {
            'art': 'umstellen',
            'zustand': 'laeuft',
            'vmid': k['vmid'] ?? 9004,
            'knoten': 'pve1',
            'text': 'Umstellung gestartet …',
            'hinweise': <String>[],
            'gestartet_am': _vor(Duration.zero),
          };
          return _ok({'ok': true, 'job': 2, 'vmid': k['vmid'] ?? 9004, 'knoten': 'pve1'});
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
        (p['agent'] as Map)['vorbereitung'] = {
          'zustand': 'ok',
          'text': 'Treiber und Gast-Agent installiert, Secure Boot aus, kein BitLocker.',
          'hinweise': <String>[],
          'ergebnis': {'treiber': 'ok', 'gastagent': 'ok', 'secure_boot': 'aus', 'bitlocker': 'aus'},
          'erledigt_am': _vor(Duration.zero),
        };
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
