// SPDX-License-Identifier: GPL-3.0-or-later
import 'dart:async';

import 'package:flutter/widgets.dart';

import 'sicherungen.dart';

/// Der Stand aller PCs, geteilt von Liste und Einzelseite. Fragt selbst nach,
/// solange jemand hinschaut ([beobachten]) und die App im Vordergrund ist:
/// alle 5 Sekunden, solange ein Ablauf „Sicherung starten“, eine Vorbereitung
/// oder eine Wiederherstellung laeuft (wie die Webseite), alle 10 Sekunden,
/// solange bei einem PC sonst etwas geschieht (vorgemerkt, bereit zum Sichern,
/// laeuft, fertig), sonst jede Minute.
class PcsModell extends ChangeNotifier with WidgetsBindingObserver {
  PcsModell(
    this.api, {
    this.sehrRasch = const Duration(seconds: 5),
    this.rasch = const Duration(seconds: 10),
    this.ruhig = const Duration(minutes: 1),
  });

  final SicherungenApi api;
  final Duration sehrRasch;
  final Duration rasch;
  final Duration ruhig;

  PcListe? _liste;
  Object? _fehler;
  bool _laedt = false;
  int _beobachter = 0;
  bool _vordergrund = true;
  Timer? _uhr;
  bool _weg = false;
  final Set<String> _pruefen = {};

  PcListe? get liste => _liste;
  List<Pc> get pcs => _liste?.pcs ?? const [];
  AbbildStand? get abbild => _liste?.abbild;
  Einrichtung get einrichtung => _liste?.einrichtung ?? const Einrichtung.leer();
  Object? get fehler => _fehler;
  bool get geladen => _liste != null;
  bool get laedt => _laedt;
  DateTime? stand;

  Pc? pc(String id) => pcs.where((p) => p.id == id).firstOrNull;

  /// Einen PC ausdruecklich im Sicherungs-System nachsehen lassen („Nachsehen“).
  void nachsehenFuer(String id) => _pruefen.add(id);
  void nichtMehrNachsehen(String id) => _pruefen.remove(id);

  bool get _etwasGeschieht => pcs.any((p) => pcStand(p).art.aktiv);
  bool get _ablaufImGang => pcs.any((p) => p.imGang);

  Future<void> laden() async {
    if (_laedt) return;
    _laedt = true;
    try {
      _liste = await api.pcs(pruefen: {..._pruefen});
      _fehler = null;
      stand = DateTime.now();
    } catch (e) {
      _fehler = e;
    } finally {
      _laedt = false;
      if (!_weg) notifyListeners();
      _takten();
    }
  }

  /// Jemand schaut hin (Seite sichtbar). Immer mit [ruhen] beenden.
  void beobachten() {
    if (_beobachter++ == 0) {
      WidgetsBinding.instance.addObserver(this);
      _takten();
    }
  }

  void ruhen() {
    if (_beobachter > 0 && --_beobachter == 0) {
      WidgetsBinding.instance.removeObserver(this);
      _uhr?.cancel();
      _uhr = null;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final vorn = state == AppLifecycleState.resumed;
    if (vorn == _vordergrund) return;
    _vordergrund = vorn;
    if (vorn) {
      laden(); // gleich auffrischen, wenn die Person zurueckkommt
    } else {
      _uhr?.cancel();
      _uhr = null;
    }
  }

  void _takten() {
    _uhr?.cancel();
    _uhr = null;
    if (_weg || _beobachter == 0 || !_vordergrund) return;
    _uhr = Timer(_ablaufImGang ? sehrRasch : (_etwasGeschieht ? rasch : ruhig), laden);
  }

  @override
  void dispose() {
    _weg = true;
    _uhr?.cancel();
    if (_beobachter > 0) WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
