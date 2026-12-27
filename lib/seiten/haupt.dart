// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../aktionen.dart';
import '../befugnis.dart';
import '../pcs_modell.dart';
import '../sicherungen.dart';
import 'pbs_seite.dart';
import 'pcs_seite.dart';

/// Die App nach der Anmeldung. Zwei Bereiche – auf dem Handy unten, am
/// Computer links:
///
///  * Backup-Server: was dort liegt, mit Warnungen (nur lesend)
///  * PCs: ein Knopf „Sicherung starten“ macht alles der Reihe nach (vorbereiten,
///    pruefen, vormerken, vom Netz starten, sichern); danach neu starten oder
///    ausschalten; PCs eintragen, aendern, loeschen; die Einzelschritte
///    eingeklappt unter „Technik“; VM wiederherstellen / auf virtio umstellen
///
/// Am Computer (ab 840 px) wie die Webseite: Kopf ohne Querlinks, Reiter,
/// Filterleiste und Tabelle. Auf dem Handy das App-Layout.
///
/// Nur fuer Technik und Praesident (wie sicherungen.html). Auf geteilten
/// Telefonen gibt es die App nicht (nicht im Katalog der geteilten Telefone).
class Haupt extends StatefulWidget {
  const Haupt({super.key, required this.sitzung, this.hintergrund});
  final RosenwegSitzung sitzung;

  /// Abfrage im Hintergrund beim System anmelden (main.dart); null = nicht
  /// (Attrappe, Tests).
  final Future<void> Function()? hintergrund;

  @override
  State<Haupt> createState() => _HauptState();
}

class _HauptState extends State<Haupt> {
  late final api = SicherungenApi(widget.sitzung.api);
  late final modell = PcsModell(api);
  late final aktionen = PcAktionen(api, modell);

  @override
  void initState() {
    super.initState();
    final r = widget.sitzung.rechte;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !r.geladen && !r.laedt) r.laden().then((_) {}, onError: (_) {});
    });
    if (widget.hintergrund != null) {
      r.addListener(_benachrichtigungen);
      WidgetsBinding.instance.addPostFrameCallback((_) => _benachrichtigungen());
    }
  }

  bool _eingerichtet = false;
  void Function()? _abmeldenAbmelden;

  /// Sobald der Zugang feststeht (Technik, Praesident): Benachrichtigungen
  /// einrichten, Abfrage im Hintergrund anmelden, beim ersten Mal um Erlaubnis
  /// fragen. Ohne Zugang nichts.
  Future<void> _benachrichtigungen() async {
    final s = widget.sitzung;
    if (_eingerichtet || !mounted || s.rechte.stand == null || !s.rechte.zugang) return;
    _eingerichtet = true;
    try {
      _abmeldenAbmelden = s.vorAbmelden(() => HintergrundAbfrage.abmelden(s.app));
      await Benachrichtigung.einrichten(s.app);
      await widget.hintergrund?.call();
      final sp = await AppSpeicher.app();
      if (await sp.lesen('erlaubnis-gefragt') != true) {
        await sp.schreiben('erlaubnis-gefragt', true);
        await Benachrichtigung.erlaubnisFragen();
      }
    } catch (e) {
      Protokoll.schreiben('Benachrichtigungen', e);
    }
  }

  @override
  void dispose() {
    if (widget.hintergrund != null) widget.sitzung.rechte.removeListener(_benachrichtigungen);
    _abmeldenAbmelden?.call();
    aktionen.dispose();
    modell.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitzung;
    return ListenableBuilder(
      listenable: s.rechte,
      builder: (context, _) {
        final r = s.rechte;
        if (r.stand == null) {
          return _Rahmen(
            sitzung: s,
            kind: r.fehler != null
                ? FehlerAnzeige(
                    text: fehlerText(r.fehler!),
                    nochmals: () => r.laden(neu: true).then((_) {}, onError: (_) {}),
                  )
                : const LadeAnzeige(text: 'Berechtigungen werden geprüft …'),
          );
        }
        if (!r.zugang) {
          return _Rahmen(
            sitzung: s,
            kind: const KeineBerechtigungAnzeige(
              text:
                  'Rosenweg Sicherungen ist für Technik und Präsident. '
                  'Wenn Sie die App brauchen, melden Sie sich bitte bei der Technik.',
            ),
          );
        }
        final logo = Padding(
          padding: const EdgeInsets.all(10),
          child: FarbLogo(sitzung: s, klein: true),
        );
        // Desktop (ab 840 px) wie die Webseite: Kopf ohne Querlinks und die zwei
        // Bereiche als Reiter. Handy: App-Layout mit Navigation unten.
        if (Fensterklasse.von(context).istBreit) {
          return RosenwegGeruest(
            titel: Text(s.app.name),
            logo: logo,
            sitzung: s,
            untertitel: 'Backup-Server prüfen und PCs als Plattenabbild sichern',
            maxBreite: 1400,
            inhalt: ReiterBereich(
              seiten: [
                ReiterSeite(
                  reiter: const ReiterEintrag(id: 'pbs', titel: 'Backup-Server', symbol: Icons.dns_outlined),
                  seite: (_) => PbsSeite(api: api),
                ),
                ReiterSeite(
                  reiter: const ReiterEintrag(id: 'pc', titel: 'PCs', symbol: Icons.computer_outlined),
                  seite: (_) => PcsSeite(modell: modell, aktionen: aktionen),
                ),
              ],
            ),
          );
        }
        return RosenwegGeruest(
          titel: Text(s.app.name),
          logo: logo,
          sitzung: s,
          maxBreite: 1400,
          ziele: [
            GeruestZiel(
              titel: 'Backup-Server',
              symbol: Icons.dns_outlined,
              gewaehltSymbol: Icons.dns,
              seite: (_) => PbsSeite(api: api),
            ),
            GeruestZiel(
              titel: 'PCs',
              symbol: Icons.computer_outlined,
              gewaehltSymbol: Icons.computer,
              seite: (_) => PcsSeite(modell: modell, aktionen: aktionen),
            ),
          ],
        );
      },
    );
  }
}

/// Geruest ohne Bereiche (Laden, Fehler, kein Zugang).
class _Rahmen extends StatelessWidget {
  const _Rahmen({required this.sitzung, required this.kind});
  final RosenwegSitzung sitzung;
  final Widget kind;

  @override
  Widget build(BuildContext context) => RosenwegGeruest(
    titel: Text(sitzung.app.name),
    logo: Padding(
      padding: const EdgeInsets.all(10),
      child: FarbLogo(sitzung: sitzung, klein: true),
    ),
    sitzung: sitzung,
    inhalt: kind,
  );
}
