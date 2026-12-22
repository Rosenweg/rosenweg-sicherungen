# Rosenweg Sicherungen – Anleitung

Für Technik und Präsident. Die App ist immer grün. Alles geht per Klick.

## Backup-Server
Zeigt, was auf dem Backup-Server liegt. Oben steht „Alles aktuell“ oder die Zahl der Warnungen.
Eine Warnung heisst: Von diesem Computer fehlt eine neuere Sicherung, oder die Prüfung ist
fehlgeschlagen. „Nur Warnungen“ zeigt nur diese. „Neu lesen“ holt den neusten Stand.
Hier wird nichts verändert.

## PCs: einen PC sichern
Jeder PC zeigt, bei welchem von sechs Schritten er ist, und genau einen Knopf für den nächsten:

1. **MAC-Adresse eintragen.** Damit erkennt der Server den PC beim Start vom Netz. Oft steht schon ein Vorschlag da.
2. **Sicherung vormerken.** Beim nächsten Start vom Netz landet der PC im Sicherungs-System. Am PC wird nichts verändert.
   „Danach automatisch sichern“ (Vorgabe: an) startet die Sicherung von selbst, sobald der PC bereit ist.
3. **PC vom Netz starten.** Mit dem Knopf, wenn auf dem PC das Rosenweg-Programm läuft (der PC startet nach etwa 2 Minuten neu). Sonst beim Einschalten das Startmenü öffnen (meist F12 oder Esc) und „Netzwerk“ wählen.
4. **Bereit zum Sichern.** Der PC wartet im Sicherungs-System. „Sicherung starten“ beginnt, falls sie nicht von selbst losgeht.
5. **Sicherung läuft.** Es dauert Stunden. Am PC nichts anfassen, ihn nicht ausschalten. Die App zeigt den Fortschritt.
6. **Fertig.** „PC neu starten“ bringt den PC in sein normales Programm zurück, „PC ausschalten“ schaltet ihn aus. Bei Abweichungen oder einem Abbruch bleibt der PC an: Platten nicht löschen, die Technik informieren, „Erneut starten“.

Neu starten, Ausschalten und Eintrag löschen verlangen mit der Karte eine Bestätigung per E-Mail;
die App sagt es, dann ist noch nichts passiert.

## PC eintragen, ändern, löschen
„PC eintragen“ legt einen PC an, der keine Station ist. „Eintrag bearbeiten“ ändert MAC und Adresse
(bei eigenen Einträgen auch Name und VM-Nummer). Löschen entfernt nur den Eintrag; die Sicherungen
auf dem Backup-Server bleiben. Es geht nicht, solange eine Sicherung läuft oder der PC vorgemerkt ist.

## Hinweise zur Einrichtung
Fehlt auf dem Server etwas, steht es in einem gelben Kasten: was deshalb nicht geht und wer es
einrichtet (der Administrator des Servers). Das lässt sich nicht in der App anklicken.

## Benachrichtigungen

Ist eine Sicherung fertig, fehlgeschlagen oder nicht in Ordnung, geht die Verbindung verloren,
ist der Ablauf „Sicherung starten“ durch (die Sicherung läuft) oder startet eine vorgemerkte Sicherung nicht von selbst, kommt eine Benachrichtigung mit dem
Namen des PCs – auf Android sofort (Google FCM, sonst eigene Verbindung zum Rosenweg; spätestens
nach 15 Minuten), auch bei geschlossener App. Je PC steht immer die neueste Meldung.
