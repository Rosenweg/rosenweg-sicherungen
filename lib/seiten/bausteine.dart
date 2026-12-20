// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../aktionen.dart';
import '../sicherungen.dart';
import '../texte.dart';

StatusArt artZu(PcArt a) => switch (a) {
  PcArt.erfolg => StatusArt.gut,
  PcArt.abweichung || PcArt.fehler => StatusArt.schlecht,
  PcArt.bereitZumSichern || PcArt.laeuft || PcArt.vorgemerkt => StatusArt.info,
  PcArt.keineMac || PcArt.nichtVorgemerkt => StatusArt.grau,
};

/// Stand und naechster Schritt eines PCs, mit allen Einzelheiten. Ohne Knoepfe,
/// ausser [aktionen] und [einrichtung] sind gesetzt: dann auch der Kasten des
/// Ablaufs „Sicherung starten“ (mit „Abbrechen“), „Technik“ (die Einzelknoepfe,
/// eingeklappt) und die VM im Cluster – wie auf sicherungen.html.
class StandAnzeige extends StatelessWidget {
  const StandAnzeige({super.key, required this.pc, this.ausfuehrlich = true, this.aktionen, this.einrichtung});
  final Pc pc;

  /// false: nur Marke und „Schritt n von 6“ (Liste).
  final bool ausfuehrlich;
  final PcAktionen? aktionen;
  final Einrichtung? einrichtung;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final stand = pcStand(pc);
    final art = stand.art;
    final s = stand.status;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final fortschritt = fortschrittText(s);
    final laufSchrittText = laufSchritt(s);
    final auto = autoText(pc, art);
    final ablaufLaeuft = pc.ablaufLaeuft;
    final netz = art == PcArt.vorgemerkt && !ablaufLaeuft ? netzstartText(pc, DateTime.now()) : '';

    Widget zeile(String text, {TextStyle? stil}) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: stil ?? klein),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pc.ablauf != null) AblaufKasten(pc: pc, aktionen: ausfuehrlich ? aktionen : null, kurz: !ausfuehrlich),
        // Solange der Ablauf laeuft, sagt der Kasten darueber, wo er steht („nicht vorgemerkt“ verwirrt nur).
        if (!ablaufLaeuft || art == PcArt.laeuft)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusSchild(standKurz(art), art: artZu(art)),
              Text(schrittTitel(art), style: t.labelLarge),
            ],
          ),
        if (art == PcArt.laeuft) ...[
          if (laufSchrittText != null) zeile(laufSchrittText) else zeile('startet …'),
          if (s?.anteil != null) ...[
            const SizedBox(height: 6),
            LinearProgressIndicator(value: s!.anteil, minHeight: 6, semanticsLabel: 'Fortschritt der Sicherung'),
            if (fortschritt != null) zeile(fortschritt),
          ],
          if (pc.lauf?.fortschritt != null) FortschrittAnzeige(pc.lauf!.fortschritt!),
          if (pc.live != null && !pc.live!.erreichbar)
            zeile('Gerade keine Verbindung zum PC', stil: klein?.copyWith(color: RosenwegFarben.warnung)),
        ],
        if (ausfuehrlich) ...[
          if (!ablaufLaeuft) zeile(schrittErklaerung(pc, art)),
          if (art == PcArt.bereitZumSichern && s != null && s.platten.isNotEmpty)
            zeile(
              'Platten: ${[for (final p in s.platten) '${p.name}${p.groesse == null ? '' : ' ${groessenText(p.groesse)}'}${p.modell == null || p.modell!.isEmpty ? '' : ' (${p.modell})'}${p.nurGelesen == false ? ' – NICHT schreibgeschützt!' : ''}'].join(', ')}',
            ),
          if (art == PcArt.erfolg && s?.snapshot != null && s!.snapshot!.isNotEmpty) zeile('Sicherung: ${s.snapshot}'),
          if ((art == PcArt.fehler || art == PcArt.abweichung) && s?.grund != null && s!.grund!.isNotEmpty)
            zeile(s.grund!, stil: klein?.copyWith(color: f.error)),
          if (art == PcArt.erfolg && pc.vorgemerkt)
            zeile(
              'Der PC ist noch vorgemerkt – vor dem Neustart wird das automatisch bereinigt.',
              stil: klein?.copyWith(color: RosenwegFarben.warnung),
            ),
          if (art == PcArt.vorgemerkt && pc.ip == null)
            zeile(
              'Die Adresse des PCs ist noch unbekannt. Bitte unter „Eintrag bearbeiten“ von Hand eintragen.',
              stil: klein?.copyWith(color: RosenwegFarben.warnung),
            ),
          if (auto != null)
            zeile(auto, stil: klein?.copyWith(color: autoText(pc, art)!.startsWith('Der automatische') ? RosenwegFarben.warnung : null)),
          if (netz.isNotEmpty) zeile(netz),
          if (letzterLaufText(pc).isNotEmpty) zeile(letzterLaufText(pc)),
          if (letztePbsText(pc).isNotEmpty) zeile(letztePbsText(pc)),
          if (pc.live?.erreichbar == true && pc.liveAbbild != null)
            zeile(
              'Abbild im PC: ${abbildKurzText(pc.live!.status?.abbild)}${pc.liveAbbild!.veraltet ? ' – älter als main, vor dem Sichern neu bauen und ausrollen' : ''}',
              stil: pc.liveAbbild!.veraltet ? klein?.copyWith(color: RosenwegFarben.warnung, fontWeight: FontWeight.w600) : klein,
            ),
          if (aktionen != null && einrichtung != null) ...[
            VmBlock(pc: pc, einrichtung: einrichtung!, aktionen: aktionen!),
            TechnikBlock(pc: pc, einrichtung: einrichtung!, aktionen: aktionen!),
          ],
        ],
      ],
    );
  }
}

/// Balken, Dauer und „steckt vielleicht fest“.
class FortschrittAnzeige extends StatelessWidget {
  const FortschrittAnzeige(this.fortschritt, {super.key});
  final PcFortschritt fortschritt;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final warnung = fortschritt.warnung;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (fortschritt.anteil != null) ...[
            LinearProgressIndicator(
              value: fortschritt.anteil!.clamp(0.03, 1).toDouble(),
              minHeight: 8,
              borderRadius: BorderRadius.circular(4),
              color: warnung == null ? null : RosenwegFarben.warnung,
              semanticsLabel: 'Fortschritt',
            ),
            const SizedBox(height: 4),
          ],
          Text(fortschritt.text, style: t.bodySmall),
          if (warnung != null)
            Text('⚠ $warnung', style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Der Kasten „Sicherung starten“: Schrittliste, Meldung, Hinweise, „Abbrechen“.
/// [kurz]: nur Titel und Meldung (Liste auf dem Handy). Nach „fertig“ zeigt die
/// Seite den Stand der Sicherung selbst, der Kasten verschwindet.
class AblaufKasten extends StatelessWidget {
  const AblaufKasten({super.key, required this.pc, this.aktionen, this.kurz = false});
  final Pc pc;
  final PcAktionen? aktionen;
  final bool kurz;

  @override
  Widget build(BuildContext context) {
    final a = pc.ablauf;
    if (a == null) return const SizedBox.shrink();
    if (a.zustand == 'fertig' && !pc.laufAktiv) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final farbe = switch (a.zustand) {
      'fehler' => f.error,
      'fertig' => RosenwegFarben.gut,
      'abgebrochen' => f.outline,
      _ => f.primary,
    };
    Widget symbol(String z) => switch (z) {
      'fertig' => const Icon(Icons.check, size: 18, color: RosenwegFarben.gut, semanticLabel: 'fertig'),
      'laeuft' => Icon(Icons.circle, size: 12, color: f.primary, semanticLabel: 'läuft'),
      'fehler' => Icon(Icons.close, size: 18, color: f.error, semanticLabel: 'fehlgeschlagen'),
      'abgebrochen' => Icon(Icons.close, size: 18, color: f.outline, semanticLabel: 'abgebrochen'),
      'uebersprungen' => Icon(Icons.remove, size: 18, color: f.outline, semanticLabel: 'entfällt'),
      _ => Icon(Icons.radio_button_unchecked, size: 14, color: f.outline, semanticLabel: 'offen'),
    };
    final abbrechen = aktionen;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: farbe.withValues(alpha: 0.08),
          border: Border.all(color: farbe.withValues(alpha: 0.4)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ablaufTitel(a.zustand), style: t.titleSmall),
            if (a.laeuft && a.fortschritt != null) FortschrittAnzeige(a.fortschritt!),
            if (!kurz)
              for (final st in a.schritte)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      SizedBox(width: 22, child: Center(child: symbol(st.zustand))),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${st.titel}${st.zustand == 'uebersprungen' ? ' (entfällt)' : ''}${st.zustand == 'laeuft' ? ' – läuft …' : ''}',
                          style: t.bodyMedium?.copyWith(
                            color: st.zustand == 'offen' || st.zustand == 'uebersprungen'
                                ? f.outline
                                : (st.zustand == 'fehler' ? f.error : null),
                            fontWeight: st.zustand == 'fehler' ? FontWeight.w600 : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            if (a.meldung != null && a.meldung!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  a.meldung!,
                  style: t.bodyMedium?.copyWith(color: a.zustand == 'fehler' ? f.error : null, fontWeight: a.zustand == 'fehler' ? FontWeight.w600 : null),
                ),
              ),
            if (!kurz)
              for (final h in a.hinweise)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('⚠ $h', style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung)),
                ),
            if (!kurz)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '${ablaufWannText(a)}${a.laeuft ? ' · aktualisiert sich selbst' : ''}',
                  style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                ),
              ),
            if (!kurz && a.kannAbbrechen && abbrechen != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: ListenableBuilder(
                  listenable: abbrechen,
                  builder: (context, _) => Tooltip(
                    message: 'Bricht ab und nimmt die Vormerkung zurück. Geht nur, solange der PC noch nicht zum Neustart aufgefordert ist.',
                    child: OutlinedButton(
                      onPressed: abbrechen.arbeitet(pc.id) ? null : () => abbrechen.ablaufAbbrechen(context, pc),
                      child: const Text('Abbrechen'),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// „Technik“: die Einzelschritte (Vorbereiten, Vormerken, Vom Netz starten,
/// Nachsehen, Vormerkung entfernen, Nur „Sicherung starten“), eingeklappt.
class TechnikBlock extends StatelessWidget {
  const TechnikBlock({super.key, required this.pc, required this.einrichtung, required this.aktionen});
  final Pc pc;
  final Einrichtung einrichtung;
  final PcAktionen aktionen;

  @override
  Widget build(BuildContext context) {
    final knoepfe = technikKnoepfeFuer(pc, einrichtung);
    final vorb = zeigtVorbereitung(pc);
    if (knoepfe.isEmpty && !vorb) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        type: MaterialType.transparency,
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            key: PageStorageKey('technik-${pc.id}'),
            tilePadding: EdgeInsets.zero,
            childrenPadding: EdgeInsets.zero,
            dense: true,
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            initiallyExpanded: aktionen.technikOffen(pc.id),
            onExpansionChanged: (auf) => aktionen.technikUmschalten(pc.id, auf),
            title: Text('Technik', style: t.labelLarge?.copyWith(color: f.onSurfaceVariant)),
            children: [
              Text(
                'Die Einzelschritte, die „Sicherung starten“ sonst selbst der Reihe nach erledigt. Normalerweise nicht nötig.',
                style: t.bodySmall?.copyWith(color: f.onSurfaceVariant),
              ),
              if (knoepfe.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: PcKnopfReihe(pc: pc, knoepfe: knoepfe, aktionen: aktionen, bearbeiten: () {}),
                ),
              if (vorb) VorbereitungBlock(pc: pc, aktionen: aktionen),
            ],
          ),
        ),
      ),
    );
  }
}

/// „Vorbereitung“: Ergebnis von „Fuer Sicherung vorbereiten“ (Secure Boot, BitLocker, Treiber, Gast-Agent).
class VorbereitungBlock extends StatelessWidget {
  const VorbereitungBlock({super.key, required this.pc, required this.aktionen});
  final Pc pc;
  final PcAktionen aktionen;

  @override
  Widget build(BuildContext context) {
    final v = pc.agent?.vorbereitung ?? Vorbereitung.aus(const {'zustand': 'offen'});
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final art = switch (v.zustand) {
      'ok' => StatusArt.gut,
      'warnung' => StatusArt.warn,
      'fehler' => StatusArt.schlecht,
      'wartet' => StatusArt.info,
      _ => StatusArt.grau,
    };
    final erg = vorbereitungErgebnisText(v.ergebnis);
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Vorbereitung:', style: t.labelLarge),
              StatusSchild(vorbereitungTitel(v.zustand), art: art),
              if (erg.isNotEmpty) Text(erg, style: klein),
            ],
          ),
          if ((v.text ?? '').isNotEmpty || v.erledigtAm != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('${v.text ?? ''}${v.erledigtAm == null ? '' : ' (${datumZeit(v.erledigtAm)})'}', style: klein),
            ),
          for (final h in v.hinweise) Text('⚠ $h', style: t.bodySmall?.copyWith(color: RosenwegFarben.warnung)),
          if (v.zustand != 'wartet')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: ListenableBuilder(
                listenable: aktionen,
                builder: (context, _) => Tooltip(
                  message: 'Spielt auf dem PC alle virtio-Treiber und den Gast-Agenten ein und meldet Secure Boot und BitLocker. Der PC startet dabei nicht neu.',
                  child: OutlinedButton(
                    onPressed: aktionen.arbeitet(pc.id) ? null : () => aktionen.vorbereiten(context, pc),
                    child: Text(v.zustand == 'offen' ? 'Für Sicherung vorbereiten' : 'Erneut vorbereiten'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// „VM im Cluster“: die wiederhergestellte VM (oder die Nummer der Sicherung),
/// „Als VM wiederherstellen“ (mit Haekchen „danach auf virtio umstellen“) und
/// „Auf virtio umstellen“.
class VmBlock extends StatelessWidget {
  const VmBlock({super.key, required this.pc, required this.einrichtung, required this.aktionen});
  final Pc pc;
  final Einrichtung einrichtung;
  final PcAktionen aktionen;

  @override
  Widget build(BuildContext context) {
    final job = pc.job;
    final vm = pc.vm;
    if (pc.vmid == null && vm == null && job == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final klein = t.bodySmall?.copyWith(color: f.onSurfaceVariant);
    final kn = vmKnoepfeFuer(pc);
    final Widget inhalt;
    if (job != null && job.laeuft) {
      inhalt = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [StatusSchild('${job.artText} läuft', art: StatusArt.info), Text('VM ${job.vmid} auf ${job.knoten ?? '?'}')],
          ),
          if ((job.text ?? '').isNotEmpty) Text(job.text!, style: klein),
          Text('Aktualisiert sich selbst.', style: klein),
        ],
      );
    } else {
      inhalt = ListenableBuilder(
        listenable: aktionen,
        builder: (context, _) {
          final beschaeftigt = aktionen.arbeitet(pc.id);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(vm == null ? 'noch keine' : vmText(vm), style: vm == null ? klein : null),
              if (job != null)
                Text(
                  '${job.artText} (${datumZeit(job.beendetAm ?? job.gestartetAm)}): ${job.text ?? job.zustand}',
                  style: t.bodySmall?.copyWith(color: job.zustand == 'fehler' ? f.error : RosenwegFarben.gut),
                ),
              if (job != null)
                for (final h in job.hinweise) Text('· $h', style: klein),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (kn.wiederherstellen)
                    if (!einrichtung.kannWiederherstellen)
                      Text('Wiederherstellen noch nicht eingerichtet (siehe Hinweis oben).', style: klein)
                    else ...[
                      if (einrichtung.kannUmstellen)
                        Tooltip(
                          message: 'Nach dem Restore startet Windows, richtet den virtio-Treiber ein und die Platten werden auf virtio-scsi umgehängt (mit Rückfall auf SATA)',
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Checkbox(
                                visualDensity: VisualDensity.compact,
                                value: aktionen.umstellGewaehlt(pc.id),
                                onChanged: (v) => aktionen.umstellWaehlen(pc.id, v ?? false),
                              ),
                              const Flexible(child: Text('danach auf virtio umstellen')),
                            ],
                          ),
                        ),
                      Tooltip(
                        message: 'Legt aus der neuesten Sicherung eine VM an (neue MAC, machine pc-q35-11.1, EFI-Disk nach Secure Boot am PC)',
                        child: OutlinedButton(
                          onPressed: beschaeftigt ? null : () => aktionen.wiederherstellen(context, pc),
                          child: const Text('Als VM wiederherstellen'),
                        ),
                      ),
                    ],
                  if (kn.umstellen && einrichtung.kannUmstellen)
                    Tooltip(
                      message: 'Hängt die Platten von SATA auf virtio-scsi um; die VM wird dazu neu gestartet. Bei Misserfolg zurück auf SATA.',
                      child: OutlinedButton(
                        onPressed: beschaeftigt ? null : () => aktionen.umstellen(context, pc),
                        child: const Text('Auf virtio umstellen'),
                      ),
                    ),
                ],
              ),
            ],
          );
        },
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.only(top: 8),
        decoration: BoxDecoration(border: Border(top: BorderSide(color: f.outlineVariant))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('VM im Cluster', style: t.labelLarge),
            const SizedBox(height: 2),
            inhalt,
          ],
        ),
      ),
    );
  }
}

/// Stand des Abbilds auf dem Netzstart-Server (CT 135) gegen main: eine Zeile,
/// antippen zeigt die Einzelheiten. Von selbst offen nur, wenn es veraltet ist.
class AbbildKarte extends StatefulWidget {
  const AbbildKarte(this.abbild, {super.key});
  final AbbildStand? abbild;

  @override
  State<AbbildKarte> createState() => _AbbildKarteState();
}

class _AbbildKarteState extends State<AbbildKarte> {
  /// null: noch nicht angetippt.
  bool? _offen;

  @override
  Widget build(BuildContext context) {
    final a = widget.abbild;
    if (a == null) return const SizedBox.shrink();
    final v = a.version;
    final art = switch (a.bewertung.stufe) {
      'warnung' => HinweisArt.warnung,
      'ok' => HinweisArt.gut,
      _ => HinweisArt.info,
    };
    final stand = v == null ? 'kein Stand bekannt' : abbildKurzText(v);
    final soll = a.sollKurz == null ? '' : ' · letzter Stand von sicherung/ auf main: ${a.sollKurz}${a.sollTitel == null ? '' : ' „${a.sollTitel}“'}';
    final warnt = a.bewertung.stufe == 'warnung';
    final offen = _offen ?? warnt;
    final farbe = switch (a.bewertung.stufe) {
      'warnung' => RosenwegFarben.warnung,
      'ok' => RosenwegFarben.gut,
      _ => Theme.of(context).colorScheme.outline,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          type: MaterialType.transparency,
          child: Semantics(
            button: true,
            expanded: offen,
            child: InkWell(
              onTap: () => setState(() => _offen = !offen),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Row(
                  children: [
                    Icon(warnt ? Icons.warning_amber : (a.bewertung.stufe == 'ok' ? Icons.check_circle_outline : Icons.info_outline), color: farbe, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('Abbild auf dem Netzstart-Server${warnt ? ': veraltet' : (a.bewertung.stufe == 'ok' ? ': aktuell' : '')}'),
                    ),
                    Icon(offen ? Icons.expand_less : Icons.expand_more, semanticLabel: offen ? 'einklappen' : 'ausklappen'),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (offen) WarnKarte(art: art, text: '$stand$soll${a.bewertung.text.isEmpty ? '' : '\n${a.bewertung.text}'}'),
      ],
    );
  }
}

/// Die Knoepfe eines PCs. [nurHaupt]: nur der eine naechste Schritt (Liste).
class PcKnoepfe extends StatelessWidget {
  const PcKnoepfe({
    super.key,
    required this.pc,
    required this.einrichtung,
    required this.aktionen,
    required this.bearbeiten,
    this.nurHaupt = false,
    this.senkrecht = false,
  });
  final Pc pc;
  final Einrichtung einrichtung;
  final PcAktionen aktionen;
  final VoidCallback bearbeiten;
  final bool nurHaupt;

  /// Untereinander, rechtsbuendig (Aktionsspalte der Tabelle).
  final bool senkrecht;

  @override
  Widget build(BuildContext context) {
    var liste = knoepfeFuer(pc, einrichtung);
    if (nurHaupt) {
      liste = [
        for (final k in liste)
          if (k.haupt || !k.aktiv) k,
      ].take(1).toList();
    }
    if (liste.isEmpty) return const SizedBox.shrink();
    return PcKnopfReihe(pc: pc, knoepfe: liste, aktionen: aktionen, bearbeiten: bearbeiten, senkrecht: senkrecht);
  }
}

/// Eine Reihe Knoepfe zu einem PC: der Hauptknopf gross und farbig, die anderen umrandet.
class PcKnopfReihe extends StatelessWidget {
  const PcKnopfReihe({super.key, required this.pc, required this.knoepfe, required this.aktionen, required this.bearbeiten, this.senkrecht = false});
  final Pc pc;
  final List<PcKnopf> knoepfe;
  final PcAktionen aktionen;
  final VoidCallback bearbeiten;
  final bool senkrecht;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: aktionen,
    builder: (context, _) {
      final beschaeftigt = aktionen.arbeitet(pc.id);
      Widget knopf(PcKnopf k) {
        final an = k.aktiv && !beschaeftigt ? () => aktionen.ausfuehren(context, k.aktion, pc, bearbeiten: bearbeiten) : null;
        final b = k.haupt
            ? FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(0, 48)), onPressed: an, child: Text(k.text))
            : OutlinedButton(onPressed: an, child: Text(k.text));
        return k.hinweis == null ? b : Tooltip(message: k.hinweis!, child: b);
      }

      if (senkrecht) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final k in knoepfe)
              Padding(padding: const EdgeInsets.only(bottom: 8), child: knopf(k)),
          ],
        );
      }
      return Wrap(spacing: 8, runSpacing: 8, children: [for (final k in knoepfe) knopf(k)]);
    },
  );
}

/// Was an der Einrichtung des Servers fehlt: was geht deshalb nicht, wer richtet
/// es ein. Die Namen der fehlenden Einstellungen stehen nur unter
/// „Einzelheiten für die Technik“.
class EinrichtungsHinweise extends StatelessWidget {
  const EinrichtungsHinweise(this.hinweise, {super.key});
  final List<EinrichtungsHinweis> hinweise;

  @override
  Widget build(BuildContext context) {
    if (hinweise.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final h in hinweise)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                WarnKarte(titel: h.titel, text: 'Was deshalb nicht geht: ${h.folge}\nWer es einrichtet: ${h.wer}'),
                if (h.fehlt.isNotEmpty)
                  Material(
                    type: MaterialType.transparency,
                    child: Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text('Einzelheiten für die Technik', style: t.bodySmall?.copyWith(color: f.onSurfaceVariant)),
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: SelectableText(h.fehlt.join('\n'), style: t.bodySmall),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
