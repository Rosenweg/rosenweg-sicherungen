// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Daten und Aufrufe der Seite „Sicherungen“ (Haupt-API, /api/sicherungen/…).
/// Nichts davon wird auf dem Geraet gespeichert.

String? _s(Object? v) => v == null ? null : '$v';
int? _i(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
DateTime? _d(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
List<String> _sl(Object? v) => [for (final x in (v is List ? v : const [])) '$x'];
Map<String, dynamic> _m(Object? v) => v is Map<String, dynamic> ? v : const {};
List<Map<String, dynamic>> _ml(Object? v) => [
  for (final x in (v is List ? v : const []))
    if (x is Map<String, dynamic>) x,
];

String? _kurz(String? sha) => sha == null ? null : (sha.length > 8 ? sha.substring(0, 8) : sha);

// ─── Backup-Server (PBS) ────────────────────────────────────────────────

class PbsGruppe {
  PbsGruppe.aus(Map<String, dynamic> j)
    : typ = _s(j['typ']) ?? '',
      id = _s(j['id']) ?? '',
      name = _s(j['name']),
      notiz = _s(j['notiz']),
      letzte = _d(j['letzte']),
      alterStunden = j['alter_stunden'] is num ? (j['alter_stunden'] as num).toDouble() : null,
      anzahl = _i(j['anzahl']) ?? 0,
      groesse = _i(j['groesse']),
      pruefung = _s(j['pruefung']) ?? 'offen',
      geprueftAm = _d(j['geprueft_am']),
      warnung = _s(j['warnung']),
      imCluster = j['im_cluster'] is bool ? j['im_cluster'] as bool : null;

  final String typ; // vm | ct | host
  final String id;
  final String? name;
  final String? notiz;
  final DateTime? letzte;
  final double? alterStunden;
  final int anzahl;
  final int? groesse;

  /// ok | fehler | offen
  final String pruefung;
  final DateTime? geprueftAm;
  final String? warnung;
  final bool? imCluster;

  /// „VM 101“, „CT 135“, „Host pve1“
  String get kennung => '${typTexte[typ] ?? typ} $id';
  String get anzeigeName => (name ?? notiz ?? '').trim();
  static const typTexte = {'vm': 'VM', 'ct': 'Container', 'host': 'Host'};
}

class PbsBereich {
  PbsBereich.aus(Map<String, dynamic> j)
    : ns = _s(j['ns']) ?? '',
      gruppen = [for (final g in _ml(j['gruppen'])) PbsGruppe.aus(g)],
      groesse = _i(j['groesse']),
      erwartungStunden = _i(j['erwartung_stunden']),
      warnungen = _i(j['warnungen']) ?? 0;
  final String ns;
  final List<PbsGruppe> gruppen;
  final int? groesse;
  final int? erwartungStunden;
  final int warnungen;
  String get titel => ns.isEmpty ? 'Oberste Ebene' : ns;
}

/// Eine Zeile der PBS-Liste: Gruppe samt Bereich.
class PbsEintrag {
  const PbsEintrag(this.bereich, this.gruppe);
  final PbsBereich bereich;
  final PbsGruppe gruppe;
  String get schluessel => '${bereich.ns}|${gruppe.typ}|${gruppe.id}';
}

class OhneSicherung {
  OhneSicherung.aus(Map<String, dynamic> j) : typ = _s(j['typ']) ?? '', vmid = _s(j['vmid']) ?? '', name = _s(j['name']);
  final String typ;
  final String vmid;
  final String? name;
  String get text => '${PbsGruppe.typTexte[typ] ?? typ} $vmid${name == null || name!.isEmpty ? '' : ' $name'}';
}

class PbsUebersicht {
  PbsUebersicht.aus(Map<String, dynamic> j)
    : eingerichtet = j['eingerichtet'] != false,
      fehlt = _sl(j['fehlt']),
      datastore = _s(j['datastore']),
      bereiche = [for (final b in _ml(j['bereiche'])) PbsBereich.aus(b)],
      warnungen = _i(j['warnungen']) ?? 0,
      belegt = _i(_m(j['belegung'])['belegt']),
      gesamt = _i(_m(j['belegung'])['gesamt']),
      stand = _d(j['stand']),
      clusterFehler = j['cluster_fehler'] != null && j['cluster_fehler'] != false,
      ohneSicherung = [for (final o in _ml(j['ohne_sicherung'])) OhneSicherung.aus(o)];
  final bool eingerichtet;
  final List<String> fehlt;
  final String? datastore;
  final List<PbsBereich> bereiche;
  final int warnungen;
  final int? belegt;
  final int? gesamt;
  final DateTime? stand;
  final bool clusterFehler;
  final List<OhneSicherung> ohneSicherung;

  int get gruppenZahl => bereiche.fold(0, (s, b) => s + b.gruppen.length);
  List<PbsEintrag> get eintraege => [
    for (final b in bereiche)
      for (final g in b.gruppen) PbsEintrag(b, g),
  ];
  int? get belegtProzent => belegt != null && gesamt != null && gesamt! > 0 ? (belegt! / gesamt! * 100).round() : null;
}

// ─── Abbild (Sicherungs-System auf dem Netzstart-Server) ────────────────

/// Stand der Sicherungs-Software in einem Abbild: Commit und Bauzeit.
class AbbildVersion {
  AbbildVersion.aus(Map<String, dynamic> j)
    : commit = _s(j['sicherung_commit']) ?? _s(j['commit']),
      bau = _d(j['bau']),
      ungespeichert = j['ungespeichert'] == true;
  final String? commit;
  final DateTime? bau;
  final bool ungespeichert;

  /// „a1b2c3d4“ oder „?“
  String get kurz => _kurz(commit) ?? '?';
}

/// Wie weit das Abbild hinter main liegt (die API rechnet, die App zeigt).
class AbbildBewertung {
  AbbildBewertung.aus(Map<String, dynamic> j)
    : stufe = _s(j['stufe']) ?? 'unbekannt',
      veraltet = j['veraltet'] == true,
      text = _s(j['text']) ?? '';
  final String stufe; // ok | warnung | unbekannt
  final bool veraltet;
  final String text;
}

/// Stand des Abbilds auf dem Netzstart-Server (CT 135) gegen den letzten Stand auf main.
class AbbildStand {
  AbbildStand.aus(Map<String, dynamic> j)
    : version = j['version'] is Map<String, dynamic> ? AbbildVersion.aus(j['version'] as Map<String, dynamic>) : null,
      sollKurz = _kurz(_s(_m(j['soll'])['sha'])),
      sollTitel = _s(_m(j['soll'])['titel']),
      bewertung = AbbildBewertung.aus(_m(j['bewertung']));
  final AbbildVersion? version;
  final String? sollKurz;
  final String? sollTitel;
  final AbbildBewertung bewertung;
}

// ─── PCs ────────────────────────────────────────────────────────────────

/// Stand im Sicherungs-System, wie ihn der PC selbst meldet.
class LiveStatus {
  LiveStatus.aus(Map<String, dynamic> j)
    : zustand = _s(j['zustand']) ?? 'wartet',
      platten = [for (final p in _ml(j['platten'])) Platte.aus(p)],
      snapshot = _s(j['snapshot']),
      grund = _s(j['grund']),
      schrittNr = _i(_m(j['schritt'])['nr']),
      schrittZahl = _i(_m(j['schritt'])['zahl']),
      schrittName = _s(_m(j['schritt'])['name']),
      promille = _i(j['promille']),
      restSekunden = _i(j['rest_s']),
      abbild = j['abbild'] is Map<String, dynamic> ? AbbildVersion.aus(j['abbild'] as Map<String, dynamic>) : null;
  final String zustand; // wartet | laeuft | erfolg | nicht_in_ordnung | fehler
  final List<Platte> platten;
  final String? snapshot;
  final String? grund;
  final int? schrittNr;
  final int? schrittZahl;
  final String? schrittName;
  final int? promille;
  final int? restSekunden;

  /// Das Abbild, in dem der PC laeuft (Stand der Sicherungs-Software).
  final AbbildVersion? abbild;
  double? get anteil => promille == null ? null : (promille! / 1000).clamp(0, 1).toDouble();
}

class Platte {
  Platte.aus(Map<String, dynamic> j)
    : name = _s(j['name']) ?? '',
      groesse = _i(j['groesse']),
      modell = _s(j['modell']),
      nurGelesen = j['nur_gelesen'] is bool ? j['nur_gelesen'] as bool : null;
  final String name;
  final int? groesse;
  final String? modell;
  final bool? nurGelesen;
}

class PcLauf {
  PcLauf.aus(Map<String, dynamic> j)
    : id = _i(j['id']) ?? 0,
      vmid = _i(j['vmid']),
      zustand = _s(j['zustand']) ?? '',
      status = j['status'] is Map<String, dynamic> ? LiveStatus.aus(j['status'] as Map<String, dynamic>) : null,
      grund = _s(j['grund']),
      snapshot = _s(j['snapshot']),
      beendetAm = _d(j['beendet_am']),
      aktion = _s(j['aktion']),
      fortschritt = PcFortschritt.lesen(j['fortschritt']);
  final int id;
  final int? vmid;
  final String zustand; // laeuft | erfolg | nicht_in_ordnung | fehler | verloren
  final LiveStatus? status;
  final String? grund;
  final String? snapshot;
  final DateTime? beendetAm;
  final String? aktion;
  final PcFortschritt? fortschritt;
  bool get aktiv => beendetAm == null;
}

class PcLive {
  PcLive.aus(Map<String, dynamic> j)
    : erreichbar = j['erreichbar'] == true,
      status = j['status'] is Map<String, dynamic> ? LiveStatus.aus(j['status'] as Map<String, dynamic>) : null,
      fehler = _s(j['fehler']);
  final bool erreichbar;
  final LiveStatus? status;
  final String? fehler;
}

/// Der Befehl „einmal vom Netz starten“ an den Rosenweg-Agenten des PCs.
class Netzstart {
  Netzstart.aus(Map<String, dynamic> j)
    : angelegtAm = _d(j['angelegt_am']),
      gueltigBis = _d(j['gueltig_bis']),
      abgeholtAm = _d(j['abgeholt_am']),
      erledigtAm = _d(j['erledigt_am']),
      ergebnis = _s(j['ergebnis']),
      text = _s(j['text']);
  final DateTime? angelegtAm;
  final DateTime? gueltigBis;
  final DateTime? abgeholtAm;
  final DateTime? erledigtAm;
  final String? ergebnis;
  final String? text;

  bool offen(DateTime jetzt) => erledigtAm == null && gueltigBis != null && gueltigBis!.isAfter(jetzt);
}

class PcAgent {
  PcAgent.aus(Map<String, dynamic> j)
    : kannNetzstart = j['kann_netzstart'] == true,
      kannVorbereiten = j['kann_vorbereiten'] == true,
      vorbereitung = j['vorbereitung'] is Map<String, dynamic> ? Vorbereitung.aus(j['vorbereitung'] as Map<String, dynamic>) : null,
      netzstart = j['netzstart'] is Map<String, dynamic> ? Netzstart.aus(j['netzstart'] as Map<String, dynamic>) : null;
  final bool kannNetzstart;
  final bool kannVorbereiten;
  final Vorbereitung? vorbereitung;
  final Netzstart? netzstart;
}

class LetztePbs {
  LetztePbs.aus(Map<String, dynamic> j) : zeit = _d(j['zeit']), groesse = _i(j['groesse']), geprueft = j['pruefung'] == 'ok';
  final DateTime? zeit;
  final int? groesse;
  final bool geprueft;
}

/// Geht es voran? Der Server rechnet: erledigter Anteil, Dauer, und eine
/// Warnung, wenn es laenger als ueblich dauert (null = alles im Rahmen).
class PcFortschritt {
  PcFortschritt.aus(Map<String, dynamic> j)
    : anteil = j['anteil'] is num ? (j['anteil'] as num).toDouble().clamp(0, 1).toDouble() : null,
      text = _s(j['text']) ?? '',
      warnung = _s(j['warnung']);
  final double? anteil;
  final String text;
  final String? warnung;

  static PcFortschritt? lesen(Object? j) => j is Map<String, dynamic> ? PcFortschritt.aus(j) : null;
}

/// Ein Schritt der Liste „Sicherung starten“ (fertig fuer die Anzeige).
class AblaufSchritt {
  AblaufSchritt.aus(Map<String, dynamic> j) : name = _s(j['name']) ?? '', titel = _s(j['titel']) ?? '', zustand = _s(j['zustand']) ?? 'offen';
  final String name;
  final String titel;

  /// offen | laeuft | fertig | fehler | abgebrochen | uebersprungen
  final String zustand;
}

/// Der Ein-Knopf-Ablauf eines PCs (POST/DELETE /pcs/:id/ablauf, `ablauf` in GET /pcs):
/// der letzte Ablauf, laufend oder vor weniger als 24 Stunden beendet.
class PcAblauf {
  PcAblauf.aus(Map<String, dynamic> j)
    : id = _i(j['id']) ?? 0,
      schritt = _s(j['schritt']) ?? '',
      zustand = _s(j['zustand']) ?? 'laeuft',
      meldung = _s(j['meldung']),
      hinweise = _sl(j['hinweise']),
      schritte = [for (final x in _ml(j['schritte'])) AblaufSchritt.aus(x)],
      manuell = j['manuell'] == true,
      mitAgent = j['mit_agent'] == true,
      von = _s(j['von']),
      gestartetAm = _d(j['gestartet_am']),
      beendetAm = _d(j['beendet_am']),
      lauf = _i(j['lauf']),
      fortschritt = PcFortschritt.lesen(j['fortschritt']);
  final int id;

  /// vorbereiten | pruefen | vormerken | netzstart | warten | starten
  final String schritt;

  /// laeuft | fertig | fehler | abgebrochen
  final String zustand;
  final String? meldung;
  final List<String> hinweise;
  final List<AblaufSchritt> schritte;
  final bool manuell;
  final bool mitAgent;
  final String? von;
  final DateTime? gestartetAm;
  final DateTime? beendetAm;
  final int? lauf;
  final PcFortschritt? fortschritt;

  bool get laeuft => zustand == 'laeuft';

  /// Wie auf der Webseite: nur solange der letzte Schritt nicht laeuft (danach geht nichts mehr).
  bool get kannAbbrechen => laeuft && schritt != 'starten';
}

class VorbereitungsErgebnis {
  VorbereitungsErgebnis.aus(Map<String, dynamic> j)
    : secureBoot = _s(j['secure_boot']) ?? '?',
      bitlocker = _s(j['bitlocker']) ?? '?',
      treiber = _s(j['treiber']) ?? '?',
      gastagent = _s(j['gastagent']) ?? '?';
  final String secureBoot;
  final String bitlocker;
  final String treiber;
  final String gastagent;
}

/// Ergebnis des Agent-Befehls „Fuer Sicherung vorbereiten“.
class Vorbereitung {
  Vorbereitung.aus(Map<String, dynamic> j)
    : zustand = _s(j['zustand']) ?? 'offen',
      text = _s(j['text']),
      hinweise = _sl(j['hinweise']),
      ergebnis = j['ergebnis'] is Map<String, dynamic> ? VorbereitungsErgebnis.aus(j['ergebnis'] as Map<String, dynamic>) : null,
      erledigtAm = _d(j['erledigt_am']);

  /// ok | warnung | fehler | wartet | offen
  final String zustand;
  final String? text;
  final List<String> hinweise;
  final VorbereitungsErgebnis? ergebnis;
  final DateTime? erledigtAm;
}

/// Wiederherstellung oder Umstellung auf virtio (`job` in GET /pcs).
class PcJob {
  PcJob.aus(Map<String, dynamic> j)
    : art = _s(j['art']) ?? '',
      vmid = _i(j['vmid']),
      knoten = _s(j['knoten']),
      zustand = _s(j['zustand']) ?? '',
      text = _s(j['text']),
      hinweise = _sl(j['hinweise']),
      gestartetAm = _d(j['gestartet_am']),
      beendetAm = _d(j['beendet_am']);
  final String art; // wiederherstellen | umstellen
  final int? vmid;
  final String? knoten;
  final String zustand; // laeuft | erfolg | fehler
  final String? text;
  final List<String> hinweise;
  final DateTime? gestartetAm;
  final DateTime? beendetAm;

  bool get laeuft => zustand == 'laeuft';
  String get artText => art == 'umstellen' ? 'Umstellung auf virtio' : 'Wiederherstellung';
}

/// Die VM dieses PCs im Cluster (`vm` in GET /pcs).
class PcVm {
  PcVm.aus(Map<String, dynamic> j)
    : vmid = _i(j['vmid']) ?? 0,
      name = _s(j['name']),
      knoten = _s(j['knoten']) ?? '?',
      status = _s(j['status']) ?? '?',
      bus = _s(j['bus']),
      netz = _s(j['netz']),
      machine = _s(j['machine']);
  final int vmid;
  final String? name;
  final String knoten;
  final String status;
  final String? bus; // sata | scsi | virtio
  final String? netz;
  final String? machine;
}

class Pc {
  Pc.aus(Map<String, dynamic> j)
    : id = _s(j['id']) ?? '',
      eigen = j['eigen'] == true,
      hostname = _s(j['hostname']) ?? _s(j['id']) ?? '',
      role = _s(j['role']),
      haus = _s(j['haus']),
      standort = _s(j['standort']),
      mac = _s(j['mac']),
      macQuelle = _s(j['mac_quelle']),
      macVorschlaege = _sl(j['mac_vorschlaege']),
      adresseEingetragen = _s(j['adresse_eingetragen']),
      ip = _s(j['ip']),
      ipQuelle = _s(j['ip_quelle']),
      vmid = _i(j['vmid']),
      vorgemerkt = j['vorgemerkt'] == true,
      vormerkungUnbekannt = j['vorgemerkt'] == null,
      autoSichern = j['auto_sichern'] == true,
      autoVersuchAm = _d(j['auto_versuch_am']),
      autoFehler = _s(j['auto_fehler']),
      lauf = j['lauf'] is Map<String, dynamic> ? PcLauf.aus(j['lauf'] as Map<String, dynamic>) : null,
      live = j['live'] is Map<String, dynamic> ? PcLive.aus(j['live'] as Map<String, dynamic>) : null,
      agent = j['agent'] is Map<String, dynamic> ? PcAgent.aus(j['agent'] as Map<String, dynamic>) : null,
      letztePbs = j['letzte_pbs'] is Map<String, dynamic> ? LetztePbs.aus(j['letzte_pbs'] as Map<String, dynamic>) : null,
      ablauf = j['ablauf'] is Map<String, dynamic> ? PcAblauf.aus(j['ablauf'] as Map<String, dynamic>) : null,
      job = j['job'] is Map<String, dynamic> ? PcJob.aus(j['job'] as Map<String, dynamic>) : null,
      vm = j['vm'] is Map<String, dynamic> ? PcVm.aus(j['vm'] as Map<String, dynamic>) : null,
      liveAbbild = j['live_abbild'] is Map<String, dynamic> ? AbbildBewertung.aus(j['live_abbild'] as Map<String, dynamic>) : null;

  final String id;
  final bool eigen;
  final String hostname;
  final String? role;
  final String? haus;
  final String? standort;
  final String? mac;
  final String? macQuelle;
  final List<String> macVorschlaege;
  final String? adresseEingetragen;
  final String? ip;
  final String? ipQuelle;
  final int? vmid;
  final bool vorgemerkt;
  final bool vormerkungUnbekannt;
  final bool autoSichern;
  final DateTime? autoVersuchAm;
  final String? autoFehler;
  final PcLauf? lauf;
  final PcLive? live;
  final PcAgent? agent;
  final LetztePbs? letztePbs;

  /// „Sicherung starten“ in einem Zug (null: es gibt keinen).
  final PcAblauf? ablauf;

  /// Letzte Wiederherstellung oder Umstellung auf virtio.
  final PcJob? job;

  /// Die VM im Cluster (wiederhergestellt oder die Nummer der Sicherung).
  final PcVm? vm;

  /// Das Abbild, in dem der PC gerade laeuft, gegen main (nur wenn er erreichbar ist).
  final AbbildBewertung? liveAbbild;

  bool get ablaufLaeuft => ablauf?.laeuft ?? false;
  bool get jobLaeuft => job?.laeuft ?? false;
  bool get vorbereitungWartet => agent?.vorbereitung?.zustand == 'wartet';

  /// Es geschieht etwas, das die Seite im 5-Sekunden-Takt verfolgen soll.
  bool get imGang => ablaufLaeuft || jobLaeuft || vorbereitungWartet;

  String get macAnzeige => mac == null ? '' : mac!.replaceAll('-', ':');
  bool get kannNetzstart => agent?.kannNetzstart ?? false;
  bool get laufAktiv => lauf?.aktiv ?? false;
}

/// Wo ein PC im Ablauf steht (die sechs Schritte der Seite).
enum PcArt {
  keineMac(1, 'MAC-Adresse eintragen'),
  nichtVorgemerkt(2, 'Sicherung vormerken'),
  vorgemerkt(3, 'PC vom Netz starten'),
  bereitZumSichern(4, 'Bereit zum Sichern'),
  laeuft(5, 'Sicherung läuft'),
  erfolg(6, 'Fertig: PC neu starten oder ausschalten'),
  abweichung(6, 'Die Prüfung hat Abweichungen gefunden'),
  fehler(6, 'Die Sicherung wurde abgebrochen');

  const PcArt(this.schritt, this.titel);
  final int schritt;
  final String titel;

  /// Es geschieht gerade etwas (oder ist eben geschehen): schneller nachfragen.
  bool get aktiv => this != keineMac && this != nichtVorgemerkt;
  static const schritteInsgesamt = 6;
}

class PcStand {
  const PcStand(this.art, [this.status]);
  final PcArt art;
  final LiveStatus? status;
}

/// Ein Stand je PC: was ist, und was ist der eine naechste Schritt
/// (dieselbe Regel wie auf sicherungen.html).
PcStand pcStand(Pc p) {
  final live = p.live;
  final st = live != null && live.erreichbar ? live.status : null;
  if (p.laufAktiv) {
    final s = st != null && st.zustand == 'laeuft' ? st : p.lauf!.status;
    return PcStand(PcArt.laeuft, s);
  }
  if (st != null) {
    switch (st.zustand) {
      case 'laeuft':
        return PcStand(PcArt.laeuft, st);
      case 'erfolg':
        return PcStand(PcArt.erfolg, st);
      case 'nicht_in_ordnung':
        return PcStand(PcArt.abweichung, st);
      case 'fehler':
        return PcStand(PcArt.fehler, st);
    }
    return PcStand(PcArt.bereitZumSichern, st);
  }
  if (p.mac == null || p.mac!.isEmpty) return const PcStand(PcArt.keineMac);
  if (p.vorgemerkt) return const PcStand(PcArt.vorgemerkt);
  return const PcStand(PcArt.nichtVorgemerkt);
}

/// Was an der Einrichtung des Servers fehlt (Namen von Einstellungen, nie Werte).
class Einrichtung {
  Einrichtung.aus(Map<String, dynamic> j)
    : vormerken = _sl(j['vormerken']),
      sichern = _sl(j['sichern']),
      pbs = _sl(j['pbs']),
      adressen = _sl(j['adressen']),
      wiederherstellen = _sl(j['wiederherstellen']),
      umstellen = _sl(j['umstellen']);
  const Einrichtung.leer()
    : vormerken = const [],
      sichern = const [],
      pbs = const [],
      adressen = const [],
      wiederherstellen = const [],
      umstellen = const [];
  final List<String> vormerken;
  final List<String> sichern;
  final List<String> pbs;
  final List<String> adressen;
  final List<String> wiederherstellen;
  final List<String> umstellen;
  bool get kannVormerken => vormerken.isEmpty;
  bool get kannSichern => sichern.isEmpty;

  /// Wie auf der Webseite: der eine Knopf braucht Vormerken und Sichern.
  bool get kannAblauf => kannVormerken && kannSichern;
  bool get kannWiederherstellen => wiederherstellen.isEmpty;
  bool get kannUmstellen => umstellen.isEmpty;
}

/// Hinweis zur fehlenden Einrichtung: was geht nicht, was fehlt, wer richtet es ein.
class EinrichtungsHinweis {
  EinrichtungsHinweis.aus(Map<String, dynamic> j)
    : titel = _s(j['titel']) ?? '',
      folge = _s(j['folge']) ?? '',
      fehlt = _sl(j['fehlt']),
      wer = _s(j['wer']) ?? '';
  final String titel;
  final String folge;
  final List<String> fehlt;
  final String wer;
}

class PcListe {
  PcListe.aus(Map<String, dynamic> j)
    : pcs = [for (final p in _ml(j['pcs'])) Pc.aus(p)],
      einrichtung = j['einrichtung'] is Map<String, dynamic>
          ? Einrichtung.aus(j['einrichtung'] as Map<String, dynamic>)
          : const Einrichtung.leer(),
      hinweise = [for (final h in _ml(j['hilfe'])) EinrichtungsHinweis.aus(h)],
      ns = _s(j['ns']) ?? 'Rosenweg9/pc',
      abbild = j['abbild'] is Map<String, dynamic> ? AbbildStand.aus(j['abbild'] as Map<String, dynamic>) : null,
      vormerkFehler = _s(j['vormerk_fehler']);
  final List<Pc> pcs;

  /// Stand des Abbilds auf dem Netzstart-Server (null: nicht gemeldet).
  final AbbildStand? abbild;
  final Einrichtung einrichtung;
  final List<EinrichtungsHinweis> hinweise;
  final String ns;
  final String? vormerkFehler;
}

class StartErgebnis {
  StartErgebnis.aus(Object? j)
    : vmid = j is Map ? _i(j['vmid']) : null,
      vormerkungAusgetragen = j is Map && j['vormerkung'] == 'ausgetragen';
  final int? vmid;
  final bool vormerkungAusgetragen;
}

/// Antwort auf „Als VM wiederherstellen“ und „Auf virtio umstellen“.
class VmAuftrag {
  VmAuftrag.aus(Object? j)
    : vmid = j is Map ? _i(j['vmid']) : null,
      knoten = j is Map ? _s(j['knoten']) : null,
      umstellen = j is Map && j['umstellen'] == true;
  final int? vmid;
  final String? knoten;
  final bool umstellen;
}

/// Alle Aufrufe der App. Heikle Aktionen (PC neu starten, ausschalten, Eintrag
/// loeschen) antworten mit der Karte angemeldet 202 → [BestaetigungPerEmail].
class SicherungenApi {
  SicherungenApi(this.api);
  final RosenwegApi api;

  static String _p(String id) => Uri.encodeComponent(id);

  Future<PbsUebersicht> pbs({bool frisch = false}) async =>
      PbsUebersicht.aus(await api.objekt('/api/sicherungen/pbs${frisch ? '?frisch=1' : ''}'));

  Future<PcListe> pcs({Set<String> pruefen = const {}}) async => PcListe.aus(
    await api.objekt('/api/sicherungen/pcs${pruefen.isEmpty ? '' : '?pruefen=${Uri.encodeQueryComponent(pruefen.join(','))}'}'),
  );

  Future<void> pcAnlegen({required String name, required String mac, required String adresse, required String vmid}) =>
      api.post('/api/sicherungen/pcs', {'name': name, 'mac': mac, 'adresse': adresse, 'vmid': vmid});

  /// Station: nur MAC und Adresse. Eigener PC: auch Name und VM-Nummer.
  Future<void> pcAendern(String id, {required String mac, required String adresse, String? name, String? vmid}) =>
      api.put('/api/sicherungen/pcs/${_p(id)}', {'mac': mac, 'adresse': adresse, 'name': ?name, 'vmid': ?vmid});

  Future<void> pcLoeschen(String id) => api.delete('/api/sicherungen/pcs/${_p(id)}');

  /// [auto]: „danach automatisch sichern“ (die API meint ohne Angabe: ja).
  Future<void> vormerken(String id, {required bool auto}) => api.post('/api/sicherungen/pcs/${_p(id)}/vormerkung', {'auto': auto});
  Future<void> vormerkungEntfernen(String id) => api.delete('/api/sicherungen/pcs/${_p(id)}/vormerkung');
  /// Der eine Knopf: alles der Reihe nach (vorbereiten, pruefen, vormerken, Netzstart, warten, starten).
  /// Mit der Karte: 202 → [BestaetigungPerEmail].
  Future<void> ablaufStarten(String id) => api.post('/api/sicherungen/pcs/${_p(id)}/ablauf', {});
  Future<void> ablaufAbbrechen(String id) => api.delete('/api/sicherungen/pcs/${_p(id)}/ablauf');

  /// „Fuer Sicherung vorbereiten“: Treiber und Gast-Agent einspielen, Secure Boot und BitLocker melden.
  Future<void> vorbereiten(String id) =>
      api.post('/api/stations/v2/admin/${_p(id)}/befehle', {'art': 'sicherung_vorbereiten', 'parameter': <String, dynamic>{}});

  /// Neueste Sicherung als VM im Cluster wiederherstellen, auf Wunsch danach auf virtio umstellen.
  Future<VmAuftrag> wiederherstellen(String id, {required bool umstellen}) async =>
      VmAuftrag.aus(await api.post('/api/sicherungen/pcs/${_p(id)}/wiederherstellen', {'umstellen': umstellen}));

  Future<VmAuftrag> umstellen(String id, {int? vmid}) async =>
      VmAuftrag.aus(await api.post('/api/sicherungen/pcs/${_p(id)}/umstellen', {'vmid': ?vmid}));

  Future<StartErgebnis> starten(String id) async => StartErgebnis.aus(await api.post('/api/sicherungen/pcs/${_p(id)}/start', {}));
  Future<void> neustarten(String id) => api.post('/api/sicherungen/pcs/${_p(id)}/neustart', {});
  Future<void> ausschalten(String id) => api.post('/api/sicherungen/pcs/${_p(id)}/ausschalten', {});

  /// „Einmal vom Netz starten“ ueber den Rosenweg-Agenten (wie auf /stationen).
  Future<void> netzstart(String id) => api.post('/api/stations/v2/admin/${_p(id)}/befehle', {
    'art': 'netzstart_einmal',
    'parameter': {'verzoegerung_sekunden': 120, 'text': 'Sicherung des PCs'},
  });
}
