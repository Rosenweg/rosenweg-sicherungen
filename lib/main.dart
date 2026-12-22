// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:rosenweg_basis/rosenweg_basis.dart';

import 'abfrage.dart';
import 'app.dart';
import 'attrappe.dart';
import 'seiten/haupt.dart';

/// Abfrage im Hintergrund (Android WorkManager, iOS BGAppRefreshTask): eigener
/// Isolate, meldet still mit der bestehenden Anmeldung an. Meldet "Sicherung
/// fertig", "fehlgeschlagen", "startete nicht von selbst".
@pragma('vm:entry-point')
void hintergrund() => HintergrundAbfrage.ausfuehren(appAngaben, sicherungAbfrage);

/// rosenwegStarten (rosenweg_basis): Logdatei, Fehlerfang, Anmeldung
/// (Anmeldeschirm mit Karte, QR, Konto; an Stationen still per Kerberos)
/// und der Updater. Erst danach kommt [Haupt].
///
/// push: Meldungen ueber FCM, sonst eigene Verbindung (rosenweg_basis
/// docs/push.md). Der Server meldet das Ende einer Sicherung und einen
/// gescheiterten automatischen Start (`art: sicherung`); die Meldung stoesst
/// [sicherungAbfrage] sofort an. Ohne beides bleibt die Abfrage alle 15
/// Minuten. In der Attrappe nie.
///
/// Die Abfrage meldet erst [Haupt] beim System an (nach der Anmeldung, nur
/// mit Zugang); "Abmelden" meldet sie wieder ab.
void main() => rosenwegStarten(
  appAngaben,
  (sitzung) => Haupt(sitzung: sitzung, hintergrund: attrappe ? null : () => HintergrundAbfrage.anmelden(appAngaben, hintergrund)),
  sitzung: attrappe ? RosenwegSitzung(appAngaben, transport: Attrappe()) : null,
  push: attrappe ? null : RosenwegPush(),
);
