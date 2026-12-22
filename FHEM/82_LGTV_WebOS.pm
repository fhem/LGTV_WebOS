###############################################################################
#
# Developed with VSCodium and richterger perl plugin.
#
#  (c) 2017-2026 Copyright: Marko Oldenburg (fhemdevelopment at cooltux dot net)
#  All rights reserved
#
#   Special thanks goes to comitters:
#       - Vitolinker / Commandref
#       - ska- / SSL_startHandshake - SSL Port 3001 Support
#
#
#  This script is free software; you can redistribute it and/or modify
#  it under the terms of the GNU General Public License as published by
#  the Free Software Foundation; either version 2 of the License, or
#  any later version.
#
#  The GNU General Public License can be found at
#  http://www.gnu.org/copyleft/gpl.html.
#  A copy is found in the textfile GPL.txt and important notices to the license
#  from the author is found in LICENSE.txt distributed with these scripts.
#
#  This script is distributed in the hope that it will be useful,
#  but WITHOUT ANY WARRANTY; without even the implied warranty of
#  MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
#  GNU General Public License for more details.
#
#
# $Id$
#
###############################################################################
package FHEM::LGTV_WebOS;

use strict;
use warnings;

require FHEM::Devices::LGTV::LGTVWebOS;

use FHEM::Meta;

use GPUtils qw(GP_Import);

#-- Run before package compilation
BEGIN {
    #-- Export to main context with different name
    GP_Import(qw( readingFnAttributes));
}

sub ::LGTV_WebOS_Initialize { goto &Initialize }

sub Initialize {
    my $hash = shift;

    # Provider
    $hash->{ReadFn}  = \&FHEM::Devices::LGTV::LGTVWebOS::Read;
    $hash->{WriteFn} = \&FHEM::Devices::LGTV::LGTVWebOS::Write;

    # Consumer
    $hash->{SetFn}      = \&FHEM::Devices::LGTV::LGTVWebOS::Set;
    $hash->{GetFn}      = \&FHEM::Devices::LGTV::LGTVWebOS::Get;
    $hash->{DefFn}      = \&FHEM::Devices::LGTV::LGTVWebOS::Define;
    $hash->{UndefFn}    = \&FHEM::Devices::LGTV::LGTVWebOS::Undef;
    $hash->{DeleteFn}   = \&FHEM::Devices::LGTV::LGTVWebOS::Delete;
    $hash->{RenameFn}   = \&FHEM::Devices::LGTV::LGTVWebOS::Rename;
    $hash->{NotifyFn}   = \&FHEM::Devices::LGTV::LGTVWebOS::Notify;
    $hash->{ShutdownFn} = \&FHEM::Devices::LGTV::LGTVWebOS::Shutdown;
    $hash->{AttrFn}     = \&FHEM::Devices::LGTV::LGTVWebOS::Attr;
    $hash->{AttrList} =
        'disable:1 '
      . 'channelGuide:1 '
      . 'pingPresence:1 '
      . 'wakeOnLanMAC '
      . 'wakeOnLanBroadcast '
      . 'wakeupCmd '
      . 'keepAliveCheckTime '
      . 'interval '
      . 'port:auto,3001,3000 '
      . 'connectTimeout '
      . 'autoDiscoverApps:0,1 '
      . 'useSubscriptions:0,1 '
      . 'reconnectBackoff:0,1 '
      . $readingFnAttributes;

    return FHEM::Meta::InitMod( __FILE__, $hash );
}

1;

__END__

=pod
=item device
=item summary       Controls LG SmartTVs run with WebOS Operating System
=item summary_DE    Steuert LG SmartTVs mit WebOS Betriebssystem

=begin html

<a name="LGTV_WebOS"></a>
<h3>LGTV_WebOS</h3>

<ul>
    This module controls SmartTVs from LG based on WebOS as operating system via network (WebSocket / SSAP over port 3001 WSS or port 3000 WS). It offers switching TV channels, starting and closing applications, opening URLs in the browser, controlling audio and screen state, sending remote control and keyboard commands, as well as querying the current status and device information.<br /><br />

    <strong>Definition </strong><code>define &lt;name&gt; LGTV_WebOS &lt;IP-Address&gt;</code>
    <p></p>
    <ul>
        <ul>
            When an LGTV_WebOS device is defined, an internal routine is triggered which queries the TV's status periodically (default every 10s, configurable via the <code>interval</code> attribute) and triggers respective Notify / FileLog event definitions.
        </ul>
    </ul>
    <p></p>
    <ul>
        <ul>
            Example:
        </ul>
        <ul>
            <code>define TV LGTV_WebOS 192.168.0.10</code><br /><br />
        </ul>
    </ul>
    <p><strong>Set-Commands </strong><code>set &lt;Name&gt; &lt;Command&gt; [&lt;Parameter&gt;]</code></p>
    <ul>
        <ul>
            The following commands are supported in the current version:
            <ul>
                <li><strong>connect</strong> - Connects to the TV at the defined address. When triggered the first time, a pairing is conducted</li>
                <li><strong>disconnect</strong> - Closes the active WebSocket connection to the TV</li>
                <li><strong>pairing</strong> - Sends a pairing request to the TV which needs to be confirmed by the user with the remote control (automatically retries with an unsigned manifest if newer webOS firmware rejects the legacy certificate with 403)</li>
                <li><strong>statusRequest</strong> - Triggers an immediate status poll on an active connection</li>
                <li><strong>on</strong> - Turns the TV on using Wake-on-LAN (<code>wakeOnLanMAC</code>), custom <code>wakeupCmd</code>, or SSAP powerOn (depending on device model and standby settings)</li>
                <li><strong>off</strong> - Turns the TV off when an active connection is established</li>
                <li><strong>screen</strong> on, off - Turns only the TV display panel on or off while keeping the TV and audio active (supports both webOS 5+ and legacy webOS 4.x endpoints automatically)</li>
                <li><strong>pictureMode</strong> &lt;Mode&gt; - Switches the TV picture mode (e.g. vivid, standard, eco, cinema, sports, game, expert1, expert2, filmMaker, aps)</li>
                <li><strong>energySaving</strong> &lt;Mode&gt; - Controls the energy-saving mode (off, min, med, max, auto, screen_off, screen_on)</li>
                <li><strong>showHome</strong> - Opens the WebOS Home launcher bar</li>
                <li><strong>showSettings</strong> - Opens the TV system settings menu</li>
                <li><strong>screenMsg</strong> &lt;Text&gt; - Displays a toast message for 3-5s on the TV screen</li>
                <li><strong>screenAlert</strong> &lt;Text&gt; - Displays an alert dialog with an OK button on the TV screen</li>
                <li><strong>mute</strong> on, off - Mutes or unmutes the TV audio</li>
                <li><strong>volume</strong> 0-100, Slider - Sets the volume level</li>
                <li><strong>volumeUp</strong> - Increases the volume by 1</li>
                <li><strong>volumeDown</strong> - Decreases the volume by 1</li>
                <li><strong>soundOutput</strong> &lt;Output&gt; - Switches the audio output (e.g. tv_speaker, external_arc, external_optical, external_speaker, lineout, headphone, bt_soundbar, wisa_speaker)</li>
                <li><strong>channelUp</strong> - Switches the channel to the next one</li>
                <li><strong>channelDown</strong> - Switches the channel to the previous one</li>
                <li><strong>channel</strong> &lt;Number|Name&gt; - Switches to the specified channel number (resolved via cached channelId if available) or cached channel name</li>
                <li><strong>station</strong> &lt;Name&gt; - Switches to a cached TV station by name (case- and whitespace-insensitive)</li>
                <li><strong>launchApp</strong> &lt;Application|AppId&gt; - Launches a built-in, dynamically discovered, or raw WebOS application ID (Note: TV is an application in LG's terms and not an input connection)</li>
                <li><strong>closeApp</strong> [&lt;Application|AppId&gt;] - Closes the specified application, or the currently active foreground application if omitted</li>
                <li><strong>openURL</strong> &lt;http(s)://URL&gt; - Opens the specified URL in the TV's web browser</li>
                <li><strong>input</strong> &lt;Input&gt; - Selects an external input connection (depending on TV model and connected devices, e.g. HDMI_1, HDMI_2)</li>
                <li><strong>3D</strong> on, off - Turns 3D mode on or off (for TVs supporting 3D)</li>
                <li><strong>play</strong> - Play command (application-dependent)</li>
                <li><strong>pause</strong> - Pause command (application-dependent)</li>
                <li><strong>stop</strong> - Stop command (application-dependent)</li>
                <li><strong>rewind</strong> - Rewind command (application-dependent)</li>
                <li><strong>fastForward</strong> - Fast forward command (application-dependent)</li>
                <li><strong>skipForward</strong> - Skip forward command (application-dependent)</li>
                <li><strong>skipBackward</strong> - Skip backward command (application-dependent)</li>
                <li><strong>remoteControl</strong> &lt;Button&gt; - Sends a remote control button via the WebOS pointer input socket (e.g. HOME, BACK, ENTER, UP, DOWN, LEFT, RIGHT, MENU, EXIT, INFO, GUIDE, LIST, PLAY, PAUSE, STOP, RED, GREEN, YELLOW, BLUE, CLICK, 0-9)</li>
                <li><strong>sendText</strong> &lt;Text&gt; - Inserts text into an active on-screen text input field via WebOS IME</li>
                <li><strong>sendEnterKey</strong> - Sends the Enter/Submit key to an active on-screen text input field</li>
                <li><strong>deleteCharacters</strong> [&lt;Count&gt;] - Deletes characters from an active on-screen text input field (default: 1)</li>
                <li><strong>clearInputList</strong> - Clears the cached list of external inputs</li>
                <li><strong>clearAppList</strong> - Clears the cached list of dynamically discovered applications</li>
                <li><strong>getServiceList</strong> - Queries the running services on WebOS</li>
                <li><strong>getChannelList</strong> - Queries and caches the TV channel list</li>
                <li><strong>getChannelProgramInfo</strong> - Queries the EPG schedule (current and next program) for the current channel</li>
                <li><strong>getCurrentProgramInfo</strong> - Queries lightweight current program information (title, description, rating, times)</li>
                <li><strong>getAppList</strong> - Queries and caches all installed applications</li>
                <li><strong>getLaunchPoints</strong> - Queries and caches user-launchable applications</li>
                <li><strong>getExternalInputList</strong> - Queries external input devices</li>
                <li><strong>getSystemInfo</strong> - Queries TV system information (modelName, receiverType, serialNumber)</li>
                <li><strong>getSoftwareInfo</strong> - Queries TV software/firmware information (productName, firmwareVersion, deviceId)</li>
                <li><strong>getPowerState</strong> - Queries the current WebOS power/screen state</li>
                <li><strong>getSoundOutput</strong> - Queries the current audio output setting</li>
                <li><strong>rawCommand</strong> &lt;ssap://uri&gt; [&lt;JSON-Payload&gt;] - Sends an arbitrary SSAP command with an optional JSON object payload</li>
            </ul>
        </ul>
    </ul><br />
    <p><strong>Get-Commands </strong><code>get &lt;Name&gt; &lt;Command&gt;</code></p>
    <ul>
        <ul>
            <ul>
                <li><strong>appList</strong> - Returns known and dynamically discovered applications with their WebOS app IDs</li>
                <li><strong>channelList</strong> - Returns the cached TV channel list (run <code>set &lt;Name&gt; getChannelList</code> first)</li>
                <li><strong>inputList</strong> - Returns the cached external input list</li>
                <li><strong>serviceList</strong> - Returns the cached WebOS service list</li>
                <li><strong>systemInfo</strong> - Returns a summary of known TV system and software information readings</li>
            </ul>
        </ul>
    </ul><br />
    <p><strong>Attributes</strong></p>
    <ul>
        <ul>
            <li><strong>disable</strong><br />
            Optional attribute to deactivate the recurring status updates and close the connection. Manual trigger via <code>statusRequest</code> is still possible when connected.<br />
            Valid Values: 0 =&gt; recurring status updates, 1 =&gt; disabled.</li>
            <li><strong>channelGuide</strong><br />
            Optional attribute to enable recurring TV Guide (EPG) updates. Depending on TV and FHEM host, this may cause additional network traffic and CPU load.<br />
            Valid Values: 0 =&gt; disabled, 1 =&gt; enabled.</li>
            <li><strong>pingPresence</strong><br />
            Enables ping-based presence detection for the TV and creates a <code>presence</code> reading (<code>present</code> / <code>absent</code>).<br />
            Valid Values: 0 =&gt; disabled, 1 =&gt; enabled.</li>
            <li><strong>keepAliveCheckTime</strong><br />
            Value in seconds - monitors incoming data on the TCP socket and closes stale connections to prevent FHEM freezes.</li>
            <li><strong>interval</strong><br />
            Polling interval in seconds for status updates (default: 10, minimum: 5).</li>
            <li><strong>port</strong><br />
            Connection mode for the WebSocket port: <code>auto</code> (try WSS 3001 first, fall back to WS 3000), <code>3001</code> (WSS only), or <code>3000</code> (WS only). Default: <code>auto</code>.</li>
            <li><strong>connectTimeout</strong><br />
            Socket connection timeout in seconds (default: 0.1, maximum: 10).</li>
            <li><strong>autoDiscoverApps</strong><br />
            Automatically queries installed launch points after pairing so dynamically installed apps appear in <code>launchApp</code> (default: 1).</li>
            <li><strong>useSubscriptions</strong><br />
            Enables real-time WebOS event subscriptions (audio, foreground app, channel, power state, and current program when <code>channelGuide</code> is active) with automatic re-subscription after QuickStart+ wake-up (default: 1).</li>
            <li><strong>reconnectBackoff</strong><br />
            Enables exponential reconnect backoff (up to 60s) when the TV is unreachable/off; resets immediately once connected (default: 0).</li>
            <li><strong>wakeOnLanMAC</strong><br />
            Network MAC address of the LG TV network interface for Wake-on-LAN.</li>
            <li><strong>wakeOnLanBroadcast</strong><br />
            Broadcast address of the network (e.g. 192.168.0.255, default: 255.255.255.255).</li>
            <li><strong>wakeupCmd</strong><br />
            Command to execute when turning on an absent device. Can be an FHEM command or Perl command enclosed in <code>{}</code>.</li>
        </ul>
    </ul><br />
    <p><strong>Generated Readings/Events</strong></p>
    <ul>
        <ul>
            <li><strong>3D</strong> - Status of 3D playback mode (<code>on</code> / <code>off</code>)</li>
            <li><strong>3DMode</strong> - 3D display pattern (e.g. 2d, 2dto3d, side_side_half)</li>
            <li><strong>channel</strong> - Current TV channel number</li>
            <li><strong>channelCount</strong> - Number of cached channels after <code>getChannelList</code></li>
            <li><strong>channelName</strong> - Current TV channel name</li>
            <li><strong>channelMedia</strong> - Broadcast media / tuner type</li>
            <li><strong>channelCurrentDescription</strong> - Description of current program</li>
            <li><strong>channelCurrentEndTime</strong> - End time of current program</li>
            <li><strong>channelCurrentRating</strong> - Age/content rating of current program</li>
            <li><strong>channelCurrentStartTime</strong> - Start time of current program</li>
            <li><strong>channelCurrentTitle</strong> - Title of current program</li>
            <li><strong>channelNextDescription</strong> - Description of next program</li>
            <li><strong>channelNextEndTime</strong> - End time of next program</li>
            <li><strong>channelNextRating</strong> - Age/content rating of next program</li>
            <li><strong>channelNextStartTime</strong> - Start time of next program</li>
            <li><strong>channelNextTitle</strong> - Title of next program</li>
            <li><strong>country</strong> - Configured country code of the TV</li>
            <li><strong>deviceId</strong> - TV device identifier / MAC address reported by software info</li>
            <li><strong>deviceOS</strong> - Operating system label from WebOS greeting (e.g. <code>webOS</code>)</li>
            <li><strong>deviceOSVersion</strong> - Operating system release version from WebOS greeting</li>
            <li><strong>extInput_&lt;Input&gt;</strong> - Connection state of external input (<code>connect_true</code>, <code>connect_false</code>)</li>
            <li><strong>featuresDvr</strong> - Whether DVR recording feature is reported by the TV (<code>true</code> / <code>false</code>)</li>
            <li><strong>firmwareVersion</strong> - TV firmware version (major.minor)</li>
            <li><strong>input</strong> - Currently active external input</li>
            <li><strong>lastResponse</strong> - Result of the last request (<code>ok</code>, <code>error - &lt;message&gt;</code>)</li>
            <li><strong>launchApp</strong> - Currently active application</li>
            <li><strong>lgKey</strong> - Client key used for authenticated pairing</li>
            <li><strong>modelCode</strong> - Internal firmware model code</li>
            <li><strong>modelName</strong> - Commercial TV model name</li>
            <li><strong>mute</strong> - Current mute state (<code>on</code> / <code>off</code>)</li>
            <li><strong>pairing</strong> - Pairing state (<code>paired</code> / <code>prompt</code> / <code>unpaired</code>)</li>
            <li><strong>power</strong> - Current power state (<code>on</code> / <code>off</code>)</li>
            <li><strong>powerState</strong> - Detailed WebOS power state (e.g. <code>Active</code>, <code>Screen Off</code>, <code>Active Standby</code>)</li>
            <li><strong>presence</strong> - Ping presence state (<code>present</code> / <code>absent</code>)</li>
            <li><strong>productName</strong> - WebOS platform/product name (e.g. <code>webOSTV 24</code>)</li>
            <li><strong>programMode</strong> - TV program mode flag reported by system info</li>
            <li><strong>receiverType</strong> - Broadcast receiver type (e.g. <code>DVB</code>)</li>
            <li><strong>screen</strong> - Display panel state (<code>on</code> / <code>off</code>)</li>
            <li><strong>serialNumber</strong> - TV serial number (if reported)</li>
            <li><strong>service_&lt;Name&gt;</strong> - Available WebOS service version after <code>getServiceList</code></li>
            <li><strong>soundOutput</strong> - Currently active audio output route</li>
            <li><strong>state</strong> - Connection / power state of the TV (<code>on</code>, <code>off</code>, <code>disabled</code>, <code>Initialized</code>)</li>
            <li><strong>volume</strong> - Current volume level (0-100, or -1 if invalid/external)</li>
        </ul>
    </ul>
</ul>

=end html

=begin html_DE

<a name="LGTV_WebOS"></a>
<h3>LGTV_WebOS</h3>
<ul>
    <ul>
        Dieses Modul steuert SmartTVs des Herstellers LG mit dem Betriebssystem WebOS &uuml;ber die Netzwerkschnittstelle (WebSocket / SSAP &uuml;ber Port 3001 WSS oder Port 3000 WS). Es bietet die M&ouml;glichkeit den aktuellen TV-Kanal zu steuern, Apps zu starten und zu schlie&szlig;en, URLs im Browser zu &ouml;ffnen, Bildschirm und Audioausgabe zu steuern, Fernbedienungs- und Tastaturbefehle zu senden sowie den aktuellen Status und Systeminformationen abzufragen.
    </ul>
    <p><br /><strong>Definition </strong><code>define &lt;name&gt; LGTV_WebOS &lt;IP-Adresse&gt;</code><br /></p>
    <ul>
        <ul>
            Bei der Definition eines LGTV_WebOS-Moduls wird eine interne Routine in Gang gesetzt, welche regelm&auml;&szlig;ig (Standard alle 10s, einstellbar &uuml;ber das Attribut <code>interval</code>) den Status des TV abfragt und entsprechende Notify-/FileLog-Definitionen triggert.
        </ul>
    </ul>
    <ul>
        <ul>
            Beispiel: <code>define TV LGTV_WebOS 192.168.0.10</code><br /><br />
        </ul>
    </ul>
    <strong>Set-Kommandos </strong><code>set &lt;Name&gt; &lt;Kommando&gt; [&lt;Parameter&gt;]</code>
    <ul>
        <ul>
            Aktuell werden folgende Kommandos unterst&uuml;tzt:
            <ul>
                <li><strong>connect</strong> - Verbindet sich zum Fernseher unter der definierten IP, f&uuml;hrt beim ersten Mal automatisch ein Pairing durch</li>
                <li><strong>disconnect</strong> - Trennt die aktive WebSocket-Verbindung zum Fernseher</li>
                <li><strong>pairing</strong> - Sendet eine Berechtigungsanfrage an den Fernseher, welche mit der Fernbedienung best&auml;tigt werden muss (wechselt bei Ablehnung des Legacy-Zertifikats mit Fehler 403 automatisch auf ein unsigniertes Manifest f&uuml;r neuere webOS-Versionen)</li>
                <li><strong>statusRequest</strong> - L&ouml;st sofort eine Statusabfrage bei bestehender Verbindung aus</li>
                <li><strong>on</strong> - Schaltet den Fernseher per Wake-on-LAN (<code>wakeOnLanMAC</code>), eigenem <code>wakeupCmd</code> oder SSAP ein (typabh&auml;ngig)</li>
                <li><strong>off</strong> - Schaltet den Fernseher aus, wenn eine Verbindung aktiv ist</li>
                <li><strong>screen</strong> on, off - Schaltet nur das Display ein oder aus, w&auml;hrend Ton und TV aktiv bleiben (unterst&uuml;tzt automatisch webOS 5+ sowie &auml;lteres webOS 4.x)</li>
                <li><strong>pictureMode</strong> &lt;Modus&gt; - Wechselt den Bildmodus des Fernsehers (z.B. vivid, standard, eco, cinema, sports, game, expert1, expert2, filmMaker, aps)</li>
                <li><strong>energySaving</strong> &lt;Modus&gt; - Steuert den Energiesparmodus (off, min, med, max, auto, screen_off, screen_on)</li>
                <li><strong>showHome</strong> - &Ouml;ffnet die WebOS Home-Leiste (Launcher)</li>
                <li><strong>showSettings</strong> - &Ouml;ffnet das Hauptmen&uuml; der Systemeinstellungen</li>
                <li><strong>screenMsg</strong> &lt;Text&gt; - Zeigt f&uuml;r ca. 3-5s eine Toast-Nachricht auf dem Fernseher an</li>
                <li><strong>screenAlert</strong> &lt;Text&gt; - Zeigt einen Hinweisdialog mit OK-Schaltfl&auml;che auf dem Fernseher an</li>
                <li><strong>mute</strong> on, off - Schaltet den Fernseher stumm oder hebt die Stummschaltung auf</li>
                <li><strong>volume</strong> 0-100, Schieberegler - Setzt die Lautst&auml;rke des Fernsehers</li>
                <li><strong>volumeUp</strong> - Erh&ouml;ht die Lautst&auml;rke um den Wert 1</li>
                <li><strong>volumeDown</strong> - Verringert die Lautst&auml;rke um den Wert 1</li>
                <li><strong>soundOutput</strong> &lt;Ausgang&gt; - Wechselt die Audioausgabe (z.B. tv_speaker, external_arc, external_optical, external_speaker, lineout, headphone, bt_soundbar, wisa_speaker)</li>
                <li><strong>channelUp</strong> - Schaltet auf den n&auml;chsten Kanal um</li>
                <li><strong>channelDown</strong> - Schaltet auf den vorherigen Kanal um</li>
                <li><strong>channel</strong> &lt;Nummer|Name&gt; - Schaltet auf die angegebene Kanalnummer (bevorzugt per zwischengespeicherter channelId) oder einen Kanalnamen um</li>
                <li><strong>station</strong> &lt;Name&gt; - Wechselt zu einem zwischengespeicherten Sender anhand seines Namens (Gro&szlig;-/Kleinschreibung und Leerzeichen werden ignoriert)</li>
                <li><strong>launchApp</strong> &lt;Anwendung|AppId&gt; - Startet eine vordefinierte, dynamisch erkannte oder direkt angegebene WebOS App-ID (Achtung: TV ist hier eine Anwendung und kein Ger&auml;teeingang)</li>
                <li><strong>closeApp</strong> [&lt;Anwendung|AppId&gt;] - Schlie&szlig;t die angegebene Anwendung oder ohne Parameter die aktuell aktive Anwendung</li>
                <li><strong>openURL</strong> &lt;http(s)://URL&gt; - &Ouml;ffnet die angegebene URL im Webbrowser des Fernsehers</li>
                <li><strong>input</strong> &lt;Eingang&gt; - W&auml;hlt den Ger&auml;teeingang aus (abh&auml;ngig von Typ und angeschlossenen Ger&auml;ten, z.B. HDMI_1, HDMI_2)</li>
                <li><strong>3D</strong> on, off - Schaltet den 3D-Modus ein oder aus (sofern vom TV unterst&uuml;tzt)</li>
                <li><strong>play</strong> - Play-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>pause</strong> - Pause-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>stop</strong> - Stop-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>rewind</strong> - Zur&uuml;ckspulen-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>fastForward</strong> - Schneller-Vorlauf-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>skipForward</strong> - Vorspringen-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>skipBackward</strong> - Zur&uuml;ckspringen-Befehl (anwendungsabh&auml;ngig)</li>
                <li><strong>remoteControl</strong> &lt;Taste&gt; - Sendet eine Fernbedienungstaste &uuml;ber den WebOS Pointer-Input-Socket (z.B. HOME, BACK, ENTER, UP, DOWN, LEFT, RIGHT, MENU, EXIT, INFO, GUIDE, LIST, PLAY, PAUSE, STOP, RED, GREEN, YELLOW, BLUE, CLICK, 0-9)</li>
                <li><strong>sendText</strong> &lt;Text&gt; - F&uuml;gt Text in ein aktives Eingabefeld auf dem Fernseher ein (WebOS IME)</li>
                <li><strong>sendEnterKey</strong> - Sendet die Eingabetaste (Enter) an ein aktives Eingabefeld</li>
                <li><strong>deleteCharacters</strong> [&lt;Anzahl&gt;] - L&ouml;scht Zeichen aus einem aktiven Eingabefeld (Standard: 1)</li>
                <li><strong>clearInputList</strong> - L&ouml;scht die zwischengespeicherte Liste der Ger&auml;teeing&auml;nge</li>
                <li><strong>clearAppList</strong> - L&ouml;scht die Liste der dynamisch erkannten Anwendungen</li>
                <li><strong>getServiceList</strong> - Fragt die laufenden Dienste des Fernsehers ab</li>
                <li><strong>getChannelList</strong> - Fragt die TV-Senderliste ab und speichert sie zwischen</li>
                <li><strong>getChannelProgramInfo</strong> - Fragt den EPG-Programmplan (aktuelle und n&auml;chste Sendung) ab</li>
                <li><strong>getCurrentProgramInfo</strong> - Fragt Informationen zur aktuell laufenden Sendung ab (Titel, Beschreibung, Altersfreigabe, Zeiten)</li>
                <li><strong>getAppList</strong> - Fragt alle installierten Anwendungen ab</li>
                <li><strong>getLaunchPoints</strong> - Fragt die startbaren Anwendungen ab</li>
                <li><strong>getExternalInputList</strong> - Fragt die externen Eing&auml;nge ab</li>
                <li><strong>getSystemInfo</strong> - Fragt Systeminformationen des TV ab (modelName, receiverType, serialNumber)</li>
                <li><strong>getSoftwareInfo</strong> - Fragt Software-/Firmware-Informationen ab (productName, firmwareVersion, deviceId)</li>
                <li><strong>getPowerState</strong> - Fragt den aktuellen WebOS Power-/Bildschirmstatus ab</li>
                <li><strong>getSoundOutput</strong> - Fragt die aktuelle Audioausgabe ab</li>
                <li><strong>rawCommand</strong> &lt;ssap://uri&gt; [&lt;JSON-Payload&gt;] - Sendet einen beliebigen SSAP-Befehl mit optionalem JSON-Objekt als Payload</li>
            </ul>
        </ul>
    </ul><br />
    <p><strong>Get-Kommandos </strong><code>get &lt;Name&gt; &lt;Kommando&gt;</code></p>
    <ul>
        <ul>
            <ul>
                <li><strong>appList</strong> - Zeigt bekannte und dynamisch erkannte Anwendungen mit ihren WebOS App-IDs</li>
                <li><strong>channelList</strong> - Zeigt die zwischengespeicherte Senderliste (zuvor <code>set &lt;Name&gt; getChannelList</code> ausf&uuml;hren)</li>
                <li><strong>inputList</strong> - Zeigt die zwischengespeicherte Liste der externen Eing&auml;nge</li>
                <li><strong>serviceList</strong> - Zeigt die zwischengespeicherte Liste der WebOS-Dienste</li>
                <li><strong>systemInfo</strong> - Zeigt eine &Uuml;bersicht der bekannten System- und Software-Readings</li>
            </ul>
        </ul>
    </ul><br />
    <p><strong>Attribute</strong></p>
    <ul>
        <ul>
            <li><strong>disable</strong><br />
            Optionales Attribut zur Deaktivierung des zyklischen Status-Updates und Trennung der Verbindung. Ein manuelles Update via <code>statusRequest</code> bleibt bei bestehender Verbindung m&ouml;glich.<br />
            M&ouml;gliche Werte: 0 =&gt; aktiv, 1 =&gt; deaktiviert.</li>
            <li><strong>channelGuide</strong><br />
            Optionales Attribut zur Aktivierung der zyklischen Updates des TV-Guides (EPG). Dies kann je nach Hardware zus&auml;tzlichen Netzwerkverkehr und CPU-Last verursachen.<br />
            M&ouml;gliche Werte: 0 =&gt; deaktiviert, 1 =&gt; aktiviert.</li>
            <li><strong>wakeOnLanMAC</strong><br />
            MAC-Adresse der Netzwerkkarte des LG TV f&uuml;r Wake-on-LAN.</li>
            <li><strong>wakeOnLanBroadcast</strong><br />
            Broadcast-Netzwerkadresse (z.B. 192.168.0.255, Standard: 255.255.255.255).</li>
            <li><strong>pingPresence</strong><br />
            Aktiviert die Anwesenheitserkennung per Ping (Reading <code>presence</code>).<br />
            M&ouml;gliche Werte: 0 =&gt; deaktiviert, 1 =&gt; aktiviert.</li>
            <li><strong>keepAliveCheckTime</strong><br />
            Wert in Sekunden - kontrolliert ob innerhalb der angegebenen Zeit noch Daten &uuml;ber die TCP-Schnittstelle eintreffen und verhindert so FHEM-Freezes.</li>
            <li><strong>interval</strong><br />
            Abfrageintervall in Sekunden f&uuml;r zyklische Statusabfragen (Standard: 10, Minimum: 5).</li>
            <li><strong>port</strong><br />
            Verbindungsmodus f&uuml;r den WebSocket-Port: <code>auto</code> (zuerst WSS 3001, Fallback WS 3000), <code>3001</code> (nur WSS) oder <code>3000</code> (nur WS). Standard: <code>auto</code>.</li>
            <li><strong>connectTimeout</strong><br />
            Verbindungs-Timeout in Sekunden f&uuml;r den Socket-Aufbau (Standard: 0.1, Maximum: 10).</li>
            <li><strong>autoDiscoverApps</strong><br />
            Fragt nach dem Pairing automatisch die installierten Apps (LaunchPoints) ab, sodass diese in <code>launchApp</code> verf&uuml;gbar sind (Standard: 1).</li>
            <li><strong>useSubscriptions</strong><br />
            Aktiviert Echtzeit-Subscriptions f&uuml;r Audio, Vordergrund-App, Kanal, Power-Status und laufendes Programm (bei aktivem <code>channelGuide</code>) inkl. automatischer Erneuerung nach QuickStart+ Aufwachen (Standard: 1).</li>
            <li><strong>reconnectBackoff</strong><br />
            Aktiviert schrittweises Backoff des Reconnect-Intervalls (bis max. 60s), solange der TV nicht erreichbar ist (Standard: 0).</li>
            <li><strong>wakeupCmd</strong><br />
            Befehl zum Einschalten des LG TV. M&ouml;glich ist ein FHEM-Befehl oder Perl-Code in <code>{}</code>.</li>
        </ul>
    </ul><br />
    <p><strong>Generierte Readings/Events:</strong></p>
    <ul>
        <ul>
            <li><strong>3D</strong> - Status des 3D-Wiedergabemodus (<code>on</code> / <code>off</code>)</li>
            <li><strong>3DMode</strong> - Anzeigemodus (2d, 2dto3d, side_side_half, line_interleave_half, column_interleave, check_board)</li>
            <li><strong>channel</strong> - Die Nummer des aktuellen TV-Kanals</li>
            <li><strong>channelCount</strong> - Anzahl der zwischengespeicherten Kan&auml;le nach <code>getChannelList</code></li>
            <li><strong>channelName</strong> - Der Name des aktuellen TV-Kanals</li>
            <li><strong>channelMedia</strong> - Senderinformation</li>
            <li><strong>channelCurrentDescription</strong> - Beschreibung der laufenden Sendung</li>
            <li><strong>channelCurrentEndTime</strong> - Ende der laufenden Sendung</li>
            <li><strong>channelCurrentRating</strong> - Altersfreigabe / Rating der laufenden Sendung</li>
            <li><strong>channelCurrentStartTime</strong> - Start der laufenden Sendung</li>
            <li><strong>channelCurrentTitle</strong> - Der Name der laufenden Sendung</li>
            <li><strong>channelNextDescription</strong> - Beschreibung der n&auml;chsten Sendung</li>
            <li><strong>channelNextEndTime</strong> - Ende der n&auml;chsten Sendung</li>
            <li><strong>channelNextRating</strong> - Altersfreigabe / Rating der n&auml;chsten Sendung</li>
            <li><strong>channelNextStartTime</strong> - Start der n&auml;chsten Sendung</li>
            <li><strong>channelNextTitle</strong> - Der Name der n&auml;chsten Sendung</li>
            <li><strong>country</strong> - Konfiguriertes Land des TV</li>
            <li><strong>deviceId</strong> - Ger&auml;te-ID / MAC-Adresse aus den Software-Informationen</li>
            <li><strong>deviceOS</strong> - Betriebssystem-Label aus dem WebOS-Hello-Event (z.B. <code>webOS</code>)</li>
            <li><strong>deviceOSVersion</strong> - Release-Version des Betriebssystems aus dem WebOS-Hello-Event</li>
            <li><strong>extInput_&lt;Ger&auml;teeingang&gt;</strong> - Status der Eingangsquelle (<code>connect_true</code>, <code>connect_false</code>)</li>
            <li><strong>featuresDvr</strong> - Gibt an, ob DVR-Aufnahmefunktion gemeldet wird (<code>true</code> / <code>false</code>)</li>
            <li><strong>firmwareVersion</strong> - Installierte Firmware-Version (major.minor)</li>
            <li><strong>input</strong> - Derzeit aktiver Ger&auml;teeingang</li>
            <li><strong>lastResponse</strong> - Status der letzten Anfrage (<code>ok</code>, <code>error - &lt;Fehlertext&gt;</code>)</li>
            <li><strong>launchApp</strong> - Gegenw&auml;rtig aktive Anwendung</li>
            <li><strong>lgKey</strong> - Der Client-Key, der f&uuml;r die Verbindung verwendet wird</li>
            <li><strong>modelCode</strong> - Interner Firmware-Modellcode</li>
            <li><strong>modelName</strong> - Modellbezeichnung des Fernsehers</li>
            <li><strong>mute</strong> - Der aktuelle Stumm-Status (<code>on</code> =&gt; Stumm, <code>off</code> =&gt; Laut)</li>
            <li><strong>pairing</strong> - Der Status des Pairing (<code>paired</code> / <code>prompt</code> / <code>unpaired</code>)</li>
            <li><strong>power</strong> - Aktueller Power-Status (<code>on</code> / <code>off</code>)</li>
            <li><strong>powerState</strong> - Detaillierter WebOS-Power-Status (z.B. <code>Active</code>, <code>Screen Off</code>, <code>Active Standby</code>)</li>
            <li><strong>presence</strong> - Der aktuelle Ping-Status (<code>present</code> / <code>absent</code>)</li>
            <li><strong>productName</strong> - WebOS-Plattformname (z.B. <code>webOSTV 24</code>)</li>
            <li><strong>programMode</strong> - Gemeldeter Programm-Modus aus den Systeminformationen</li>
            <li><strong>receiverType</strong> - Empfangsart / Tunertyp (z.B. <code>DVB</code>)</li>
            <li><strong>screen</strong> - Status des Bildschirms (<code>on</code> / <code>off</code>)</li>
            <li><strong>serialNumber</strong> - Seriennummer des Fernsehers (falls gemeldet)</li>
            <li><strong>service_&lt;Name&gt;</strong> - Verf&uuml;gbarer WebOS-Dienst nach <code>getServiceList</code></li>
            <li><strong>soundOutput</strong> - Aktuell aktive Audioausgabe</li>
            <li><strong>state</strong> - Status des Fernsehers (<code>on</code>, <code>off</code>, <code>disabled</code>, <code>Initialized</code>)</li>
            <li><strong>volume</strong> - Der aktuelle Lautst&auml;rkepegel (-1, 0-100; -1 = invalider Wert)</li>
        </ul>
    </ul>
</ul>

=end html_DE

=for :application/json;q=META.json 82_LGTV_WebOS.pm
{
  "abstract": "Module for Controls LG SmartTVs run with WebOS Operating System",
  "x_lang": {
    "de": {
      "abstract": "Modul zur Steuerung von LG SmartTVs mit WebOS Betriebssystem"
    }
  },
  "keywords": [
    "fhem-mod-device",
    "fhem-core",
    "Multimedia",
    "TV",
    "LG"
  ],
  "release_status": "stable",
  "license": "GPL_3",
  "version": "v4.0.0",
  "author": [
    "Marko Oldenburg <fhemdevelopment@cooltux.net>"
  ],
  "x_fhem_maintainer": [
    "CoolTux"
  ],
  "x_fhem_maintainer_github": [
    "CoolTuxNet"
  ],
  "prereqs": {
    "runtime": {
      "requires": {
        "FHEM": 5.00918799,
        "perl": 5.016,
        "Meta": 1,
        "JSON": 1,
        "Date::Parse": 0,
        "Try::Tiny": 0,
        "IO::Socket::SSL": 0
      },
      "recommends": {
        "JSON": 0
      },
      "suggests": {
        "Cpanel::JSON::XS": 0,
        "JSON::XS": 0
      }
    }
  }
}
=end :application/json;q=META.json

=cut
