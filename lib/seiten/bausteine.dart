// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../aktionen.dart';
import '../sicherungen.dart';
import '../texte.dart';

/// Kleine farbige Marke („Bereit zum Sichern“, „3 Warnungen“).
class Marke extends StatelessWidget {
  const Marke(this.text, {super.key, this.art = HinweisArt.info, this.grau = false});
  final String text;
  final HinweisArt art;
  final bool grau;

  @override
  Widget build(BuildContext context) {
    final f = Theme.of(context).colorScheme;
    final farbe = grau
        ? f.onSurfaceVariant
        : switch (art) {
            HinweisArt.gut => RosenwegFarben.gut,
            HinweisArt.warnung => RosenwegFarben.warnung,
            HinweisArt.fehler => f.error,
            HinweisArt.info => f.primary,
          };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: farbe.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: farbe)),
    );
  }
}

HinweisArt artZu(PcArt a) => switch (a) {
  PcArt.erfolg => HinweisArt.gut,
  PcArt.abweichung || PcArt.fehler => HinweisArt.fehler,
  PcArt.bereitZumSichern || PcArt.laeuft || PcArt.vorgemerkt => HinweisArt.info,
  _ => HinweisArt.info,
};

/// Stand und naechster Schritt eines PCs, mit allen Einzelheiten. Ohne Knoepfe.
class StandAnzeige extends StatelessWidget {
  const StandAnzeige({super.key, required this.pc, this.ausfuehrlich = true});
  final Pc pc;

  /// false: nur Marke und „Schritt n von 6“ (Liste).
  final bool ausfuehrlich;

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
    final netz = art == PcArt.vorgemerkt ? netzstartText(pc, DateTime.now()) : '';

    Widget zeile(String text, {TextStyle? stil}) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(text, style: stil ?? klein),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Marke(standKurz(art), art: artZu(art), grau: art == PcArt.keineMac || art == PcArt.nichtVorgemerkt),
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
          if (pc.live != null && !pc.live!.erreichbar)
            zeile('Gerade keine Verbindung zum PC', stil: klein?.copyWith(color: RosenwegFarben.warnung)),
        ],
        if (ausfuehrlich) ...[
          zeile(schrittErklaerung(pc, art)),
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
          if (pc.live?.erreichbar == true && pc.liveAbbildVeraltet)
            zeile(
              'Das Abbild, in dem der PC läuft, ist älter als der letzte Stand auf main – vor dem Sichern neu bauen und ausrollen.',
              stil: klein?.copyWith(color: RosenwegFarben.warnung),
            ),
          if (pc.kannVorbereiten && (art == PcArt.nichtVorgemerkt || art == PcArt.vorgemerkt))
            ..._vorbereitung(context, pc.vorbereitung, klein),
          if (vmZeilen(pc).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('VM im Cluster', style: t.labelLarge),
            for (final z in vmZeilen(pc)) zeile(z),
          ],
        ],
      ],
    );
  }
}

/// Der Schritt „Für Sicherung vorbereiten“: Ergebnis des Agenten mit Hinweisen.
List<Widget> _vorbereitung(BuildContext context, Vorbereitung v, TextStyle? klein) {
  final t = Theme.of(context).textTheme;
  final art = switch (v.zustand) {
    'ok' => HinweisArt.gut,
    'warnung' => HinweisArt.warnung,
    'fehler' => HinweisArt.fehler,
    _ => HinweisArt.info,
  };
  return [
    const SizedBox(height: 8),
    Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text('Vorbereitung', style: t.labelLarge),
        Marke(vorbereitungTitel(v), art: art, grau: v.zustand == 'offen'),
      ],
    ),
    Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(vorbereitungDetail(v), style: klein),
    ),
    for (final h in v.hinweise)
      Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text('⚠ $h', style: klein?.copyWith(color: RosenwegFarben.warnung)),
      ),
  ];
}

/// Banner oben in der Liste: Stand des Abbilds auf dem Netzstart-Server, mit
/// Warnung, wenn es aelter ist als der letzte Stand der Sicherungs-Software auf main.
class AbbildBanner extends StatelessWidget {
  const AbbildBanner(this.abbild, {super.key});
  final AbbildStand? abbild;

  @override
  Widget build(BuildContext context) {
    final a = abbild;
    if (a == null) return const SizedBox.shrink();
    final t = Theme.of(context).textTheme;
    final f = Theme.of(context).colorScheme;
    final warn = a.stufe == 'warnung';
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: (warn ? RosenwegFarben.warnung : f.onSurfaceVariant).withValues(alpha: 0.08),
          border: Border.all(color: (warn ? RosenwegFarben.warnung : f.outlineVariant).withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(abbildText(a), style: t.bodySmall),
            if (a.text.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  warn ? '⚠ ${a.text}' : a.text,
                  style: warn ? t.bodyMedium?.copyWith(color: RosenwegFarben.warnung) : t.bodySmall?.copyWith(color: f.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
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
  });
  final Pc pc;
  final Einrichtung einrichtung;
  final PcAktionen aktionen;
  final VoidCallback bearbeiten;
  final bool nurHaupt;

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
    return ListenableBuilder(
      listenable: aktionen,
      builder: (context, _) {
        final beschaeftigt = aktionen.arbeitet(pc.id);
        Widget knopf(PcKnopf k) {
          final an = k.aktiv && !beschaeftigt ? () => aktionen.ausfuehren(context, k.aktion, pc, bearbeiten: bearbeiten) : null;
          final b = k.haupt ? FilledButton(onPressed: an, child: Text(k.text)) : OutlinedButton(onPressed: an, child: Text(k.text));
          return k.hinweis == null ? b : Tooltip(message: k.hinweis!, child: b);
        }

        return Wrap(spacing: 8, runSpacing: 8, children: [for (final k in liste) knopf(k)]);
      },
    );
  }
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
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: RosenwegFarben.warnung.withValues(alpha: 0.08),
                border: Border.all(color: RosenwegFarben.warnung.withValues(alpha: 0.4)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.warning_amber, color: RosenwegFarben.warnung, size: 20),
                      const SizedBox(width: 8),
                      Expanded(child: Text(h.titel, style: t.titleSmall)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text('Was deshalb nicht geht: ${h.folge}'),
                  const SizedBox(height: 4),
                  Text('Wer es einrichtet: ${h.wer}'),
                  if (h.fehlt.isNotEmpty)
                    Material(
                      type: MaterialType.transparency,
                      child: Theme(
                        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                        child: ExpansionTile(
                          tilePadding: EdgeInsets.zero,
                          childrenPadding: EdgeInsets.zero,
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
          ),
      ],
    );
  }
}
