// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'sicherungen.dart';

/// Texte der App: klares Deutsch ohne Kommandozeile und ohne Fachwoerter, wo es
/// sich vermeiden laesst. Alles rein (ohne Widgets), damit es sich testen laesst.

String groessenText(num? b) {
  if (b == null) return '–';
  const e = ['B', 'KB', 'MB', 'GB', 'TB', 'PB'];
  var i = 0;
  var v = b.toDouble();
  while (v >= 1024 && i < e.length - 1) {
    v /= 1024;
    i++;
  }
  final zahl = v >= 100 || i == 0 ? v.round().toString() : v.toStringAsFixed(1).replaceAll('.', ',');
  return '$zahl ${e[i]}';
}

String _z(int n) => n.toString().padLeft(2, '0');

/// 01.12.26 14:05
String datumZeit(DateTime? t) => t == null ? '–' : '${_z(t.day)}.${_z(t.month)}.${_z(t.year % 100)} ${_z(t.hour)}:${_z(t.minute)}';

/// 14:05
String uhrzeit(DateTime t) => '${_z(t.hour)}:${_z(t.minute)}';

/// „vor 5 Min.“, „vor 3 h“, „vor 4 Tagen“
String alterText(double? stunden) {
  if (stunden == null) return '';
  if (stunden < 1) return 'vor ${(stunden * 60).round().clamp(1, 59)} Min.';
  if (stunden < 48) return 'vor ${stunden.round()} h';
  return 'vor ${(stunden / 24).round()} Tagen';
}

/// „2 h 5 Min.“, „40 Min.“
String dauerText(int? sekunden) {
  if (sekunden == null || sekunden < 0) return '';
  final h = sekunden ~/ 3600;
  final m = ((sekunden % 3600) / 60).round();
  return h > 0 ? '$h h $m Min.' : '$m Min.';
}

String warnungenText(int n) => n == 1 ? '1 Warnung' : '$n Warnungen';

/// Fehlertext fuer Menschen. Die API antwortet schon mit ganzen Saetzen; was
/// nach Technik klingt (Container, Zugangsschluessel, Exit-Codes), wird hier
/// durch einen Satz ersetzt, der sagt, was zu tun ist.
String sicherungenFehlerText(Object e) {
  final roh = fehlerText(e);
  final regeln = <(RegExp, String)>[
    (
      RegExp(r'^Sichern ist noch nicht eingerichtet'),
      'Das Sichern ist auf dem Server noch nicht eingerichtet. Das kann die Technik einmal einrichten; hier lässt es sich nicht anklicken.',
    ),
    (RegExp(r'Wartungsschl'), 'Neu starten und Ausschalten sind auf dem Server noch nicht eingerichtet. Bitte die Technik informieren.'),
    (RegExp(r'^PBS nicht lesbar'), 'Der Backup-Server antwortet gerade nicht. Bitte in ein paar Minuten noch einmal nachsehen.'),
    (
      RegExp(r'Proxmox nicht lesbar'),
      'Die Liste der virtuellen Computer ist gerade nicht erreichbar. Bitte in ein paar Minuten noch einmal versuchen.',
    ),
    (
      RegExp(r'Das Sicherungs-System antwortet nicht'),
      'Der PC ist noch nicht im Sicherungs-System. Bitte zuerst den PC vom Netz starten und ein bis zwei Minuten warten.',
    ),
    (
      RegExp(r'sichern hat nicht gestartet|^Hat nicht geklappt'),
      'Das hat nicht geklappt. Bitte in ein paar Minuten noch einmal versuchen; wenn es wieder scheitert, die Technik informieren.',
    ),
    (
      RegExp(r'^Wiederherstellen ist noch nicht eingerichtet'),
      'Das Wiederherstellen als VM ist auf dem Server noch nicht eingerichtet. Das kann die Technik einmal einrichten; hier lässt es sich nicht anklicken.',
    ),
    (
      RegExp(r'^Umstellen auf virtio ist noch nicht eingerichtet'),
      'Das Umstellen auf virtio ist auf dem Server noch nicht eingerichtet. Das kann die Technik einmal einrichten; hier lässt es sich nicht anklicken.',
    ),
    (
      RegExp(r'ob der PC vorgemerkt ist'),
      'Gerade lässt sich nicht prüfen, ob der PC vorgemerkt ist. Bitte in ein paar Minuten noch einmal versuchen.',
    ),
  ];
  for (final (r, satz) in regeln) {
    if (r.hasMatch(roh)) return satz;
  }
  return roh;
}

/// Kurze Erklaerung zum Schritt (unter der Ueberschrift „Schritt n von 6“).
String schrittErklaerung(Pc p, PcArt art) {
  switch (art) {
    case PcArt.keineMac:
      return 'Damit der Server den PC beim Start vom Netz erkennt, braucht er die Kennung der Netzwerkkarte (MAC-Adresse). Oft ist schon ein Vorschlag da: auf „Eintrag bearbeiten“ tippen.';
    case PcArt.nichtVorgemerkt:
      return 'Beim nächsten Start vom Netz landet der PC im Sicherungs-System statt im normalen Menü. Am PC wird noch nichts verändert.';
    case PcArt.vorgemerkt:
      return p.kannNetzstart
          ? 'Der Knopf „PC vom Netz starten“ sagt dem Rosenweg-Programm auf dem PC, dass er einmal vom Netz starten soll. Der PC startet nach etwa 2 Minuten neu; wer davorsitzt, sieht eine Warnung.'
          : 'Den PC jetzt einmal vom Netz starten: beim Einschalten das Startmenü öffnen (meist F12 oder Esc) und „Netzwerk“ oder „PXE“ wählen. Auf diesem PC läuft kein Rosenweg-Programm, deshalb geht es nicht per Knopf.';
    case PcArt.bereitZumSichern:
      return 'Der PC ist im Sicherungs-System und wartet. Die Platten werden nur gelesen. Es dauert Stunden, der PC muss so lange an bleiben. Die Vormerkung wird nach dem Start von selbst entfernt.';
    case PcArt.laeuft:
      return 'Bitte am PC nichts anfassen und ihn nicht ausschalten. Diese Seite aktualisiert sich selbst.';
    case PcArt.erfolg:
      return 'Alles ist vollständig kopiert und geprüft. „PC neu starten“ bringt den PC zurück in sein normales Programm (zum Beispiel Windows), „PC ausschalten“ schaltet ihn ganz aus.';
    case PcArt.abweichung:
    case PcArt.fehler:
      return 'Der PC bleibt an. Die Platten auf keinen Fall löschen und die Technik informieren. „Erneut starten“ versucht es noch einmal.';
  }
}

/// „Schritt 3 von 6: PC vom Netz starten“
String schrittTitel(PcArt art) => 'Schritt ${art.schritt} von ${PcArt.schritteInsgesamt}: ${art.titel}';

/// Kurzes Wort fuer die Liste (Marke).
String standKurz(PcArt art) => switch (art) {
  PcArt.keineMac => 'MAC fehlt',
  PcArt.nichtVorgemerkt => 'nicht vorgemerkt',
  PcArt.vorgemerkt => 'vorgemerkt',
  PcArt.bereitZumSichern => 'Bereit zum Sichern',
  PcArt.laeuft => 'Sicherung läuft',
  PcArt.erfolg => 'Erfolg',
  PcArt.abweichung => 'Nicht in Ordnung',
  PcArt.fehler => 'Fehler',
};

/// Wie weit die laufende Sicherung ist: „Schritt 2/4: Platte sda lesen“.
String? laufSchritt(LiveStatus? s) {
  if (s == null || s.schrittName == null || s.schrittName!.isEmpty) return null;
  return 'Schritt ${s.schrittNr ?? '?'}/${s.schrittZahl ?? '?'}: ${s.schrittName}';
}

/// „37,5 %“ und, wenn bekannt, „noch etwa 2 h 5 Min.“
String? fortschrittText(LiveStatus? s) {
  if (s == null || s.promille == null) return null;
  final p = '${(s.promille! / 10).toStringAsFixed(1).replaceAll('.', ',')} %';
  return s.restSekunden != null && s.restSekunden! > 0 ? '$p · noch etwa ${dauerText(s.restSekunden)}' : p;
}

/// Der Befehl „einmal vom Netz starten“ in Worten; leer, wenn nichts zu sagen ist.
String netzstartText(Pc p, DateTime jetzt) {
  final n = p.agent?.netzstart;
  if (n == null || n.angelegtAm == null) return '';
  if (jetzt.difference(n.angelegtAm!).inMinutes > 60) return '';
  final um = datumZeit(n.angelegtAm);
  switch (n.ergebnis) {
    case 'ok':
      return 'Netzstart gesetzt ($um). Der PC startet neu und meldet sich gleich im Sicherungs-System.';
    case 'fehler':
      return 'Der Netzstart ist fehlgeschlagen: ${n.text ?? 'ohne Angabe'}';
    case 'abgelehnt':
      return 'Der PC hat den Netzstart abgelehnt: ${n.text ?? 'ohne Angabe'}';
    case 'zurueckgezogen':
      return '';
    case 'verfallen':
      return 'Der PC hat den Netzstart-Befehl nicht abgeholt ($um). Ist er an und mit dem Netz verbunden?';
  }
  if (n.abgeholtAm == null && n.gueltigBis != null && n.gueltigBis!.isBefore(jetzt)) {
    return 'Der PC hat den Netzstart-Befehl nicht abgeholt ($um). Ist er an und mit dem Netz verbunden?';
  }
  if (n.abgeholtAm != null) return 'Der PC hat den Befehl ($um) und startet gleich neu …';
  return 'Befehl gesendet ($um). Der PC holt ihn beim nächsten Lebenszeichen ab, meistens innert ein bis zwei Minuten.';
}

/// Hinweis zum Auto-Start, falls fuer diesen PC etwas zu sagen ist.
String? autoText(Pc p, PcArt art) {
  if (p.autoFehler != null && p.autoFehler!.isNotEmpty && (art == PcArt.vorgemerkt || art == PcArt.bereitZumSichern)) {
    return 'Der automatische Start hat nicht geklappt: ${p.autoFehler} Bitte „Sicherung starten“ selbst drücken.';
  }
  if (p.autoSichern && p.autoVersuchAm == null) {
    if (art == PcArt.vorgemerkt) return 'Die Sicherung startet danach von selbst, sobald der PC im Sicherungs-System ist.';
    if (art == PcArt.bereitZumSichern && p.vorgemerkt) return 'Die Sicherung startet gleich von selbst.';
  }
  return null;
}

/// Stand des Abbilds auf dem Netzstart-Server in Worten (Banner oben in der Liste).
String abbildText(AbbildStand a) {
  final stand = a.hatStand
      ? 'Stand ${a.kurz}, gebaut ${datumZeit(a.bau)}${a.ungespeichert ? ' (mit nicht gespeicherten Änderungen)' : ''}'
      : 'kein Stand bekannt';
  final soll = a.sollCommit == null
      ? ''
      : ' · Letzter Stand der Sicherungs-Software auf main: ${a.sollCommit!.substring(0, 8)}${a.sollTitel == null || a.sollTitel!.isEmpty ? '' : ' „${a.sollTitel}“'}';
  return 'Abbild auf dem Netzstart-Server: $stand$soll';
}

/// Der Schritt „Für Sicherung vorbereiten“ eines PCs (Treiber, Gast-Agent, Secure Boot, BitLocker).
String vorbereitungTitel(Vorbereitung v) => switch (v.zustand) {
  'ok' => 'Vorbereitet',
  'warnung' => 'Vorbereitet, mit Hinweisen',
  'fehler' => 'Vorbereitung fehlgeschlagen',
  'wartet' => 'Wird vorbereitet …',
  _ => 'Noch nicht vorbereitet',
};

String vorbereitungDetail(Vorbereitung v) {
  if (!v.fertig) return v.text;
  String sb(String? x) => switch (x) {
    'aus' => 'aus',
    'an' => 'AN',
    'bios' => 'BIOS-Modus',
    _ => 'unbekannt',
  };
  return 'Secure Boot ${sb(v.secureBoot)} · BitLocker ${v.bitlocker == 'an' ? 'AN' : (v.bitlocker == 'aus' ? 'aus' : 'unbekannt')} · '
      'Treiber ${v.treiber == 'ok' ? 'installiert' : 'fehlen'} · Gast-Agent ${v.gastAgent == 'ok' ? 'da' : 'fehlt'}'
      '${v.erledigtAm == null ? '' : ' (${datumZeit(v.erledigtAm)})'}';
}

/// Die VM im Cluster und der letzte Auftrag, in Worten (zwei Zeilen).
List<String> vmZeilen(Pc p) {
  final v = p.vm;
  final j = p.job;
  return [
    if (v != null)
      'VM ${v.vmid}${v.name == null ? '' : ' „${v.name}“'} auf ${v.knoten ?? '?'}, ${v.status ?? '?'}'
          '${v.bus == null ? '' : ', Platten an ${v.bus}'}${v.netz == null ? '' : ', Netz ${v.netz}'}${v.machine == null ? '' : ', ${v.machine}'}'
    else if (j != null || p.vmid != null)
      'Noch keine VM im Cluster.',
    if (j != null && j.laeuft) '${j.artText} läuft (VM ${j.vmid} auf ${j.knoten ?? '?'}): ${j.text}',
    if (j != null && !j.laeuft) '${j.artText} (${datumZeit(j.beendetAm ?? j.gestartetAm)}): ${j.text}',
    if (j != null && !j.laeuft)
      for (final h in j.hinweise) '· $h',
  ];
}

String letzterLaufText(Pc p) {
  final l = p.lauf;
  if (l == null || l.beendetAm == null) return '';
  const z = {'erfolg': 'erfolgreich', 'nicht_in_ordnung': 'nicht in Ordnung', 'fehler': 'Fehler', 'verloren': 'Verbindung verloren'};
  return 'Zuletzt ${datumZeit(l.beendetAm)}: ${z[l.zustand] ?? l.zustand}${l.vmid == null ? '' : ', VM ${l.vmid}'}';
}

String letztePbsText(Pc p) {
  final b = p.letztePbs;
  if (b == null) return '';
  return 'Auf dem Backup-Server: ${datumZeit(b.zeit)}, ${groessenText(b.groesse)}, ${b.geprueft ? 'geprüft' : 'nicht geprüft'}';
}
