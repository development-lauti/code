# Datenschutzerklärung für Lauti

Stand: 4. Oktober 2026

Diese Datenschutzerklärung informiert Sie darüber, welche Daten bei der Nutzung der App **Lauti** verarbeitet werden und wie damit umgegangen wird.

## 1. Verantwortlicher

E-Mail: development.lauti@gmail.com

## 2. Grundprinzip: lokale Datenspeicherung

Lauti ist eine App zur Wiedergabe von Hörspielen, Musik und Podcasts über NFC-Karten, die insbesondere für die Nutzung durch Kinder ("Kindermodus") konzipiert ist. Die App funktioniert **ohne Benutzerkonto und ohne Registrierung**. Alle von Ihnen angelegten Inhalte (Kartensets, Karten, Wiedergabelisten, Verlauf) werden ausschließlich **lokal auf Ihrem Gerät** in einer SQLite-Datenbank gespeichert. Es findet **kein automatischer Abgleich mit einem Server des Anbieters statt** – der Anbieter der App hat keinen Zugriff auf diese Daten.

Im Einzelnen werden lokal gespeichert:

- Namen und Beschreibungen von Kartensets sowie deren Einstellungen (z. B. maximale Lautstärke, Wiedergabereihenfolge, Wiederholungsmodus)
- NFC-Karten-Kennungen (technische UID der Karte, z. B. `aa:bb:cc:dd`) und die ihnen zugeordneten Titel/Symbole
- Wiedergabelisten und die darin enthaltenen Medieneinträge (Pfade zu lokalen Audiodateien, RSS-Feed-URLs, Titel von Musikserver-Tracks sowie Verweise auf zugehörige Titelbilder)
- von Ihnen aufgenommene Sprachnachrichten (siehe Abschnitt 5)
- der Wiedergabeverlauf der letzten 200 abgespielten Listen
- einfache Nutzungszähler (Gesamtzahl der abgespielten Karten, gesamte Wiedergabedauer und die Summe freiwillig gespendeter Beträge), die ausschließlich in der App angezeigt werden
- das vierstellige Eltern-Passwort zum Verlassen des Kindermodus sowie App-Einstellungen (z. B. Fortschritt der Einführung, Option „Songs auf dem Gerät behalten“, optionale Bildschirmsperre des Kindermodus), jeweils gespeichert über `shared_preferences` auf dem Gerät
- bei Nutzung eines Musikservers: Zugangsdaten sowie zwischengespeicherte Songs und Titelbilder (siehe Abschnitt 7.2)

Diese Daten verbleiben auf dem Gerät, bis Sie sie in der App löschen oder die App deinstallieren.

## 3. NFC-Funktion

Lauti nutzt die NFC-Schnittstelle Ihres Geräts, um NFC-Karten/-Tags zu erkennen. Dabei wird ausschließlich die technische Seriennummer (UID) des Tags ausgelesen und lokal einer von Ihnen angelegten Wiedergabeliste zugeordnet. Es werden keine personenbezogenen Daten auf den Tags gespeichert oder von diesen gelesen, und die UID wird nicht an Server Dritter oder des Anbieters übertragen.

## 4. Zugriff auf lokale Mediendateien

Um eigene Audiodateien (z. B. Hörspiele) einer Wiedergabeliste hinzuzufügen, benötigt die App Zugriff auf den lokalen Speicher bzw. die Mediathek Ihres Geräts (Android-Berechtigungen `READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE`). Die ausgewählten Dateien werden ausschließlich lokal abgespielt; es findet kein Upload dieser Dateien statt.

## 5. Mikrofon und Sprachaufnahmen

Für den Medientyp „Aufnahme“ (Sprachnachrichten) benötigt die App die Berechtigung `RECORD_AUDIO`. Eine Aufnahme wird ausschließlich dann gestartet, wenn sie im Kindermodus ausdrücklich über die Aufnahme-Taste ausgelöst wird (diese ist nur sichtbar, wenn die Audiosteuerung des Sets aktiviert ist). Die Aufnahme wird **als Datei lokal auf dem Gerät** gespeichert und beim Auflegen der zugehörigen Karte wieder abgespielt. Es findet **keine Übertragung** der Aufnahmen an den Anbieter oder an Dritte statt, und es erfolgt keine Aufnahme im Hintergrund. Aufnahmen können Stimmen von Kindern enthalten; sie werden gelöscht, wenn Sie die zugehörige Karte bzw. den Eintrag löschen oder die App deinstallieren. Die Berechtigung können Sie jederzeit in den Systemeinstellungen entziehen; die übrigen Funktionen der App bleiben davon unberührt.

## 6. Export, Import und Teilen von Sets

Sie können Kartensets als Datei (`.lauti`, ein Archiv mit Kartendaten, Wiedergabelisten und enthaltenen lokalen Audiodateien bzw. Aufnahmen) exportieren, importieren und über die Teilen-Funktion Ihres Betriebssystems weitergeben. Die Datei wird dabei ausschließlich von Ihnen an das von Ihnen gewählte Ziel (z. B. eine Messenger-App oder einen Cloud-Speicher) übergeben; Lauti selbst überträgt sie nicht an Server. Für die Verarbeitung durch die gewählte Ziel-App gelten deren Datenschutzbestimmungen. Zugangsdaten zu Ihrem Musikserver sind nicht Teil des Exports. Beachten Sie, dass enthaltene Sprachaufnahmen und RSS-Feed-URLs mit weitergegeben werden.

## 7. Internetverbindungen

Die App benötigt die Berechtigung `INTERNET`, die ausschließlich für die folgenden, von Ihnen selbst konfigurierten bzw. ausgelösten Funktionen genutzt wird. Der Anbieter der App selbst betreibt keinen Server, an den App-Daten übermittelt werden, und es kommen keine Analyse-, Tracking- oder Werbedienste zum Einsatz.

### 7.1 RSS-/Podcast-Feeds

Wenn Sie einer Wiedergabeliste einen RSS-Feed (z. B. einen Podcast) hinzufügen, ruft die App die von Ihnen hinterlegte Feed-URL, die darin enthaltenen Audiodateien sowie das im Feed angegebene Titelbild direkt beim jeweiligen Anbieter dieses Feeds ab. Dabei werden technisch bedingt Verbindungsdaten (z. B. IP-Adresse) an den Betreiber dieses Feeds bzw. Servers übermittelt. Es gelten die Datenschutzbestimmungen des jeweiligen Feed-Anbieters, auf die der Anbieter von Lauti keinen Einfluss hat.

### 7.2 Eigener Musikserver (Navidrome/Subsonic-kompatibel)

Lauti bietet optional die Möglichkeit, sich mit einem eigenen, selbst betriebenen oder von Ihnen ausgewählten Musikserver (z. B. Navidrome, Airsonic, Gonic) zu verbinden. Wenn Sie diese Funktion nutzen, geben Sie Server-Adresse, Benutzername und Passwort ein. Diese Zugangsdaten werden:

- **lokal auf Ihrem Gerät** über `shared_preferences` gespeichert,
- ausschließlich zur Authentifizierung gegenüber **dem von Ihnen angegebenen Server** verwendet (Verbindungsaufbau, Suche, Abruf von Titelinformationen und Titelbildern, Streaming und Download von Titeln über die Subsonic-API),
- **nicht** an den Anbieter von Lauti übertragen.

Das Passwort wird bei jeder Anfrage nicht im Klartext, sondern als gesalzener Hashwert an den Musikserver übermittelt. Für die Verarbeitung Ihrer Daten auf dem von Ihnen konfigurierten Musikserver ist der jeweilige Betreiber dieses Servers verantwortlich.

**Zwischenspeicher:** Abgespielte Songs können zur Offline-Nutzung als Dateien im privaten App-Speicher Ihres Geräts abgelegt werden; wenn die Option „Songs auf dem Gerät behalten“ aktiv ist, werden alle Songs Ihrer Karten heruntergeladen. Titelbilder (Alben- bzw. Podcast-Cover) werden beim ersten Anzeigen heruntergeladen und lokal gespeichert. Nicht mehr verwendete Dateien werden automatisch gelöscht, wenn der zugehörige Eintrag, die Karte oder das Set entfernt wird. Diese Dateien verlassen das Gerät nicht.

### 7.3 In-App-Käufe (Unterstützungs-/Spendenfunktion)

Für freiwillige einmalige Unterstützungsbeträge nutzt die App die In-App-Kauf-Schnittstellen von Google Play bzw. dem Apple App Store (Berechtigung `com.android.vending.BILLING`). Die Zahlungsabwicklung selbst erfolgt vollständig durch Google bzw. Apple; Lauti erhält lediglich eine Bestätigung über den erfolgten Kauf, jedoch keine Zahlungs- oder Kontodaten. Lokal merkt sich die App den Betrag und den Zeitpunkt des Kaufs, um ein Dankeschön anzuzeigen und die Gesamtsumme der Unterstützung zu zählen. Es gelten zusätzlich die Datenschutzbestimmungen von Google bzw. Apple.

## 8. Hintergrundwiedergabe, Bildschirm und Kiosk-Funktion

Damit die Wiedergabe bei gesperrtem Bildschirm weiterläuft, nutzt die App einen Vordergrunddienst für Medienwiedergabe (Berechtigungen `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_MEDIA_PLAYBACK`) samt Medienbenachrichtigung, sowie `WAKE_LOCK`, um das Gerät während der Wiedergabe bzw. im Kindermodus nicht in den Ruhezustand zu versetzen. Über `MODIFY_AUDIO_SETTINGS` wird die Lautstärke der Wiedergabe gesteuert. Optional kann der Kindermodus die Android-Bildschirmfixierung („Kiosk-Modus“) nutzen, um das Verlassen der App zu erschweren. Hierbei werden keine Daten erhoben oder übertragen.

## 9. Keine Analyse-, Tracking- oder Werbedienste

Lauti bindet keine Analyse-Tools (z. B. Google Analytics, Firebase), keine Crash-Reporting-Dienste und keine Werbenetzwerke ein. Es findet kein Tracking Ihres Nutzungsverhaltens statt. Die in Abschnitt 2 genannten Nutzungszähler verbleiben ausschließlich auf Ihrem Gerät.

## 10. Nutzung durch Kinder (Kindermodus)

Der Kindermodus ist so gestaltet, dass Kinder ausschließlich NFC-Karten scannen und Wiedergabelisten abspielen (sowie, falls von den Eltern aktiviert, Sprachnachrichten aufnehmen) können; eine Bedienung der Geräteeinstellungen oder das Verlassen des Modus ist nur über ein von den Eltern festgelegtes Passwort möglich. Im Kindermodus werden **keine zusätzlichen Daten** über das Kind erhoben oder an Dritte übermittelt; Sprachaufnahmen verbleiben lokal auf dem Gerät (Abschnitt 5). Es werden keine Werbe- oder Trackingdienste eingeblendet.

## 11. Speicherdauer und Löschung

Die in Abschnitt 2 genannten Daten werden gespeichert, bis Sie sie manuell löschen (z. B. einzelne Karten, Sets, Aufnahmen oder den Verlauf) oder die App deinstallieren bzw. deren Daten über die Systemeinstellungen zurücksetzen. Der Wiedergabeverlauf wird zusätzlich automatisch auf die letzten 200 Einträge begrenzt.

## 12. Ihre Rechte

Da alle personenbezogenen bzw. nutzungsbezogenen Daten ausschließlich lokal auf Ihrem Gerät gespeichert werden, haben Sie jederzeit vollen Zugriff auf und volle Kontrolle über diese Daten direkt in der App bzw. über die Einstellungen Ihres Betriebssystems. Unabhängig davon stehen Ihnen nach der DSGVO grundsätzlich folgende Rechte zu, soweit personenbezogene Daten betroffen sind: Auskunft (Art. 15 DSGVO), Berichtigung (Art. 16 DSGVO), Löschung (Art. 17 DSGVO), Einschränkung der Verarbeitung (Art. 18 DSGVO), Datenübertragbarkeit (Art. 20 DSGVO) sowie Widerspruch (Art. 21 DSGVO). Für Anfragen wenden Sie sich an die in Abschnitt 1 genannte Kontaktadresse. Zudem besteht ein Beschwerderecht bei einer Datenschutzaufsichtsbehörde.

## 13. Datensicherheit

Da sämtliche App-Daten lokal auf Ihrem Gerät verbleiben, hängt deren Schutz maßgeblich von der Absicherung Ihres Geräts ab (z. B. Bildschirmsperre). Bei Verbindungen zu einem selbst konfigurierten Musikserver empfehlen wir die Nutzung einer verschlüsselten Verbindung (HTTPS).

## 14. Änderungen dieser Datenschutzerklärung

Diese Datenschutzerklärung kann bei Weiterentwicklung der App oder bei Änderungen rechtlicher Vorgaben angepasst werden. Die jeweils aktuelle Fassung finden Sie in der App bzw. auf der zugehörigen Store-Seite.

## 15. Kontakt

Bei Fragen zum Datenschutz wenden Sie sich bitte an: development.lauti@gmail.com
