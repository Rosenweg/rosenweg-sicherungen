// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../sicherungen.dart';
import '../texte.dart';
import 'bausteine.dart';

/// Was auf dem Backup-Server liegt: je Bereich die Gruppen (VM, Container,
/// Host) mit letzter Sicherung, Anzahl, Grösse und Prüfung; Warnungen oben.
/// Nur lesend.
class PbsSeite extends StatefulWidget {
  const PbsSeite({super.key, required this.api});
  final SicherungenApi api;

  @override
  State<PbsSeite> createState() => _PbsSeiteState();
}

class _PbsSeiteState extends State<PbsSeite> {
  PbsUebersicht? _pbs;
  bool _frisch = false;

  late final _liste = ListenSteuerung<PbsEintrag>.lokal(
    alle: () async {
      try {
        final p = await widget.api.pbs(frisch: _frisch);
        _frisch = false;
        if (mounted) setState(() => _pbs = p);
        return p.eintraege;
      } catch (e) {
        _frisch = false;
        if (mounted) setState(() => _pbs = null);
        throw ApiFehler(502, sicherungenFehlerText(e));
      }
    },
    suchText: (e) => '${e.bereich.ns} ${e.gruppe.kennung} ${e.gruppe.anzeigeName}',
    schluessel: (e) => e.schluessel,
    sortierung: const ListenSortierung('warnung'),
    filter: [ListenFilter(id: 'warnung', titel: 'Nur Warnungen', passt: (e) => e.gruppe.warnung != null)],
    sortierer: {
      'warnung': (a, b) {
        final x = (a.gruppe.warnung != null ? 0 : 1).compareTo(b.gruppe.warnung != null ? 0 : 1);
        return x != 0 ? x : a.schluessel.compareTo(b.schluessel);
      },
      'bereich': (a, b) => a.schluessel.compareTo(b.schluessel),
      'gruppe': (a, b) => a.gruppe.anzeigeName.toLowerCase().compareTo(b.gruppe.anzeigeName.toLowerCase()),
      'letzte': (a, b) => (a.gruppe.letzte ?? DateTime(1970)).compareTo(b.gruppe.letzte ?? DateTime(1970)),
    },
  );

  @override
  void dispose() {
    _liste.dispose();
    super.dispose();
  }

  Future<void> _frischLesen() {
    _frisch = true;
    return _liste.neuLaden();
  }

  Widget _marke(PbsGruppe g) => switch (g.pruefung) {
    'ok' => const StatusSchild('geprüft', art: StatusArt.gut),
    'fehler' => const StatusSchild('Prüfung fehlgeschlagen', art: StatusArt.schlecht),
    _ => const StatusSchild('nicht geprüft'),
  };

  Widget _kopf(BuildContext context) {
    final p = _pbs;
    if (p == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    if (!p.eingerichtet) {
      return EinrichtungsHinweise([
        EinrichtungsHinweis.aus({
          'titel': 'Der Backup-Server ist noch nicht angebunden',
          'folge': 'Diese Übersicht zeigt nichts vom Backup-Server.',
          'fehlt': p.fehlt,
          'wer': 'Der Administrator des Servers richtet das einmal ein; das lässt sich hier nicht anklicken.',
        }),
      ]);
    }
    final belegung = p.belegt != null && p.gesamt != null && p.gesamt! > 0
        ? 'Belegt ${groessenText(p.belegt)} von ${groessenText(p.gesamt)} (${p.belegtProzent} %) · '
        : '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          alignment: WrapAlignment.spaceBetween,
          runSpacing: 0,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  p.warnungen > 0 ? warnungenText(p.warnungen) : 'Alles aktuell',
                  style: t.headlineSmall?.copyWith(color: p.warnungen > 0 ? RosenwegFarben.warnung : RosenwegFarben.gut),
                ),
                const SizedBox(width: 8),
                Text('· ${p.gruppenZahl} Gruppen', style: t.bodyMedium?.copyWith(color: f.onSurfaceVariant)),
              ],
            ),
            TextButton.icon(onPressed: _frischLesen, icon: const Icon(Icons.refresh, size: 18), label: const Text('Neu lesen')),
          ],
        ),
        Text(
          '$belegung'
          'Stand ${datumZeit(p.stand)}${p.clusterFehler ? ' · Die Namen der Computer fehlen gerade (Proxmox nicht erreichbar)' : ''}',
          style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
        ),
        if (p.ohneSicherung.isNotEmpty) ...[
          const SizedBox(height: 8),
          Hinweis(
            '${p.ohneSicherung.length} ${p.ohneSicherung.length == 1 ? 'Computer hat' : 'Computer haben'} keine Sicherung auf dem Backup-Server: '
            '${p.ohneSicherung.map((o) => o.text).join(', ')}',
            art: HinweisArt.warnung,
          ),
        ],
        const SizedBox(height: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return RosenwegListe<PbsEintrag>(
      steuerung: _liste,
      suchHinweis: 'Gruppe, Name oder Bereich',
      leerText: 'Keine Sicherungen auf dem Backup-Server.',
      leerSymbol: Icons.dns_outlined,
      kopf: _kopf(context),
      spalten: [
        ListenSpalte(id: 'bereich', titel: 'Bereich', flex: 2, sortierbar: true, text: (e) => e.bereich.titel),
        ListenSpalte(
          id: 'gruppe',
          titel: 'Gruppe',
          flex: 3,
          sortierbar: true,
          zelle: (c, e) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(e.gruppe.kennung, style: t.titleSmall),
              if (e.gruppe.anzeigeName.isNotEmpty) Text(e.gruppe.anzeigeName, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
              if (e.gruppe.imCluster == false)
                const Padding(padding: EdgeInsets.only(top: 2), child: StatusSchild('nicht mehr im Cluster')),
            ],
          ),
        ),
        ListenSpalte(
          id: 'letzte',
          titel: 'Letzte Sicherung',
          flex: 3,
          sortierbar: true,
          zelle: (c, e) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('${datumZeit(e.gruppe.letzte)} ${alterText(e.gruppe.alterStunden)}'.trim()),
              if (e.gruppe.warnung != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: StatusSchild(e.gruppe.warnung!, art: StatusArt.warn),
                ),
            ],
          ),
        ),
        ListenSpalte(id: 'anzahl', titel: 'Anzahl', breite: 80, rechts: true, text: (e) => '${e.gruppe.anzahl}'),
        ListenSpalte(id: 'groesse', titel: 'Grösse', breite: 100, rechts: true, text: (e) => groessenText(e.gruppe.groesse)),
        ListenSpalte(
          id: 'pruefung',
          titel: 'Prüfung',
          breite: 170,
          zelle: (c, e) => Align(alignment: Alignment.centerLeft, child: _marke(e.gruppe)),
        ),
      ],
      kachel: (context, e) {
        final g = e.gruppe;
        return ListTile(
          title: Text('${g.kennung}${g.anzeigeName.isEmpty ? '' : ' · ${g.anzeigeName}'}'),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${e.bereich.titel} · ${g.anzahl}× · ${groessenText(g.groesse)}'),
              Text('Letzte: ${datumZeit(g.letzte)} ${alterText(g.alterStunden)}'.trim()),
              if (g.warnung != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: StatusSchild(g.warnung!, art: StatusArt.warn),
                ),
            ],
          ),
          isThreeLine: true,
          trailing: _marke(g),
        );
      },
    );
  }
}
