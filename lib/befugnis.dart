// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Wer in die App darf: Technik und Praesident (wie die Seite sicherungen.html, ohne die Rolle admin: die kennt die Basis 0.9.1 noch nicht;
/// die API prueft es bei jedem Aufruf nochmals und liefert sonst 403).
extension Befugnis on RosenwegRechte {
  bool get zugang => stand?.alles ?? false;
}
