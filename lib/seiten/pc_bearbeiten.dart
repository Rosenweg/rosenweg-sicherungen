// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:material_ui/material_ui.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

import '../sicherungen.dart';
import '../texte.dart';

/// PC eintragen ([pc] ist null) oder den Eintrag aendern. Bei Stationen nur
/// MAC und Adresse; bei eigenen Eintraegen auch Name und VM-Nummer.
class PcBearbeiten extends StatefulWidget {
  const PcBearbeiten({super.key, required this.api, this.pc});
  final SicherungenApi api;
  final Pc? pc;

  @override
  State<PcBearbeiten> createState() => _PcBearbeitenState();
}

class _PcBearbeitenState extends State<PcBearbeiten> {
  late final _name = TextEditingController(text: widget.pc?.hostname ?? '');
  late final _mac = TextEditingController(text: widget.pc?.macAnzeige ?? '');
  late final _ip = TextEditingController(text: widget.pc?.adresseEingetragen ?? '');
  late final _vm = TextEditingController(text: widget.pc?.vmid?.toString() ?? '');
  bool _speichert = false;
  String? _fehler;

  bool get _neu => widget.pc == null;
  bool get _eigen => _neu || widget.pc!.eigen;
  bool get _nameGesperrt => !_neu && widget.pc!.lauf != null;

  @override
  void dispose() {
    _name.dispose();
    _mac.dispose();
    _ip.dispose();
    _vm.dispose();
    super.dispose();
  }

  Future<void> _speichern() async {
    if (_neu && _name.text.trim().isEmpty) {
      setState(() => _fehler = 'Bitte einen Namen für den PC eintragen.');
      return;
    }
    setState(() {
      _speichert = true;
      _fehler = null;
    });
    try {
      if (_neu) {
        await widget.api.pcAnlegen(name: _name.text.trim(), mac: _mac.text.trim(), adresse: _ip.text.trim(), vmid: _vm.text.trim());
      } else {
        await widget.api.pcAendern(
          widget.pc!.id,
          mac: _mac.text.trim(),
          adresse: _ip.text.trim(),
          name: _eigen && !_nameGesperrt ? _name.text.trim() : null,
          vmid: _eigen ? _vm.text.trim() : null,
        );
      }
      if (!mounted) return;
      zeigeMeldung(context, _neu ? 'PC eingetragen. Als Nächstes: Sicherung vormerken.' : 'Gespeichert.');
      Navigator.of(context).pop(true);
    } on BestaetigungPerEmail catch (e) {
      if (mounted) await zeigeEmailBestaetigung(context, e);
      if (mounted) setState(() => _speichert = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _speichert = false;
          _fehler = sicherungenFehlerText(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final vorschlaege = [
      for (final m in widget.pc?.macVorschlaege ?? const <String>[])
        if (m != widget.pc?.mac) m.replaceAll('-', ':'),
    ];
    final t = Theme.of(context).textTheme;
    final grau = t.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return Scaffold(
      appBar: AppBar(title: Text(_neu ? 'PC eintragen' : 'Eintrag bearbeiten')),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (_fehler != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Hinweis(_fehler!, art: HinweisArt.fehler),
                ),
              if (_eigen) ...[
                TextField(
                  controller: _name,
                  enabled: !_nameGesperrt,
                  maxLength: 60,
                  decoration: const InputDecoration(
                    labelText: 'Name',
                    helperText: 'So heisst der PC in der Liste und auf dem Backup-Server.',
                  ),
                ),
                if (_nameGesperrt) Text('Dieser PC wurde schon gesichert – der Name lässt sich nicht mehr ändern.', style: grau),
                const SizedBox(height: 12),
              ],
              TextField(
                controller: _mac,
                decoration: const InputDecoration(
                  labelText: 'MAC-Adresse der Netzwerkkarte, über die der PC startet',
                  hintText: 'aa:bb:cc:dd:ee:ff',
                  helperText: 'Damit erkennt der Server den PC beim Start vom Netz.',
                  helperMaxLines: 2,
                ),
              ),
              if (vorschlaege.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Bekannt:', style: grau),
                Wrap(
                  spacing: 8,
                  children: [for (final m in vorschlaege) ActionChip(label: Text(m), onPressed: () => setState(() => _mac.text = m))],
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _ip,
                decoration: const InputDecoration(
                  labelText: 'Adresse des PCs (nur falls sie nicht von selbst gefunden wird)',
                  hintText: 'leer = von selbst finden',
                  helperText: 'Eine Adresse wie 10.0.0.21.',
                ),
                keyboardType: TextInputType.number,
              ),
              if (_eigen) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _vm,
                  decoration: const InputDecoration(
                    labelText: 'VM-Nummer (9001 bis 9999)',
                    hintText: 'leer = nächste freie',
                    helperText: 'Unter dieser Nummer liegt die Sicherung auf dem Backup-Server.',
                    helperMaxLines: 2,
                  ),
                  keyboardType: TextInputType.number,
                ),
              ],
              const SizedBox(height: 20),
              Row(
                children: [
                  FilledButton(onPressed: _speichert ? null : _speichern, child: Text(_speichert ? 'Speichert …' : 'Speichern')),
                  const SizedBox(width: 8),
                  TextButton(onPressed: _speichert ? null : () => Navigator.of(context).pop(false), child: const Text('Abbrechen')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
