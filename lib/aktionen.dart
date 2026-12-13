// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'pcs_modell.dart';
import 'sicherungen.dart';
import 'texte.dart';

/// Was bei einem PC angeklickt werden kann.
enum PcAktion {
  macEintragen,

  /// Der eine Knopf: alles der Reihe nach (POST …/ablauf).
  ablaufStarten,
  ablaufAbbrechen,
  vormerken,
  vormerkungEntfernen,
  netzstart,
  netzstartUnterwegs,
  nachsehen,
  vorbereiten,
  starten,
  erneutStarten,
  neustarten,
  ausschalten,
  bearbeiten,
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
/// sicherungen.html): der grosse Knopf „Sicherung starten“ (alles der Reihe
/// nach; ist der PC schon im Sicherungs-System, nur der letzte Schritt),
/// danach „PC neu starten“ / „ausschalten“ und „Eintrag bearbeiten“. Die
/// Einzelschritte stehen in [technikKnoepfeFuer]. Laeuft gerade eine
/// Sicherung, gibt es keinen.
List<PcKnopf> knoepfeFuer(Pc p, Einrichtung e) {
  final art = pcStand(p).art;
  const bearbeiten = PcKnopf(PcAktion.bearbeiten, 'Eintrag bearbeiten');
  switch (art) {
    case PcArt.laeuft:
      return const [];
    case PcArt.erfolg:
      return e.kannSichern
          ? const [
              PcKnopf(
                PcAktion.neustarten,
                'PC neu starten',
                haupt: true,
                hinweis: 'Der PC startet neu und kommt in sein normales Programm zurück',
              ),
              PcKnopf(PcAktion.ausschalten, 'PC ausschalten', hinweis: 'Der PC schaltet sich ganz aus'),
            ]
          : const [bearbeiten];
    case PcArt.keineMac:
    case PcArt.nichtVorgemerkt:
    case PcArt.vorgemerkt:
    case PcArt.bereitZumSichern:
    case PcArt.abweichung:
    case PcArt.fehler:
      break;
  }
  if (p.ablaufLaeuft) return const [bearbeiten]; // „Abbrechen“ steht im Kasten beim Stand
  final PcKnopf? gross = switch (art) {
    PcArt.bereitZumSichern => e.kannSichern ? const PcKnopf(PcAktion.starten, 'Sicherung starten', haupt: true) : null,
    PcArt.abweichung || PcArt.fehler => e.kannSichern ? const PcKnopf(PcAktion.erneutStarten, 'Erneut starten', haupt: true) : null,
    _ =>
      e.kannAblauf
          ? const PcKnopf(
              PcAktion.ablaufStarten,
              'Sicherung starten',
              haupt: true,
              hinweis: 'Macht alles der Reihe nach: vorbereiten, prüfen, vormerken, vom Netz starten, sichern',
            )
          : null,
  };
  return [
    ?gross,
    if (art == PcArt.keineMac) const PcKnopf(PcAktion.macEintragen, 'MAC-Adresse eintragen'),
    bearbeiten,
  ];
}

/// Die Einzelknoepfe unter „Technik“ (eingeklappt): was „Sicherung starten“
/// sonst selbst der Reihe nach erledigt. Leer, solange gesichert wird oder
/// ein Ablauf laeuft.
List<PcKnopf> technikKnoepfeFuer(Pc p, Einrichtung e, {DateTime? jetzt}) {
  final art = pcStand(p).art;
  if (art == PcArt.laeuft || p.ablaufLaeuft) return const [];
  final vorher = art == PcArt.nichtVorgemerkt || art == PcArt.keineMac;
  final hatMac = p.mac != null && p.mac!.isNotEmpty;
  return [
    if (vorher && e.kannVormerken && hatMac) const PcKnopf(PcAktion.vormerken, 'Sicherung vormerken'),
    if (art == PcArt.vorgemerkt && p.kannNetzstart)
      (p.agent?.netzstart?.offen(jetzt ?? DateTime.now()) ?? false)
          ? const PcKnopf(PcAktion.netzstartUnterwegs, 'Befehl ist unterwegs …', aktiv: false)
          : const PcKnopf(PcAktion.netzstart, 'PC vom Netz starten'),
    if (art == PcArt.vorgemerkt)
      const PcKnopf(PcAktion.nachsehen, 'Nachsehen', hinweis: 'Nachsehen, ob der PC schon im Sicherungs-System ist'),
    if ((vorher || art == PcArt.vorgemerkt) && e.kannSichern && p.ip != null)
      const PcKnopf(
        PcAktion.starten,
        'Nur „Sicherung starten“ (PC ist schon im Sicherungs-System)',
        hinweis: 'Nur der letzte Schritt: startet die Sicherung im Sicherungs-System, in dem der PC schon läuft',
      ),
    if (p.vorgemerkt && e.kannVormerken)
      const PcKnopf(
        PcAktion.vormerkungEntfernen,
        'Vormerkung entfernen',
        hinweis: 'Der PC startet dann wieder normal statt im Sicherungs-System',
      ),
  ];
}

/// Zeigt die Vorbereitung unter „Technik“ (Treiber, Gast-Agent, Secure Boot, BitLocker)?
bool zeigtVorbereitung(Pc p) {
  final art = pcStand(p).art;
  return (art == PcArt.nichtVorgemerkt || art == PcArt.vorgemerkt) && (p.agent?.kannVorbereiten ?? false) && !p.ablaufLaeuft;
}

/// „Als VM wiederherstellen“ und „Auf virtio umstellen“ (Block „VM im Cluster“): welche Knoepfe gelten?
({bool wiederherstellen, bool umstellen}) vmKnoepfeFuer(Pc p) => (
  wiederherstellen: p.vmid != null,
  umstellen: p.vm?.bus == 'sata',
);

/// Fuehrt die Aktionen aus: fragt vorher nach, ruft die API, zeigt das
/// Ergebnis in ganzen Saetzen und laedt die Liste neu. Heikle Aktionen (der
/// eine Knopf, neu starten, ausschalten, Eintrag loeschen, wiederherstellen,
/// umstellen) laufen ueber `heikleAktion` der Basis: mit der Karte warten sie
/// auf die E-Mail (202) und zeigen den Hinweis statt „erledigt“.
class PcAktionen extends ChangeNotifier {
  PcAktionen(this.api, this.modell);
  final SicherungenApi api;
  final PcsModell modell;

  final Set<String> _arbeitet = {};
  bool arbeitet(String id) => _arbeitet.contains(id);

  final Map<String, bool> _umstellWahl = {};
  final Set<String> _technikOffen = {};

  /// „Technik“ aufgeklappt? Bleibt beim Nachladen der Liste stehen.
  bool technikOffen(String id) => _technikOffen.contains(id);
  void technikUmschalten(String id, bool auf) => auf ? _technikOffen.add(id) : _technikOffen.remove(id);

  /// Haekchen „danach auf virtio umstellen“ je PC (Vorgabe: an).
  bool umstellGewaehlt(String id) => _umstellWahl[id] != false;
  void umstellWaehlen(String id, bool an) {
    _umstellWahl[id] = an;
    notifyListeners();
  }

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

  /// Heikle Aktion: Rueckfrage mit Folgen, dann [aktion] (mit frischer Anmeldung, falls
  /// verlangt; mit der Karte 202 → Hinweis auf die E-Mail). [aktion] liefert den Satz,
  /// der nach dem Erfolg erscheint. true = Aktion ging durch.
  Future<bool> _heikel(
    BuildContext context,
    String id, {
    required String titel,
    required String text,
    List<String> folgen = const [],
    required String ja,
    bool gefaehrlich = false,
    required Future<String> Function() aktion,
  }) async {
    var ok = false;
    try {
      final r = await heikleAktion<String>(
        context,
        titel: titel,
        zusammenfassung: text,
        folgen: folgen,
        ja: ja,
        gefaehrlich: gefaehrlich,
        aktion: (_) async {
          _arbeitet.add(id);
          notifyListeners();
          try {
            return await aktion();
          } finally {
            _arbeitet.remove(id);
            notifyListeners();
          }
        },
      );
      if (r.abgebrochen) return false;
      if (r.erledigt) {
        ok = true;
        final m = r.wert;
        if (m != null && m.isNotEmpty && context.mounted) zeigeMeldung(context, m);
      }
    } catch (e) {
      if (context.mounted) zeigeMeldung(context, sicherungenFehlerText(e), fehler: true);
    }
    await modell.laden();
    return ok;
  }

  /// Warnung, wenn das Abbild auf dem Netzstart-Server aelter als main ist.
  List<String> _abbildFolgen() {
    final b = modell.liste?.abbild?.bewertung;
    if (b == null || !b.veraltet) return const [];
    return [
      'Achtung: Das Abbild auf dem Netzstart-Server ist älter als der letzte Stand von sicherung/ auf main (${b.text}). Mit einem alten Abbild kann die Sicherung ein anderes VM-Format schreiben.',
    ];
  }

  /// Der eine Knopf: alles der Reihe nach.
  Future<void> ablaufStarten(BuildContext context, Pc p) async {
    final agent = p.kannNetzstart && !p.eigen;
    await _heikel(
      context,
      p.id,
      titel: 'Sicherung starten',
      text: '${p.hostname} jetzt sichern?',
      folgen: [
        ..._abbildFolgen(),
        if (agent) ...[
          'Es geht der Reihe nach: PC vorbereiten (Treiber), Secure Boot und BitLocker prüfen, vormerken, vom Netz starten und die Sicherung starten.',
          'Der PC startet dabei in etwa 2 Minuten einmal neu. Wer davorsitzt, sieht eine Warnung – bitte vorher speichern lassen.',
        ] else ...[
          'Der PC wird vorgemerkt; dann wartet es, bis er vom Netz gestartet wurde.',
          'Dieser PC hat keinen Rosenweg-Agenten: den Netzstart bitte von Hand machen (beim Einschalten F12 oder Esc, „Netzwerk“ bzw. „PXE“ wählen). Es wird dann Bescheid gesagt.',
        ],
        'Danach dauert die Sicherung mehrere Stunden; der PC muss so lange an bleiben. Die Platten werden nur gelesen.',
      ],
      ja: 'Sicherung starten',
      aktion: () async {
        await api.ablaufStarten(p.id);
        return 'Gestartet. Unter dem PC steht, wo es gerade ist.';
      },
    );
  }

  Future<void> ablaufAbbrechen(BuildContext context, Pc p) => _heikel(
    context,
    p.id,
    titel: 'Ablauf abbrechen',
    text: 'Den Ablauf für ${p.hostname} abbrechen?',
    folgen: const ['Die Vormerkung wird zurückgenommen, der PC startet danach wieder normal.'],
    ja: 'Abbrechen',
    aktion: () async {
      await api.ablaufAbbrechen(p.id);
      return 'Abgebrochen.';
    },
  );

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
    final vb = p.agent?.vorbereitung;
    if (vb?.ergebnis?.secureBoot == 'an') {
      zeigeMeldung(
        context,
        'Secure Boot ist an – der Netzstart würde von der Firmware abgewiesen. Erst im BIOS ausschalten, dann erneut vorbereiten.',
        fehler: true,
      );
      return;
    }
    final unvorbereitet = (p.agent?.kannVorbereiten ?? false) && (vb == null || vb.zustand == 'offen' || vb.zustand == 'fehler');
    final ja = await frage(
      context,
      '${p.hostname} jetzt vom Netz starten?',
      'Der PC startet in etwa 2 Minuten neu und landet im Sicherungs-System. Wer gerade am PC arbeitet, sieht eine Warnung. Bitte vorher alles speichern lassen.'
      '${unvorbereitet ? '\n\nDer PC ist noch nicht für die Sicherung vorbereitet (Treiber, Gast-Agent, Secure Boot, BitLocker). Ohne das fehlt der VM später der Gast-Agent und der Secure-Boot-Zustand ist unbekannt.' : ''}',
      ja: 'Vom Netz starten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      await api.netzstart(p.id);
      return 'Befehl gesendet. Der PC holt ihn gleich ab und startet nach etwa 2 Minuten neu.';
    });
  }

  Future<void> vorbereiten(BuildContext context, Pc p) async {
    final ja = await frage(
      context,
      '${p.hostname} für die Sicherung vorbereiten?',
      'Der PC spielt alle virtio-Treiber und den QEMU-Gast-Agenten ein (beim ersten Mal lädt er rund 840 MB vom Netzstart-Server, das kann einige Minuten dauern) und meldet Secure Boot und BitLocker. Der PC startet dabei nicht neu.',
      ja: 'Vorbereiten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      await api.vorbereiten(p.id);
      return 'Befehl gesendet. Der PC holt ihn gleich ab; das Ergebnis erscheint hier.';
    });
  }

  Future<void> nachsehen(BuildContext context, Pc p) async {
    modell.nachsehenFuer(p.id);
    await _tun(context, p.id, () async => null);
  }

  /// Nur der letzte Schritt (POST …/start): der PC ist schon im Sicherungs-System.
  Future<void> starten(BuildContext context, Pc p, {required String ns}) async {
    final nummer = p.vmid != null ? 'VM ${p.vmid}' : 'die nächste freie Nummer ab 9001';
    final warn = _abbildFolgen();
    final ja = await frage(
      context,
      '${p.hostname} jetzt sichern?',
      'Gesichert wird jede eingebaute Platte als Sicherung mit $nummer im Bereich $ns. Die Platten werden nur gelesen, nie verändert. Es dauert mehrere Stunden; der PC muss so lange an bleiben.'
      '${warn.isEmpty ? '' : '\n\n${warn.first}'}',
      ja: 'Sicherung starten',
    );
    if (!ja || !context.mounted) return;
    await _tun(context, p.id, () async {
      final r = await api.starten(p.id);
      modell.nichtMehrNachsehen(p.id);
      return 'Gestartet${r.vmid == null ? '' : ' (VM ${r.vmid})'}. ${r.vormerkungAusgetragen ? 'Die Vormerkung ist entfernt; ein späterer Neustart startet den PC wieder normal.' : 'Die Vormerkung konnte noch nicht entfernt werden; das wird von selbst weiter versucht.'}';
    });
  }

  Future<void> fernbedienen(BuildContext context, Pc p, {required bool neustart}) => _heikel(
    context,
    p.id,
    titel: neustart ? 'PC neu starten' : 'PC ausschalten',
    text: neustart ? '${p.hostname} jetzt neu starten?' : '${p.hostname} jetzt ausschalten?',
    folgen: [
      neustart
          ? 'Die Sicherung ist abgeschlossen. Der PC startet neu und kommt in sein normales Programm zurück (zum Beispiel Windows).'
          : 'Die Sicherung ist abgeschlossen. Der PC schaltet sich ganz aus; zum Einschalten muss jemand den Ein/Aus-Knopf am PC drücken.',
    ],
    ja: neustart ? 'Neu starten' : 'Ausschalten',
    aktion: () async {
      neustart ? await api.neustarten(p.id) : await api.ausschalten(p.id);
      modell.nichtMehrNachsehen(p.id);
      return neustart ? 'Der PC startet in wenigen Sekunden neu.' : 'Der PC schaltet sich in wenigen Sekunden aus.';
    },
  );

  /// „Als VM wiederherstellen“: neueste Sicherung als VM im Cluster.
  Future<void> wiederherstellen(BuildContext context, Pc p) {
    final umst = umstellGewaehlt(p.id) && modell.einrichtung.kannUmstellen;
    return _heikel(
      context,
      p.id,
      titel: 'Als VM wiederherstellen',
      text: 'Die neueste Sicherung von ${p.hostname} (VM ${p.vmid}) als VM im Cluster wiederherstellen?',
      folgen: [
        'Die VM bekommt eine neue MAC-Adresse (nie die des PCs) und ein verbundenes Netz, machine pc-q35-11.1 und eine EFI-Disk passend zu Secure Boot am PC.',
        'Der Restore dauert je nach Grösse Stunden.',
        if (umst) 'Danach wird die VM gestartet und von SATA auf virtio umgestellt (mit Rückfall auf SATA).',
      ],
      ja: 'Wiederherstellen',
      aktion: () async {
        final r = await api.wiederherstellen(p.id, umstellen: umst);
        return 'Gestartet: VM ${r.vmid} auf ${r.knoten}${r.umstellen ? ', danach Umstellung auf virtio' : ''}.';
      },
    );
  }

  Future<void> umstellen(BuildContext context, Pc p) => _heikel(
    context,
    p.id,
    titel: 'Auf virtio umstellen',
    text: 'VM ${p.vm?.vmid ?? ''} von SATA auf virtio umstellen?',
    folgen: const [
      'Die VM wird dazu gestartet und einmal neu gestartet; Windows muss hochkommen (QEMU-Gast-Agent nötig).',
      'Kommt es nicht hoch, geht es von selbst zurück auf SATA. Das dauert etwa 10 bis 20 Minuten.',
    ],
    ja: 'Umstellen',
    aktion: () async {
      final r = await api.umstellen(p.id, vmid: p.vm?.vmid);
      return 'Umstellung gestartet (VM ${r.vmid} auf ${r.knoten}).';
    },
  );

  /// true = Eintrag ist weg (nicht: wartet auf die E-Mail).
  Future<bool> loeschen(BuildContext context, Pc p) => _heikel(
    context,
    p.id,
    titel: 'Eintrag löschen',
    text: 'Eintrag „${p.hostname}“ löschen?',
    folgen: const ['Der PC selbst und seine Sicherungen auf dem Backup-Server bleiben unberührt. Nur der Eintrag und der Verlauf hier verschwinden.'],
    ja: 'Löschen',
    gefaehrlich: true,
    aktion: () async {
      await api.pcLoeschen(p.id);
      return 'Eintrag gelöscht.';
    },
  );

  /// Ausfuehren, was ein Knopf sagt. [bearbeiten] oeffnet die Eingabeseite.
  Future<void> ausfuehren(BuildContext context, PcAktion a, Pc p, {required VoidCallback bearbeiten}) {
    switch (a) {
      case PcAktion.macEintragen:
      case PcAktion.bearbeiten:
        bearbeiten();
        return Future.value();
      case PcAktion.ablaufStarten:
        return ablaufStarten(context, p);
      case PcAktion.ablaufAbbrechen:
        return ablaufAbbrechen(context, p);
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
      case PcAktion.starten:
      case PcAktion.erneutStarten:
        return starten(context, p, ns: modell.liste?.ns ?? 'Rosenweg9/pc');
      case PcAktion.neustarten:
        return fernbedienen(context, p, neustart: true);
      case PcAktion.ausschalten:
        return fernbedienen(context, p, neustart: false);
      case PcAktion.wiederherstellen:
        return wiederherstellen(context, p);
      case PcAktion.umstellen:
        return umstellen(context, p);
    }
  }
}
