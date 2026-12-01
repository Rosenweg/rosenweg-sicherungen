// SPDX-License-Identifier: GPL-3.0-or-later
import 'package:flutter/painting.dart';
import 'package:rosenweg_basis/rosenweg_basis.dart';

/// Angaben der App fuer rosenweg_basis.
///
/// kennung = applicationId (Android) = Bundle-ID (iOS/macOS) = GTK-ID (Linux)
/// = Schema des Ruecksprungs (ch.rosenweg4303.sicherungen:/anmeldung, in
/// Authentik bei rosenweg-apps eintragen) = Paket im App-Katalog (/apps, Updater).
const appAngaben = RosenwegApp(
  kennung: 'ch.rosenweg4303.sicherungen',
  name: 'Rosenweg Sicherungen',
  ordner: 'rosenweg-sicherungen',
  beschreibung: 'Sicherungen der Rosenweg-Anlage im Blick und PCs per Klick sichern: Backup-Server prüfen, PC vormerken, Sicherung starten, danach neu starten oder ausschalten.',
  quelle: 'https://github.com/Rosenweg/rosenweg-sicherungen',
  logo: AssetImage('assets/logo/rosenweg-sicherungen-512.png'),
  // Immer gruen (Technik): Symbol, Thema und Anmeldeschirm bleiben fuer alle
  // gruen. Es gibt kein farbGruppen und kein Umschalten (docs/gruppenfarbe.md
  // der Basis: ohne farbGruppen bleibt es bei der Mindestfarbe).
  gruppe: RosenwegGruppe.technik,
  farbGruppen: {},
);

/// --dart-define=RW_ATTRAPPE=1: ohne Anmeldung und ohne Server, mit
/// erfundenen Vorfuehrdaten (Entwicklung, Bildschirmfotos, Tests).
const attrappe = bool.fromEnvironment('RW_ATTRAPPE');
