// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; an Stationen still per Kerberos)
/// und der Updater. Erst danach kommt [Haupt].
void main() => rosenwegStarten(
  appAngaben,
  (sitzung) => Haupt(sitzung: sitzung),
  sitzung: attrappe ? RosenwegSitzung(appAngaben, transport: Attrappe()) : null,
);
