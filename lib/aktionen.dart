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
  vorbereiten,
  wiederherstellen,
  umstellen,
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
  final basis = _standKnoepfe(p, e, jetzt: jetzt);
  if (art == PcArt.laeuft) return basis;
  // „Für Sicherung vorbereiten“ gehört vor „vom Netz starten“ (Schritt 2/3), sonst nicht.
  final vorbereiten = (art == PcArt.nichtVorgemerkt || art == PcArt.vorgemerkt) && p.kannVorbereiten && !p.vorbereitung.wartet
      ? [
          PcKnopf(
            PcAktion.vorbereiten,
            p.vorbereitung.zustand == 'offen' ? 'Für Sicherung vorbereiten' : 'Erneut vorbereiten',
            hinweis: 'Spielt auf dem PC alle virtio-Treiber und den Gast-Agenten ein und meldet Secure Boot und BitLocker. Der PC startet dabei nicht neu.',
          ),
        ]
      : const <PcKnopf>[];
  final vm = <PcKnopf>[
    if (p.vmid != null && !p.jobLaeuft && e.kannWiederherstellen)
      const PcKnopf(
        PcAktion.wiederherstellen,
        'Als VM wiederherstellen',
        hinweis: 'Legt aus der neuesten Sicherung eine VM an (neue MAC, machine pc-q35-11.1, EFI-Disk nach Secure Boot am PC)',
      ),
    if (p.vm?.bus == 'sata' && !p.jobLaeuft && e.kannUmstellen)
      const PcKnopf(
        PcAktion.umstellen,
        'Auf virtio umstellen',
        hinweis: 'Hängt die Platten von SATA auf virtio-scsi um; die VM wird dazu neu gestartet. Bei Misserfolg zurück auf SATA.',
      ),
  ];
  return [...basis, ...vorbereiten, ...vm];
}

List<PcKnopf> _standKnoepfe(Pc p, Einrichtung e, {DateTime? jetzt}) {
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

  Future<void> vorbereiten(BuildContext context, Pc p) async {
    final ja = await frage(
      context,
      '${p.hostname} für die Sicherung vorbereiten?',
      'Der PC spielt alle virtio-Treiber und den Gast-Agenten ein (beim ersten Mal lädt er rund 840 MB vom Netzstart-Server, das kann einige Minuten dauern) und meldet Secure Boot und BitLocker. Der PC startet dabei nicht neu.',
      ja: 'Vorbereiten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      await api.vorbereiten(p.id);
      return 'Befehl gesendet. Der PC holt ihn gleich ab; das Ergebnis erscheint hier.';
    });
  }

  Future<void> wiederherstellen(BuildContext context, Pc p) async {
    final kannUmstellen = modell.einrichtung.kannUmstellen;
    final umstellen = await showDialog<bool>(
      context: context,
      builder: (c) {
        var an = true;
        return StatefulBuilder(
          builder: (c, setState) => AlertDialog(
            title: Text('${p.hostname} als VM wiederherstellen?'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Die neueste Sicherung (VM ${p.vmid}) wird als neue VM im Cluster angelegt, mit neuer MAC-Adresse (nie der des PCs), verbundenem Netz, '
                  'machine pc-q35-11.1 und einer EFI-Disk passend zu Secure Boot am PC. Der Restore dauert je nach Grösse Stunden.',
                ),
                if (kannUmstellen) ...[
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: an,
                    onChanged: (v) => setState(() => an = v ?? false),
                    title: const Text('Danach auf virtio umstellen'),
                    subtitle: const Text(
                      'Die VM wird gestartet und von SATA auf virtio umgestellt (schneller). Kommt Windows nicht hoch, geht es von selbst zurück auf SATA.',
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c), child: const Text('Abbrechen')),
              FilledButton(onPressed: () => Navigator.pop(c, kannUmstellen && an), child: const Text('Wiederherstellen')),
            ],
          ),
        );
      },
    );
    if (umstellen == null || !context.mounted) return;
    await _tun(context, p.id, () async {
      final r = await api.wiederherstellen(p.id, umstellen: umstellen);
      return 'Gestartet: VM ${r.vmid ?? '?'}${r.knoten == null ? '' : ' auf ${r.knoten}'}${r.umstellen ? ', danach Umstellung auf virtio' : ''}. Diese Seite zeigt den Stand.';
    });
  }

  Future<void> umstellen(BuildContext context, Pc p) async {
    final ja = await frage(
      context,
      'VM ${p.vm?.vmid ?? ''} auf virtio umstellen?',
      'Die VM wird dazu gestartet und einmal neu gestartet; Windows muss hochkommen (der Gast-Agent muss laufen). Kommt es nicht hoch, geht es von selbst zurück auf SATA. Das dauert etwa 10 bis 20 Minuten.',
      ja: 'Umstellen',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      final r = await api.umstellen(p.id, vmid: p.vm?.vmid);
      return 'Umstellung gestartet (VM ${r.vmid ?? '?'}${r.knoten == null ? '' : ' auf ${r.knoten}'}).';
    });
  }

  Future<void> netzstart(BuildContext context, Pc p) async {
    if (p.vorbereitung.secureBootAn) {
      zeigeMeldung(
        context,
        'Secure Boot ist an – der Netzstart würde von der Firmware abgewiesen. Erst im BIOS ausschalten, dann erneut vorbereiten.',
        fehler: true,
      );
      return;
    }
    if (p.kannVorbereiten && (p.vorbereitung.zustand == 'offen' || p.vorbereitung.zustand == 'fehler')) {
      final trotzdem = await frage(
        context,
        '${p.hostname} ist noch nicht vorbereitet',
        'Treiber, Gast-Agent, Secure Boot und BitLocker sind noch nicht geprüft. Ohne das fehlt der VM später der Gast-Agent, und der Secure-Boot-Zustand ist unbekannt.',
        ja: 'Trotzdem vom Netz starten',
      );
      if (!trotzdem || !context.mounted) return;
    }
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
    final abbild = modell.liste?.abbild;
    if (abbild != null && abbild.veraltet) {
      final weiter = await frage(
        context,
        'Das Abbild ist veraltet',
        '${abbild.text}\n\nMit einem alten Abbild kann die Sicherung ein anderes VM-Format schreiben (bei VM 9001: machine pc-i440fx, kein SATA, Handarbeit). Erst neu bauen und ausrollen ist sicherer.',
        ja: 'Trotzdem sichern',
      );
      if (!weiter || !context.mounted) return;
    }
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
      case PcAktion.vorbereiten:
        return vorbereiten(context, p);
      case PcAktion.wiederherstellen:
        return wiederherstellen(context, p);
      case PcAktion.umstellen:
        return umstellen(context, p);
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
