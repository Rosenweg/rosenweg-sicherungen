// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../aktionen.dart';
import '../pcs_modell.dart';
import '../sicherungen.dart';
import '../texte.dart';
import 'bausteine.dart';
import 'pc_bearbeiten.dart';
import 'pc_seite.dart';

/// Geschieht bei diesem PC gerade etwas (auch: Ablauf „Sicherung starten“ läuft)?
bool _geschieht(Pc p) => pcStand(p).art.aktiv || p.imGang;

/// Die PCs: Handy als Karten, Desktop als Tabelle (RosenwegListe der Basis).
/// Fragt alle 10 Sekunden nach, solange etwas geschieht und die Seite zu sehen ist.
class PcsSeite extends StatefulWidget {
  const PcsSeite({super.key, required this.modell, required this.aktionen});
  final PcsModell modell;
  final PcAktionen aktionen;

  @override
  State<PcsSeite> createState() => _PcsSeiteState();
}

class _PcsSeiteState extends State<PcsSeite> {
  PcsModell get _m => widget.modell;

  // Desktop (wie die Webseite): Suchfeld und Haken „nur vorgemerkte / laufende“
  String _suche = '';
  bool _nurAktive = false;

  late final _liste = ListenSteuerung<Pc>.lokal(
    alle: () async => _m.pcs,
    suchText: (p) => '${p.hostname} ${p.mac ?? ''} ${p.ip ?? ''} ${p.standort ?? ''} ${p.haus ?? ''}',
    schluessel: (p) => p.id,
    sortierung: const ListenSortierung('stand'),
    filter: [ListenFilter(id: 'aktiv', titel: 'Nur wo etwas geschieht', passt: _geschieht)],
    sortierer: {
      'name': (a, b) => a.hostname.toLowerCase().compareTo(b.hostname.toLowerCase()),
      // Wo etwas geschieht, steht oben.
      'stand': (a, b) {
        final x = (_geschieht(a) ? 0 : 1).compareTo(_geschieht(b) ? 0 : 1);
        return x != 0 ? x : a.hostname.toLowerCase().compareTo(b.hostname.toLowerCase());
      },
    },
  );

  @override
  void initState() {
    super.initState();
    _m.addListener(_geaendert);
    _m.beobachten();
    _m.laden(); // frisch beim Oeffnen
  }

  void _geaendert() {
    if (!mounted) return;
    setState(() {});
    if (_m.geladen) _liste.neuLaden();
  }

  @override
  void dispose() {
    _m.removeListener(_geaendert);
    _m.ruhen();
    _liste.dispose();
    super.dispose();
  }

  Future<void> _oeffnen(Pc p) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => PcSeite(modell: _m, aktionen: widget.aktionen, id: p.id),
    ),
  );

  Future<void> _bearbeiten(Pc? p) async {
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PcBearbeiten(api: widget.aktionen.api, pc: p),
      ),
    );
    if (ok == true) await _m.laden();
  }

  @override
  Widget build(BuildContext context) {
    if (!_m.geladen) {
      return Scaffold(
        body: _m.fehler != null
            ? FehlerAnzeige(text: sicherungenFehlerText(_m.fehler!), nochmals: _m.laden)
            : const LadeAnzeige(text: 'PCs werden geladen …'),
      );
    }
    return LayoutBuilder(builder: (context, c) => Fensterklasse.ausBreite(c.maxWidth).istBreit ? _desktop(context) : _handy(context));
  }

  /// Desktop wie sicherungen.html: Hinweise, Abbild-Stand, Filterleiste, Tabelle mit allem je PC.
  Widget _desktop(BuildContext context) {
    final einr = _m.einrichtung;
    final stand = _m.stand;
    final q = _suche.trim().toLowerCase();
    final alle = _m.pcs;
    final sicht =
        [
          for (final p in alle)
            if ((q.isEmpty || [p.hostname, p.mac, p.ip, p.standort].any((v) => v != null && v.toLowerCase().contains(q))) &&
                (!_nurAktive || _geschieht(p)))
              p,
        ]..sort((a, b) {
          // Wo etwas geschieht, steht oben.
          final x = (_geschieht(a) ? 0 : 1).compareTo(_geschieht(b) ? 0 : 1);
          return x != 0 ? x : a.hostname.toLowerCase().compareTo(b.hostname.toLowerCase());
        });
    final f = Theme.of(context).colorScheme;
    return Scaffold(
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_m.fehler != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: WarnKarte(art: HinweisArt.fehler, text: 'Aktualisieren ging nicht: ${sicherungenFehlerText(_m.fehler!)}'),
                ),
              EinrichtungsHinweise(_m.liste!.hinweise),
              if (_m.abbild != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: AbbildKarte(_m.abbild)),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Beim PC auf „Sicherung starten“ klicken: es geht alles der Reihe nach (vorbereiten, prüfen, vormerken, vom Netz starten, sichern). '
                  'Der PC startet dabei einmal neu. Die Sicherung dauert Stunden, der PC muss so lange an bleiben. '
                  'Sie läuft im Bereich „${_m.liste!.ns}“ des Backup-Servers.${stand == null ? '' : ' Stand ${uhrzeit(stand)} Uhr.'}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: f.onSurfaceVariant),
                ),
              ),
              FilterLeiste(
                suche: _suche,
                onSuche: (v) => setState(() => _suche = v),
                suchHinweis: 'Rechner suchen …',
                chips: const [FilterChipEintrag(id: 'aktiv', titel: 'nur vorgemerkte / laufende')],
                gewaehlteChips: {if (_nurAktive) 'aktiv'},
                onChip: (_) => setState(() => _nurAktive = !_nurAktive),
                zaehler: '${sicht.length} von ${alle.length}',
                onNeuLaden: _m.laden,
                aktionen: [
                  FilledButton.icon(onPressed: () => _bearbeiten(null), icon: const Icon(Icons.add), label: const Text('PC hinzufügen')),
                ],
              ),
              const SizedBox(height: 8),
              RosenwegTabelle<Pc>(
                eintraege: sicht,
                leerText: 'Keine Rechner gefunden.',
                leerSymbol: Icons.computer_outlined,
                sortWert: {'name': (p) => p.hostname.toLowerCase()},
                aktionen: (p) => [
                  if (p.eigen)
                    TabellenAktion(
                      titel: 'PC-Eintrag löschen',
                      symbol: Icons.delete_outline,
                      gefaehrlich: true,
                      aufruf: () => widget.aktionen.loeschen(context, p),
                    ),
                ],
                spalten: [
                  ListenSpalte(
                    id: 'name',
                    titel: 'Rechner',
                    flex: 3,
                    sortierbar: true,
                    zelle: (c, p) => _NameZelle(pc: p),
                  ),
                  ListenSpalte(
                    id: 'adresse',
                    titel: 'MAC / Adresse',
                    flex: 2,
                    zelle: (c, p) => _AdressZelle(pc: p),
                  ),
                  ListenSpalte(
                    id: 'stand',
                    titel: 'Stand',
                    flex: 6,
                    zelle: (c, p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: StandAnzeige(pc: p, aktionen: widget.aktionen, einrichtung: einr),
                    ),
                  ),
                  ListenSpalte(
                    id: 'aktion',
                    titel: 'Aktion',
                    breite: 230,
                    rechts: true,
                    zelle: (c, p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: PcKnoepfe(
                        pc: p,
                        einrichtung: einr,
                        aktionen: widget.aktionen,
                        bearbeiten: () => _bearbeiten(p),
                        senkrecht: true,
                      ),
                    ),
                  ),
                ],
                kachel: (c, p) => _kachel(p),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _kachel(Pc p) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _NameZelle(pc: p),
        const SizedBox(height: 6),
        StandAnzeige(pc: p, ausfuehrlich: false),
        const SizedBox(height: 8),
        PcKnoepfe(pc: p, einrichtung: _m.einrichtung, aktionen: widget.aktionen, bearbeiten: () => _bearbeiten(p), nurHaupt: true),
      ],
    ),
  );

  /// Handy: App-Layout (Karten), unveraendert.
  Widget _handy(BuildContext context) {
    final einr = _m.einrichtung;
    final stand = _m.stand;
    return Scaffold(
      body: RosenwegListe<Pc>(
        steuerung: _liste,
        suchHinweis: 'PC, Adresse oder Standort',
        leerText: 'Noch keine PCs. Mit „PC eintragen“ kommt einer dazu.',
        leerSymbol: Icons.computer_outlined,
        antippen: _oeffnen,
        kopf: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_m.fehler != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Hinweis('Aktualisieren ging nicht: ${sicherungenFehlerText(_m.fehler!)}', art: HinweisArt.fehler),
                ),
              EinrichtungsHinweise(_m.liste!.hinweise),
              if (_m.abbild != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: AbbildKarte(_m.abbild)),
              Text(
                'Sicherungen laufen im Bereich „${_m.liste!.ns}“ des Backup-Servers.${stand == null ? '' : ' Stand ${uhrzeit(stand)} Uhr.'}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ],
          ),
        ),
        spalten: [
          ListenSpalte(
            id: 'name',
            titel: 'PC',
            flex: 3,
            sortierbar: true,
            zelle: (c, p) => _NameZelle(pc: p),
          ),
          ListenSpalte(
            id: 'adresse',
            titel: 'Adresse',
            flex: 2,
            zelle: (c, p) => _AdressZelle(pc: p),
          ),
          ListenSpalte(
            id: 'stand',
            titel: 'Stand',
            flex: 5,
            sortierbar: true,
            zelle: (c, p) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: StandAnzeige(pc: p, ausfuehrlich: false),
            ),
          ),
          ListenSpalte(
            id: 'aktion',
            titel: 'Nächster Schritt',
            breite: 210,
            zelle: (c, p) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: PcKnoepfe(pc: p, einrichtung: einr, aktionen: widget.aktionen, bearbeiten: () => _bearbeiten(p), nurHaupt: true),
            ),
          ),
        ],
        kachel: (context, p) => _kachel(p),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _bearbeiten(null),
        icon: const Icon(Icons.add),
        label: const Text('PC eintragen'),
      ),
    );
  }
}

class _NameZelle extends StatelessWidget {
  const _NameZelle({required this.pc});
  final Pc pc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final rest = [
      pc.role == 'windows' ? 'Windows' : (pc.role == 'eigen' ? 'ohne Station' : pc.role),
      if (pc.haus != null) 'Haus ${pc.haus}',
      if (pc.standort != null) pc.standort,
      if (pc.vmid != null) 'VM ${pc.vmid}',
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(pc.hostname, style: t.titleSmall, overflow: TextOverflow.ellipsis),
            ),
            if (pc.eigen) ...[const SizedBox(width: 6), const StatusSchild('eigener Eintrag')],
          ],
        ),
        if (rest.isNotEmpty) Text(rest, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
      ],
    );
  }
}

class _AdressZelle extends StatelessWidget {
  const _AdressZelle({required this.pc});
  final Pc pc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(pc.ip == null ? 'keine Adresse' : '${pc.ip}${pc.ipQuelle == 'eingetragen' ? ' (von Hand)' : ''}', style: t.bodySmall),
        Text(pc.mac == null ? 'MAC fehlt' : pc.macAnzeige, style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
      ],
    );
  }
}
