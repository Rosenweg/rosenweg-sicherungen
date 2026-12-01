// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'pcs_modell.dart';
import 'sicherungen.dart';
import 'texte.dart';

/// Was bei einem PC angeklickt werden kann.
enum PcAktion {
  macEintragen,
  vormerken,
  vormerkungEntfernen,
  netzstart,
  netzstartUnterwegs,
  nachsehen,
  starten,
  erneutStarten,
  neustarten,
  ausschalten,
  bearbeiten,
}

class PcKnopf {
  const PcKnopf(this.aktion, this.text, {this.haupt = false, this.aktiv = true, this.hinweis});
  final PcAktion aktion;
  final String text;

  /// Der eine naechste Schritt (farbig).
  final bool haupt;
  final bool aktiv;
  final String? hinweis;
}

/// Die Knoepfe zu einem PC in seinem Stand (dieselbe Regel wie auf
/// sicherungen.html). Laeuft gerade eine Sicherung, gibt es keinen.
List<PcKnopf> knoepfeFuer(Pc p, Einrichtung e, {DateTime? jetzt}) {
  final art = pcStand(p).art;
  final vormerken = e.kannVormerken;
  final sichern = e.kannSichern;
  final weg = p.vorgemerkt && vormerken
      ? const PcKnopf(
          PcAktion.vormerkungEntfernen,
          'Vormerkung entfernen',
          hinweis: 'Der PC startet dann wieder normal statt im Sicherungs-System',
        )
      : null;
  const bearbeiten = PcKnopf(PcAktion.bearbeiten, 'Eintrag bearbeiten');
  switch (art) {
    case PcArt.keineMac:
      return const [PcKnopf(PcAktion.macEintragen, 'MAC-Adresse eintragen', haupt: true)];
    case PcArt.nichtVorgemerkt:
      return [if (vormerken) const PcKnopf(PcAktion.vormerken, 'Sicherung vormerken', haupt: true), bearbeiten];
    case PcArt.vorgemerkt:
      final offen = p.agent?.netzstart?.offen(jetzt ?? DateTime.now()) ?? false;
      return [
        if (p.kannNetzstart)
          offen
              ? const PcKnopf(PcAktion.netzstartUnterwegs, 'Befehl ist unterwegs …', aktiv: false)
              : const PcKnopf(PcAktion.netzstart, 'PC vom Netz starten', haupt: true),
        const PcKnopf(PcAktion.nachsehen, 'Nachsehen', hinweis: 'Nachsehen, ob der PC schon im Sicherungs-System ist'),
        ?weg,
        bearbeiten,
      ];
    case PcArt.bereitZumSichern:
      return [if (sichern) const PcKnopf(PcAktion.starten, 'Sicherung starten', haupt: true), ?weg, bearbeiten];
    case PcArt.laeuft:
      return const [];
    case PcArt.erfolg:
      return sichern
          ? [
              const PcKnopf(
                PcAktion.neustarten,
                'PC neu starten',
                haupt: true,
                hinweis: 'Der PC startet neu und kommt in sein normales Programm zurück',
              ),
              const PcKnopf(PcAktion.ausschalten, 'PC ausschalten', hinweis: 'Der PC schaltet sich ganz aus'),
              ?weg,
            ]
          : [?weg, bearbeiten];
    case PcArt.abweichung:
    case PcArt.fehler:
      return [if (sichern) const PcKnopf(PcAktion.erneutStarten, 'Erneut starten', haupt: true), ?weg, bearbeiten];
  }
}

/// Fuehrt die Aktionen aus: fragt vorher nach, ruft die API, zeigt das
/// Ergebnis in ganzen Saetzen und laedt die Liste neu. Heikle Aktionen, die mit
/// der Karte auf die E-Mail warten (202), zeigen den Hinweis statt „erledigt“.
class PcAktionen extends ChangeNotifier {
  PcAktionen(this.api, this.modell);
  final SicherungenApi api;
  final PcsModell modell;

  final Set<String> _arbeitet = {};
  bool arbeitet(String id) => _arbeitet.contains(id);

  /// true = Aktion ging durch (nicht: wartet auf die E-Mail, nicht: Fehler).
  Future<bool> _tun(BuildContext context, String id, Future<String?> Function() aktion) async {
    _arbeitet.add(id);
    notifyListeners();
    var ok = false;
    try {
      final meldung = await aktion();
      if (context.mounted && meldung != null) zeigeMeldung(context, meldung);
      ok = true;
    } on BestaetigungPerEmail catch (e) {
      if (context.mounted) await zeigeEmailBestaetigung(context, e);
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, sicherungenFehlerText(e), fehler: true);
    } finally {
      _arbeitet.remove(id);
      notifyListeners();
    }
    await modell.laden();
    return ok;
  }

  Future<void> vormerken(BuildContext context, Pc p) async {
    final auto = await showDialog<bool>(
      context: context,
      builder: (c) {
        var an = true;
        return StatefulBuilder(
          builder: (c, setState) => AlertDialog(
            title: Text('${p.hostname} vormerken?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Beim nächsten Start vom Netz startet der PC das Sicherungs-System statt des Menüs. Am PC wird nichts verändert.',
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: an,
                  onChanged: (v) => setState(() => an = v ?? false),
                  title: const Text('Danach automatisch sichern'),
                  subtitle: const Text(
                    'Sobald der PC im Sicherungs-System bereit ist, startet die Sicherung von selbst. Sie dauert mehrere Stunden.',
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
              FilledButton(onPressed: () => Navigator.pop(c, an), child: const Text('Vormerken')),
            ],
          ),
        );
      },
    );
    if (auto == null || !context.mounted) return;
    await _tun(context, p.id, () async {
      await api.vormerken(p.id, auto: auto);
      return auto
          ? 'Vorgemerkt. Jetzt den PC vom Netz starten; die Sicherung beginnt dann von selbst.'
          : 'Vorgemerkt. Jetzt den PC vom Netz starten und danach die Sicherung starten.';
    });
  }

  Future<void> vormerkungEntfernen(BuildContext context, Pc p) => _tun(context, p.id, () async {
    await api.vormerkungEntfernen(p.id);
    return 'Vormerkung entfernt. Der PC startet wieder normal.';
  });

  Future<void> netzstart(BuildContext context, Pc p) async {
    final ja = await frage(
      context,
      '${p.hostname} jetzt vom Netz starten?',
      'Der PC startet in etwa 2 Minuten neu und landet im Sicherungs-System. Wer gerade am PC arbeitet, sieht eine Warnung. Bitte vorher alles speichern lassen.',
      ja: 'Vom Netz starten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      await api.netzstart(p.id);
      return 'Befehl gesendet. Der PC holt ihn gleich ab und startet nach etwa 2 Minuten neu.';
    });
  }

  Future<void> nachsehen(BuildContext context, Pc p) async {
    modell.nachsehenFuer(p.id);
    await _tun(context, p.id, () async => null);
  }

  Future<void> starten(BuildContext context, Pc p, {required String ns}) async {
    final nummer = p.vmid != null ? 'VM ${p.vmid}' : 'die nächste freie Nummer ab 9001';
    final ja = await frage(
      context,
      '${p.hostname} jetzt sichern?',
      'Gesichert wird jede eingebaute Platte als Sicherung mit $nummer im Bereich $ns. Die Platten werden nur gelesen, nie verändert. Es dauert mehrere Stunden; der PC muss so lange an bleiben.',
      ja: 'Sicherung starten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      final r = await api.starten(p.id);
      modell.nichtMehrNachsehen(p.id);
      return 'Gestartet${r.vmid == null ? '' : ' (VM ${r.vmid})'}. ${r.vormerkungAusgetragen ? 'Die Vormerkung ist entfernt; ein späterer Neustart startet den PC wieder normal.' : 'Die Vormerkung konnte noch nicht entfernt werden; das wird von selbst weiter versucht.'}';
    });
  }

  Future<void> fernbedienen(BuildContext context, Pc p, {required bool neustart}) async {
    final ja = await frage(
      context,
      neustart ? '${p.hostname} jetzt neu starten?' : '${p.hostname} jetzt ausschalten?',
      neustart
          ? 'Die Sicherung ist abgeschlossen. Der PC startet neu und kommt in sein normales Programm zurück (zum Beispiel Windows).'
          : 'Die Sicherung ist abgeschlossen. Der PC schaltet sich ganz aus; zum Einschalten muss jemand den Ein/Aus-Knopf am PC drücken.',
      ja: neustart ? 'Neu starten' : 'Ausschalten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      neustart ? await api.neustarten(p.id) : await api.ausschalten(p.id);
      modell.nichtMehrNachsehen(p.id);
      return neustart ? 'Der PC startet in wenigen Sekunden neu.' : 'Der PC schaltet sich in wenigen Sekunden aus.';
    });
  }

  /// true = Eintrag ist weg (nicht: wartet auf die E-Mail).
  Future<bool> loeschen(BuildContext context, Pc p) async {
    final ja = await loeschenBestaetigen(
      context,
      'Eintrag „${p.hostname}“',
      text:
          'Der PC selbst und seine Sicherungen auf dem Backup-Server bleiben unberührt. Nur der Eintrag und der Verlauf hier verschwinden.',
    );
    if (!ja || !context.mounted) return false;
    return _tun(context, p.id, () async {
      await api.pcLoeschen(p.id);
      return 'Eintrag gelöscht.';
    });
  }

  /// Ausfuehren, was ein Knopf sagt. [bearbeiten] oeffnet die Eingabeseite.
  Future<void> ausfuehren(BuildContext context, PcAktion a, Pc p, {required VoidCallback bearbeiten}) {
    switch (a) {
      case PcAktion.macEintragen:
      case PcAktion.bearbeiten:
        bearbeiten();
        return Future.value();
      case PcAktion.vormerken:
        return vormerken(context, p);
      case PcAktion.vormerkungEntfernen:
        return vormerkungEntfernen(context, p);
      case PcAktion.netzstart:
        return netzstart(context, p);
      case PcAktion.netzstartUnterwegs:
        return Future.value();
      case PcAktion.nachsehen:
        return nachsehen(context, p);
      case PcAktion.starten:
      case PcAktion.erneutStarten:
        return starten(context, p, ns: modell.liste?.ns ?? 'Rosenweg9/pc');
      case PcAktion.neustarten:
        return fernbedienen(context, p, neustart: true);
      case PcAktion.ausschalten:
        return fernbedienen(context, p, neustart: false);
    }
  }
}
