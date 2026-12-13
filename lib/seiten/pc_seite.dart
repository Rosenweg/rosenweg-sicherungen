// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../aktionen.dart';
import '../pcs_modell.dart';
import '../sicherungen.dart';
import 'bausteine.dart';
import 'pc_bearbeiten.dart';

/// Ein PC mit allem: Stand, Schritt, alle Knoepfe, Angaben zum Eintrag.
/// Fragt weiter nach, solange sie offen ist.
class PcSeite extends StatefulWidget {
  const PcSeite({super.key, required this.modell, required this.aktionen, required this.id});
  final PcsModell modell;
  final PcAktionen aktionen;
  final String id;

  @override
  State<PcSeite> createState() => _PcSeiteState();
}

class _PcSeiteState extends State<PcSeite> {
  @override
  void initState() {
    super.initState();
    widget.modell.beobachten();
  }

  @override
  void dispose() {
    widget.modell.ruhen();
    super.dispose();
  }

  Future<void> _bearbeiten(Pc p) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PcBearbeiten(api: widget.aktionen.api, pc: p),
      ),
    );
    if (ok == true) await widget.modell.laden();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.modell,
    builder: (context, _) {
      final p = widget.modell.pc(widget.id);
      return Scaffold(
        appBar: AppBar(title: Text(p?.hostname ?? 'PC')),
        body: p == null
            ? const Center(
                child: Padding(padding: EdgeInsets.all(24), child: Text('Diesen PC gibt es nicht mehr.')),
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Abschnitt(
                        titel: 'Stand',
                        symbol: Icons.backup_outlined,
                        kind: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StandAnzeige(pc: p, aktionen: widget.aktionen, einrichtung: widget.modell.einrichtung),
                            const SizedBox(height: 12),
                            PcKnoepfe(
                              pc: p,
                              einrichtung: widget.modell.einrichtung,
                              aktionen: widget.aktionen,
                              bearbeiten: () => _bearbeiten(p),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Abschnitt(
                        titel: 'Eintrag',
                        symbol: Icons.computer_outlined,
                        aktion: TextButton(onPressed: () => _bearbeiten(p), child: const Text('Bearbeiten')),
                        kind: _Angaben(pc: p),
                      ),
                      if (p.eigen) ...[
                        const SizedBox(height: 12),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                            onPressed: () async {
                              final weg = await widget.aktionen.loeschen(context, p);
                              if (weg && context.mounted) Navigator.of(context).pop();
                            },
                            icon: const Icon(Icons.delete_outline),
                            label: const Text('PC-Eintrag löschen'),
                          ),
                        ),
                        Text(
                          'Löschen geht nur, wenn keine Sicherung läuft und der PC nicht vorgemerkt ist. Die Sicherungen auf dem Backup-Server bleiben.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      );
    },
  );
}

class _Angaben extends StatelessWidget {
  const _Angaben({required this.pc});
  final Pc pc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget zeile(String name, String wert) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 150,
            child: Text(name, style: t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          Expanded(child: SelectableText(wert, style: t.bodyMedium)),
        ],
      ),
    );
    final quelle = switch (pc.macQuelle) {
      'unifi' => ' (aus dem Netzwerk gelesen)',
      'station' => ' (von der Station)',
      _ => '',
    };
    return Column(
      children: [
        zeile('Name', pc.hostname + (pc.eigen ? ' (von Hand eingetragen)' : '')),
        zeile('MAC-Adresse', pc.mac == null ? 'fehlt noch' : '${pc.macAnzeige}$quelle'),
        zeile('Adresse', pc.ip == null ? 'unbekannt' : '${pc.ip}${pc.ipQuelle == 'eingetragen' ? ' (von Hand eingetragen)' : ''}'),
        if (pc.vmid != null) zeile('VM-Nummer', '${pc.vmid}'),
        if (pc.standort != null) zeile('Standort', pc.standort!),
        if (pc.haus != null) zeile('Haus', pc.haus!),
      ],
    );
  }
}
