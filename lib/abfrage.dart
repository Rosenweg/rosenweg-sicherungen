// SPDX-License-Identifier: GPL-3.0-or-later
/// Abfrage fuer Benachrichtigungen: Sicherung beendet (gut oder nicht),
/// Verbindung verloren, automatischer Start gescheitert, Ablauf "Sicherung
/// starten" fertig
/// (GET /api/sicherungen/meldungen, die letzten 7 Tage).
///
/// Android: sofort nach einer Push-Meldung des Servers (FCM, sonst eigene
/// Verbindung; main.dart, `art: sicherung`) und etwa alle 15 Minuten im
/// Hintergrund; iOS wann iOS will; am Computer solange die App laeuft.
library;

import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Schluessel der gemerkten Liste ([Neuigkeiten]).
const meldungenSchluessel = 'meldungen';

/// Android-Kanal der Benachrichtigungen.
const sicherungKanal = 'sicherungen';

/// Eine Meldung des Servers zu einem PC.
class Meldung {
  const Meldung({required this.id, required this.pc, required this.name, required this.art, this.text});

  factory Meldung.aus(Map<String, dynamic> j) => Meldung(
        id: (j['id'] as num?)?.toInt() ?? 0,
        pc: '${j['pc'] ?? ''}',
        name: '${j['name'] ?? j['pc'] ?? ''}',
        art: '${j['art'] ?? ''}',
        text: j['text'] as String?,
      );

  final int id;
  final String pc;
  final String name;

  /// `erfolg`, `nicht_in_ordnung`, `fehler`, `verloren`, `auto-fehlgeschlagen`,
  /// `ablauf-fertig` (Ablauf "Sicherung starten" durchgelaufen, die Sicherung laeuft).
  final String art;
  final String? text;

  /// "Sicherung fertig – buero-pc".
  String get titel => '${switch (art) {
        'erfolg' => 'Sicherung fertig',
        'nicht_in_ordnung' => 'Sicherung nicht in Ordnung',
        'fehler' => 'Sicherung fehlgeschlagen',
        'verloren' => 'Sicherung: Verbindung verloren',
        'auto-fehlgeschlagen' => 'Sicherung startete nicht von selbst',
        'ablauf-fertig' => 'Sicherung läuft',
        _ => 'Sicherung',
      }} – $name';
}

/// Benachrichtigungs-Nummer je PC: die neuere Meldung zum selben PC ersetzt die fruehere.
int benachrichtigungFuer(String pc) => Benachrichtigung.idFuer('sicherung-$pc');

Future<List<Meldung>> meldungenLesen(RosenwegApi api) async {
  final j = await api.objekt('/api/sicherungen/meldungen');
  return [for (final m in (j['meldungen'] as List? ?? const [])) if (m is Map<String, dynamic>) Meldung.aus(m)];
}

/// Die Abfrage im Hintergrund (main.dart).
Future<void> sicherungAbfrage(HintergrundKontext k) async => meldungenZeigen(k.speicher, await meldungenLesen(k.sitzung.api));

/// Vergleicht [meldungen] (neueste zuerst) mit dem gemerkten Stand in
/// [speicher] und benachrichtigt fuer jede neue – aeltere zuerst, damit je PC
/// die neueste stehen bleibt. Beim allerersten Lauf merkt sie sich nur den
/// Stand. Benachrichtigungen bleiben, bis man sie wegwischt.
Future<void> meldungenZeigen(AppSpeicher speicher, List<Meldung> meldungen) async {
  final neu = await Neuigkeiten(speicher, meldungenSchluessel).vergleichen({for (final m in meldungen) '${m.id}': m.art});
  for (final m in meldungen.reversed) {
    if (!neu.contains('${m.id}')) continue;
    await Benachrichtigung.zeigen(id: benachrichtigungFuer(m.pc), titel: m.titel, text: m.text ?? '', ziel: 'pc/${m.pc}', kanal: sicherungKanal);
  }
}
