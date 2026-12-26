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
        'disable:0,1 '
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

<a id="LGTV_WebOS"></a>
<h3>LGTV_WebOS</h3>
<ul>
    <p>This module controls SmartTVs from LG based on WebOS as operating system via network (WebSocket / SSAP over port 3001 WSS or port 3000 WS). It offers switching TV channels, starting and closing applications, opening URLs in the browser, controlling audio, picture, and screen state, sending remote control and keyboard commands, real-time event subscriptions, as well as querying the current status and device information.</p>

    <a id="LGTV_WebOS-define"></a>
    <h4>Define</h4>
    <ul>
        <code>define &lt;name&gt; LGTV_WebOS &lt;IP-Address&gt;</code><br /><br />
        When an LGTV_WebOS device is defined, an internal routine connects to the TV, pairs on first use (confirm the prompt on the TV screen with the remote control), starts real-time subscriptions, and polls the TV status periodically (default every 10s, configurable via the <code>interval</code> attribute).<br /><br />
        Example:<br />
        <code>define TV LGTV_WebOS 192.168.0.10</code>
    </ul>

    <a id="LGTV_WebOS-set"></a>
    <h4>Set</h4>
    <ul>
        <code>set &lt;name&gt; &lt;command&gt; [&lt;parameter&gt;]</code><br /><br />
        <ul>
            <li><a id="LGTV_WebOS-set-connect"></a><code>connect</code><br />
            Connects to the TV at the defined address. When triggered the first time, a pairing is conducted.</li>
            <li><a id="LGTV_WebOS-set-disconnect"></a><code>disconnect</code><br />
            Closes the active WebSocket connection (and pointer input socket) to the TV.</li>
            <li><a id="LGTV_WebOS-set-reconnect"></a><code>reconnect</code><br />
            Closes any existing connection, resets reconnect backoff, and opens a fresh WebSocket connection to the TV (unless disabled).</li>
            <li><a id="LGTV_WebOS-set-pairing"></a><code>pairing</code><br />
            Sends a pairing request to the TV which needs to be confirmed by the user with the remote control. Automatically retries with an unsigned manifest if newer webOS firmware rejects the legacy certificate with error 403.</li>
            <li><a id="LGTV_WebOS-set-statusRequest"></a><code>statusRequest</code><br />
            Triggers an immediate full refresh on an active connection (status queries, system/software info, sound output, launch points if <code>autoDiscoverApps</code> is active, and EPG while watching Live TV), or connects immediately if disconnected and not disabled.</li>
            <li><a id="LGTV_WebOS-set-on"></a><code>on</code><br />
            Turns the TV on using Wake-on-LAN (<code>wakeOnLanMAC</code>), custom <code>wakeupCmd</code>, or SSAP <code>powerOn</code> (depending on device model and standby settings). Resets reconnect backoff and schedules a quick reconnect after Wake-on-LAN or <code>wakeupCmd</code>.</li>
            <li><a id="LGTV_WebOS-set-off"></a><code>off</code><br />
            Turns the TV off when an active connection is established (with automatic fallback to <code>ssap://system/power/turnOff</code> on 404).</li>
            <li><a id="LGTV_WebOS-set-screen"></a><code>screen &lt;on|off&gt;</code><br />
            Turns only the TV display panel on or off while keeping the TV and audio active. Supports both webOS 5+ and legacy webOS 4.x endpoints automatically.</li>
            <li><a id="LGTV_WebOS-set-pictureMode"></a><code>pictureMode &lt;vivid|standard|eco|cinema|sports|game|expert1|expert2|filmMaker|aps&gt;</code><br />
            Switches the TV picture mode.</li>
            <li><a id="LGTV_WebOS-set-energySaving"></a><code>energySaving &lt;off|min|med|max|auto|screen_off|screen_on&gt;</code><br />
            Controls the energy-saving mode. Setting <code>screen_off</code> turns off the display panel while audio continues playing.</li>
            <li><a id="LGTV_WebOS-set-showHome"></a><code>showHome</code><br />
            Opens the WebOS Home launcher bar.</li>
            <li><a id="LGTV_WebOS-set-showSettings"></a><code>showSettings</code><br />
            Opens the TV system settings menu.</li>
            <li><a id="LGTV_WebOS-set-screenMsg"></a><code>screenMsg &lt;text&gt;</code><br />
            Displays a toast message for 3-5s on the TV screen.</li>
            <li><a id="LGTV_WebOS-set-screenAlert"></a><code>screenAlert &lt;text&gt;</code><br />
            Displays an interactive alert dialog with an OK button on the TV screen.</li>
            <li><a id="LGTV_WebOS-set-mute"></a><code>mute &lt;on|off&gt;</code><br />
            Mutes or unmutes the TV audio.</li>
            <li><a id="LGTV_WebOS-set-volume"></a><code>volume &lt;0-100&gt;</code><br />
            Sets the volume level (0-100, slider).</li>
            <li><a id="LGTV_WebOS-set-volumeUp"></a><code>volumeUp</code><br />
            Increases the volume by 1.</li>
            <li><a id="LGTV_WebOS-set-volumeDown"></a><code>volumeDown</code><br />
            Decreases the volume by 1.</li>
            <li><a id="LGTV_WebOS-set-soundOutput"></a><code>soundOutput &lt;output&gt;</code><br />
            Switches the audio output (e.g. <code>tv_speaker</code>, <code>external_arc</code>, <code>external_optical</code>, <code>external_speaker</code>, <code>lineout</code>, <code>headphone</code>, <code>bt_soundbar</code>, <code>tv_external_speaker</code>, <code>tv_speaker_headphone</code>, <code>wisa_speaker</code>).</li>
            <li><a id="LGTV_WebOS-set-channelUp"></a><code>channelUp</code><br />
            Switches the channel to the next one (falls back to the cached channel list if native stepping returns an error).</li>
            <li><a id="LGTV_WebOS-set-channelDown"></a><code>channelDown</code><br />
            Switches the channel to the previous one (falls back to the cached channel list if native stepping returns an error).</li>
            <li><a id="LGTV_WebOS-set-channel"></a><code>channel &lt;number|name&gt;</code><br />
            Switches to the specified channel number (resolved via cached <code>channelId</code> if available) or cached channel name.</li>
            <li><a id="LGTV_WebOS-set-station"></a><code>station &lt;name&gt;</code><br />
            Switches to a cached TV station by name (case- and whitespace-insensitive; run <code>getChannelList</code> first).</li>
            <li><a id="LGTV_WebOS-set-3D"></a><code>3D &lt;on|off&gt;</code><br />
            Turns 3D playback mode on or off (for TVs supporting 3D).</li>
            <li><a id="LGTV_WebOS-set-play"></a><code>play</code><br />
            Media playback play command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-pause"></a><code>pause</code><br />
            Media playback pause command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-stop"></a><code>stop</code><br />
            Media playback stop command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-rewind"></a><code>rewind</code><br />
            Media playback rewind command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-fastForward"></a><code>fastForward</code><br />
            Media playback fast-forward command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-skipForward"></a><code>skipForward</code><br />
            Media playback skip-forward command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-skipBackward"></a><code>skipBackward</code><br />
            Media playback skip-backward command (application-dependent).</li>
            <li><a id="LGTV_WebOS-set-remoteControl"></a><code>remoteControl &lt;button&gt;</code><br />
            Sends a virtual remote control button via the WebOS pointer input socket (e.g. <code>HOME</code>, <code>BACK</code>, <code>ENTER</code>, <code>UP</code>, <code>DOWN</code>, <code>LEFT</code>, <code>RIGHT</code>, <code>MENU</code>, <code>EXIT</code>, <code>INFO</code>, <code>GUIDE</code>, <code>LIST</code>, <code>PLAY</code>, <code>PAUSE</code>, <code>STOP</code>, <code>RED</code>, <code>GREEN</code>, <code>YELLOW</code>, <code>BLUE</code>, <code>CLICK</code>, <code>0</code>-<code>9</code>).</li>
            <li><a id="LGTV_WebOS-set-sendText"></a><code>sendText &lt;text&gt;</code><br />
            Inserts text into an active on-screen text input field via WebOS IME.</li>
            <li><a id="LGTV_WebOS-set-sendEnterKey"></a><code>sendEnterKey</code><br />
            Sends the Enter/Submit key to an active on-screen text input field.</li>
            <li><a id="LGTV_WebOS-set-deleteCharacters"></a><code>deleteCharacters [&lt;count&gt;]</code><br />
            Deletes characters backwards from an active on-screen text input field (default: 1).</li>
            <li><a id="LGTV_WebOS-set-openURL"></a><code>openURL &lt;http(s)://url&gt;</code><br />
            Opens the specified URL in the TV's built-in web browser.</li>
            <li><a id="LGTV_WebOS-set-launchApp"></a><code>launchApp &lt;application|appId&gt;</code><br />
            Launches a built-in, dynamically discovered, or raw WebOS application ID (case-insensitive matching with aliases such as <code>livetv</code>, <code>youtube</code>, <code>amazon</code>, <code>netflix</code>, <code>browser</code>; Note: <code>TV</code> is an application in LG's terms and not an external input).</li>
            <li><a id="LGTV_WebOS-set-closeApp"></a><code>closeApp [&lt;application|appId&gt;]</code><br />
            Closes the specified application, or the currently active foreground application if omitted.</li>
            <li><a id="LGTV_WebOS-set-input"></a><code>input &lt;inputLabel|inputId&gt;</code><br />
            Selects a discovered external input connection (e.g. <code>HDMI_1</code>, <code>HDMI_2</code>), switches back to <code>LiveTV</code>, or sends a raw WebOS <code>inputId</code> directly.</li>
            <li><a id="LGTV_WebOS-set-clearInputList"></a><code>clearInputList</code><br />
            Clears the cached list of external inputs.</li>
            <li><a id="LGTV_WebOS-set-clearAppList"></a><code>clearAppList</code><br />
            Clears the cached list of dynamically discovered applications.</li>
            <li><a id="LGTV_WebOS-set-getServiceList"></a><code>getServiceList</code><br />
            Queries the running services on WebOS and updates <code>service_*</code> readings.</li>
            <li><a id="LGTV_WebOS-set-getChannelList"></a><code>getChannelList</code><br />
            Queries and caches the TV channel list (updates <code>channelCount</code>).</li>
            <li><a id="LGTV_WebOS-set-getChannelProgramInfo"></a><code>getChannelProgramInfo</code><br />
            Queries the EPG schedule (current and next program) for the active channel.</li>
            <li><a id="LGTV_WebOS-set-getCurrentProgramInfo"></a><code>getCurrentProgramInfo</code><br />
            Queries lightweight current program information (title, description, rating, start/end time).</li>
            <li><a id="LGTV_WebOS-set-getAppList"></a><code>getAppList</code><br />
            Queries and caches installed user applications via <code>listApps</code>.</li>
            <li><a id="LGTV_WebOS-set-getLaunchPoints"></a><code>getLaunchPoints</code><br />
            Queries and caches user-launchable applications via <code>listLaunchPoints</code>.</li>
            <li><a id="LGTV_WebOS-set-getExternalInputList"></a><code>getExternalInputList</code><br />
            Queries connected external input devices.</li>
            <li><a id="LGTV_WebOS-set-getSystemInfo"></a><code>getSystemInfo</code><br />
            Queries TV system information (<code>modelName</code>, <code>receiverType</code>, <code>serialNumber</code>, <code>featuresDvr</code>, <code>programMode</code>).</li>
            <li><a id="LGTV_WebOS-set-getSoftwareInfo"></a><code>getSoftwareInfo</code><br />
            Queries TV software/firmware information (<code>productName</code>, <code>firmwareVersion</code>, <code>modelCode</code>, <code>deviceId</code>, <code>country</code>).</li>
            <li><a id="LGTV_WebOS-set-getPowerState"></a><code>getPowerState</code><br />
            Queries the current WebOS power/screen state.</li>
            <li><a id="LGTV_WebOS-set-getSoundOutput"></a><code>getSoundOutput</code><br />
            Queries the current audio output setting.</li>
            <li><a id="LGTV_WebOS-set-rawCommand"></a><code>rawCommand &lt;ssap://uri&gt; [&lt;jsonPayload&gt;]</code><br />
            Sends an arbitrary SSAP command with an optional JSON object payload.</li>
        </ul>
    </ul>

    <a id="LGTV_WebOS-get"></a>
    <h4>Get</h4>
    <ul>
        <code>get &lt;name&gt; &lt;command&gt;</code><br /><br />
        <ul>
            <li><a id="LGTV_WebOS-get-appList"></a><code>appList</code><br />
            Returns known and dynamically discovered applications with their WebOS app IDs.</li>
            <li><a id="LGTV_WebOS-get-channelList"></a><code>channelList</code><br />
            Returns the cached TV channel list (run <code>set &lt;name&gt; getChannelList</code> first).</li>
            <li><a id="LGTV_WebOS-get-inputList"></a><code>inputList</code><br />
            Returns the cached external input list (including inputId, port, and appId).</li>
            <li><a id="LGTV_WebOS-get-serviceList"></a><code>serviceList</code><br />
            Returns the cached WebOS service list (run <code>set &lt;name&gt; getServiceList</code> first).</li>
            <li><a id="LGTV_WebOS-get-systemInfo"></a><code>systemInfo</code><br />
            Returns a summary of known TV system and software information readings.</li>
        </ul>
    </ul>

    <a id="LGTV_WebOS-attr"></a>
    <h4>Attributes</h4>
    <ul>
        <li><a id="LGTV_WebOS-attr-disable"></a><code>disable &lt;0|1&gt;</code><br />
        Optional attribute to deactivate recurring status updates and close the connection. Manual trigger via <code>statusRequest</code> is still possible when connected.<br />
        Valid values: <code>0</code> =&gt; active, <code>1</code> =&gt; disabled.</li>
        <li><a id="LGTV_WebOS-attr-channelGuide"></a><code>channelGuide &lt;0|1&gt;</code><br />
        Optional attribute to enable recurring TV Guide (EPG) updates and current program subscriptions. Depending on TV and FHEM host, this may cause additional network traffic and CPU load.<br />
        Valid values: <code>0</code> =&gt; disabled (default), <code>1</code> =&gt; enabled.</li>
        <li><a id="LGTV_WebOS-attr-pingPresence"></a><code>pingPresence &lt;0|1&gt;</code><br />
        Enables non-blocking ping-based presence detection for the TV and creates a <code>presence</code> reading (<code>present</code> / <code>absent</code>).<br />
        Valid values: <code>0</code> =&gt; disabled (default), <code>1</code> =&gt; enabled.</li>
        <li><a id="LGTV_WebOS-attr-keepAliveCheckTime"></a><code>keepAliveCheckTime &lt;seconds&gt;</code><br />
        Value in seconds - monitors unanswered requests on the TCP socket and closes stale/half-open connections to prevent FHEM freezes.</li>
        <li><a id="LGTV_WebOS-attr-interval"></a><code>interval &lt;seconds&gt;</code><br />
        Polling interval in seconds for cyclic status updates (default: <code>10</code>, minimum: <code>5</code>).</li>
        <li><a id="LGTV_WebOS-attr-port"></a><code>port &lt;auto|3001|3000&gt;</code><br />
        Connection mode for the WebSocket port: <code>auto</code> (try WSS 3001 first, fall back to WS 3000), <code>3001</code> (WSS only), or <code>3000</code> (WS only). Default: <code>auto</code>.</li>
        <li><a id="LGTV_WebOS-attr-connectTimeout"></a><code>connectTimeout &lt;seconds&gt;</code><br />
        Socket connection timeout in seconds (default: <code>0.1</code>, maximum: <code>10</code>).</li>
        <li><a id="LGTV_WebOS-attr-autoDiscoverApps"></a><code>autoDiscoverApps &lt;0|1&gt;</code><br />
        Automatically queries installed launch points after pairing so dynamically installed apps appear in <code>launchApp</code> (default: <code>1</code>).</li>
        <li><a id="LGTV_WebOS-attr-useSubscriptions"></a><code>useSubscriptions &lt;0|1&gt;</code><br />
        Enables real-time WebOS event subscriptions (audio, foreground app, channel, power state, and current program when <code>channelGuide</code> is active) with automatic re-subscription after QuickStart+ wake-up (default: <code>1</code>).</li>
        <li><a id="LGTV_WebOS-attr-reconnectBackoff"></a><code>reconnectBackoff &lt;0|1&gt;</code><br />
        Enables exponential reconnect backoff (up to 60s) when the TV is unreachable/off; resets immediately once connected (default: <code>0</code>).</li>
        <li><a id="LGTV_WebOS-attr-wakeOnLanMAC"></a><code>wakeOnLanMAC &lt;AA:BB:CC:DD:EE:FF&gt;</code><br />
        Network MAC address of the LG TV network interface for Wake-on-LAN.</li>
        <li><a id="LGTV_WebOS-attr-wakeOnLanBroadcast"></a><code>wakeOnLanBroadcast &lt;IPv4&gt;</code><br />
        Broadcast address of the network (e.g. <code>192.168.0.255</code>, default: <code>255.255.255.255</code>).</li>
        <li><a id="LGTV_WebOS-attr-wakeupCmd"></a><code>wakeupCmd &lt;command&gt;</code><br />
        Command to execute when turning on an absent device. Can be an FHEM command or Perl command enclosed in <code>{}</code>.</li>
        <li><a href="#readingFnAttributes">readingFnAttributes</a></li>
    </ul>

    <a id="LGTV_WebOS-readings"></a>
    <h4>Generated Readings/Events</h4>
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
        <li><strong>channelCurrentTime</strong> - Formatted time span of current program (<code>HH:MM - HH:MM</code>)</li>
        <li><strong>channelCurrentTitle</strong> - Title of current program</li>
        <li><strong>channelNextDescription</strong> - Description of next program</li>
        <li><strong>channelNextEndTime</strong> - End time of next program</li>
        <li><strong>channelNextRating</strong> - Age/content rating of next program</li>
        <li><strong>channelNextStartTime</strong> - Start time of next program</li>
        <li><strong>channelNextTime</strong> - Formatted time span of next program (<code>HH:MM - HH:MM</code>)</li>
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
        <li><strong>lgKey</strong> - Client key used for authenticated pairing (also persisted in FHEM KeyValue store)</li>
        <li><strong>modelCode</strong> - Internal firmware model code</li>
        <li><strong>modelName</strong> - Commercial TV model name</li>
        <li><strong>mute</strong> - Current mute state (<code>on</code> / <code>off</code>)</li>
        <li><strong>pairing</strong> - Pairing state (<code>paired</code> / <code>prompt</code> / <code>unpaired</code>)</li>
        <li><strong>power</strong> - Current power state (<code>on</code> / <code>off</code>; also transitions to <code>off</code> during QuickStart+/Always Ready standby states such as <code>Active Standby</code> or <code>Suspend</code>)</li>
        <li><strong>powerState</strong> - Detailed WebOS power state (e.g. <code>Active</code>, <code>Screen Off</code>, <code>Active Standby</code>, <code>Suspend</code>, <code>Standby</code>, <code>Shutting Down</code>, <code>Power Off</code>)</li>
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

=end html

=begin html_DE

<a id="LGTV_WebOS"></a>
<h3>LGTV_WebOS</h3>
<ul>
    <p>Dieses Modul steuert SmartTVs des Herstellers LG mit dem Betriebssystem WebOS &uuml;ber die Netzwerkschnittstelle (WebSocket / SSAP &uuml;ber Port 3001 WSS oder Port 3000 WS). Es bietet die M&ouml;glichkeit den aktuellen TV-Kanal zu steuern, Apps zu starten und zu schlie&szlig;en, URLs im Browser zu &ouml;ffnen, Bildschirm-, Bild- und Audioausgabe zu steuern, Fernbedienungs- und Tastaturbefehle zu senden, Echtzeit-Events zu abonnieren sowie den aktuellen Status und Systeminformationen abzufragen.</p>

    <a id="LGTV_WebOS-define"></a>
    <h4>Define</h4>
    <ul>
        <code>define &lt;name&gt; LGTV_WebOS &lt;IP-Adresse&gt;</code><br /><br />
        Bei der Definition eines LGTV_WebOS-Moduls baut eine interne Routine die Verbindung zum Fernseher auf, f&uuml;hrt beim ersten Mal ein Pairing durch (Best&auml;tigung auf dem TV-Bildschirm per Fernbedienung), startet Echtzeit-Subscriptions und fragt regelm&auml;&szlig;ig den Status ab (Standard alle 10s, einstellbar &uuml;ber das Attribut <code>interval</code>).<br /><br />
        Beispiel:<br />
        <code>define TV LGTV_WebOS 192.168.0.10</code>
    </ul>

    <a id="LGTV_WebOS-set"></a>
    <h4>Set</h4>
    <ul>
        <code>set &lt;Name&gt; &lt;Kommando&gt; [&lt;Parameter&gt;]</code><br /><br />
        <ul>
            <li><a id="LGTV_WebOS-set-connect"></a><code>connect</code><br />
            Verbindet sich zum Fernseher unter der definierten IP und f&uuml;hrt beim ersten Mal automatisch ein Pairing durch.</li>
            <li><a id="LGTV_WebOS-set-disconnect"></a><code>disconnect</code><br />
            Trennt die aktive WebSocket-Verbindung (inkl. Pointer-Socket) zum Fernseher.</li>
            <li><a id="LGTV_WebOS-set-reconnect"></a><code>reconnect</code><br />
            Trennt eine bestehende Verbindung, setzt ein aktives Reconnect-Backoff zur&uuml;ck und baut eine frische WebSocket-Verbindung zum Fernseher auf (sofern nicht deaktiviert).</li>
            <li><a id="LGTV_WebOS-set-pairing"></a><code>pairing</code><br />
            Sendet eine Berechtigungsanfrage an den Fernseher, welche mit der Fernbedienung best&auml;tigt werden muss. Wechselt bei Ablehnung des Legacy-Zertifikats mit Fehler 403 automatisch auf ein unsigniertes Manifest f&uuml;r neuere webOS-Versionen.</li>
            <li><a id="LGTV_WebOS-set-statusRequest"></a><code>statusRequest</code><br />
            L&ouml;st sofort eine vollst&auml;ndige Aktualisierung bei bestehender Verbindung aus (Statusabfragen, System-/Softwareinfos, Audioausgabe, LaunchPoints bei aktivem <code>autoDiscoverApps</code> sowie EPG bei Live-TV) oder verbindet sich sofort, sofern getrennt und nicht deaktiviert.</li>
            <li><a id="LGTV_WebOS-set-on"></a><code>on</code><br />
            Schaltet den Fernseher per Wake-on-LAN (<code>wakeOnLanMAC</code>), eigenem <code>wakeupCmd</code> oder SSAP <code>powerOn</code> ein (typabh&auml;ngig). Nach Wake-on-LAN oder <code>wakeupCmd</code> wird das Reconnect-Backoff zur&uuml;ckgesetzt und ein schneller Wiederverbindungs-Versuch eingeplant.</li>
            <li><a id="LGTV_WebOS-set-off"></a><code>off</code><br />
            Schaltet den Fernseher aus, wenn eine Verbindung aktiv ist (mit automatischem Fallback auf <code>ssap://system/power/turnOff</code> bei Fehler 404).</li>
            <li><a id="LGTV_WebOS-set-screen"></a><code>screen &lt;on|off&gt;</code><br />
            Schaltet nur das Display ein oder aus, w&auml;hrend Ton und TV aktiv bleiben. Unterst&uuml;tzt automatisch webOS 5+ sowie &auml;lteres webOS 4.x.</li>
            <li><a id="LGTV_WebOS-set-pictureMode"></a><code>pictureMode &lt;vivid|standard|eco|cinema|sports|game|expert1|expert2|filmMaker|aps&gt;</code><br />
            Wechselt den Bildmodus des Fernsehers.</li>
            <li><a id="LGTV_WebOS-set-energySaving"></a><code>energySaving &lt;off|min|med|max|auto|screen_off|screen_on&gt;</code><br />
            Steuert den Energiesparmodus. Bei <code>screen_off</code> wird das Panel abgeschaltet, w&auml;hrend der Ton weiterl&auml;uft.</li>
            <li><a id="LGTV_WebOS-set-showHome"></a><code>showHome</code><br />
            &Ouml;ffnet die WebOS Home-Leiste (Launcher).</li>
            <li><a id="LGTV_WebOS-set-showSettings"></a><code>showSettings</code><br />
            &Ouml;ffnet das Hauptmen&uuml; der Systemeinstellungen.</li>
            <li><a id="LGTV_WebOS-set-screenMsg"></a><code>screenMsg &lt;Text&gt;</code><br />
            Zeigt f&uuml;r ca. 3-5s eine Toast-Nachricht auf dem Fernseher an.</li>
            <li><a id="LGTV_WebOS-set-screenAlert"></a><code>screenAlert &lt;Text&gt;</code><br />
            Zeigt einen interaktiven Hinweisdialog mit OK-Schaltfl&auml;che auf dem Fernseher an.</li>
            <li><a id="LGTV_WebOS-set-mute"></a><code>mute &lt;on|off&gt;</code><br />
            Schaltet den Fernseher stumm oder hebt die Stummschaltung auf.</li>
            <li><a id="LGTV_WebOS-set-volume"></a><code>volume &lt;0-100&gt;</code><br />
            Setzt die Lautst&auml;rke des Fernsehers (0-100, Schieberegler).</li>
            <li><a id="LGTV_WebOS-set-volumeUp"></a><code>volumeUp</code><br />
            Erh&ouml;ht die Lautst&auml;rke um den Wert 1.</li>
            <li><a id="LGTV_WebOS-set-volumeDown"></a><code>volumeDown</code><br />
            Verringert die Lautst&auml;rke um den Wert 1.</li>
            <li><a id="LGTV_WebOS-set-soundOutput"></a><code>soundOutput &lt;Ausgang&gt;</code><br />
            Wechselt die Audioausgabe (z.B. <code>tv_speaker</code>, <code>external_arc</code>, <code>external_optical</code>, <code>external_speaker</code>, <code>lineout</code>, <code>headphone</code>, <code>bt_soundbar</code>, <code>tv_external_speaker</code>, <code>tv_speaker_headphone</code>, <code>wisa_speaker</code>).</li>
            <li><a id="LGTV_WebOS-set-channelUp"></a><code>channelUp</code><br />
            Schaltet auf den n&auml;chsten Kanal um (mit Fallback &uuml;ber die zwischengespeicherte Kanalliste bei Fehler).</li>
            <li><a id="LGTV_WebOS-set-channelDown"></a><code>channelDown</code><br />
            Schaltet auf den vorherigen Kanal um (mit Fallback &uuml;ber die zwischengespeicherte Kanalliste bei Fehler).</li>
            <li><a id="LGTV_WebOS-set-channel"></a><code>channel &lt;Nummer|Name&gt;</code><br />
            Schaltet auf die angegebene Kanalnummer (bevorzugt per zwischengespeicherter <code>channelId</code>) oder einen Kanalnamen um.</li>
            <li><a id="LGTV_WebOS-set-station"></a><code>station &lt;Name&gt;</code><br />
            Wechselt zu einem zwischengespeicherten Sender anhand seines Namens (Gro&szlig;-/Kleinschreibung und Leerzeichen werden ignoriert; zuvor <code>getChannelList</code> ausf&uuml;hren).</li>
            <li><a id="LGTV_WebOS-set-3D"></a><code>3D &lt;on|off&gt;</code><br />
            Schaltet den 3D-Modus ein oder aus (sofern vom TV unterst&uuml;tzt).</li>
            <li><a id="LGTV_WebOS-set-play"></a><code>play</code><br />
            Play-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-pause"></a><code>pause</code><br />
            Pause-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-stop"></a><code>stop</code><br />
            Stop-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-rewind"></a><code>rewind</code><br />
            Zur&uuml;ckspulen-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-fastForward"></a><code>fastForward</code><br />
            Schneller-Vorlauf-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-skipForward"></a><code>skipForward</code><br />
            Vorspringen-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-skipBackward"></a><code>skipBackward</code><br />
            Zur&uuml;ckspringen-Befehl (anwendungsabh&auml;ngig).</li>
            <li><a id="LGTV_WebOS-set-remoteControl"></a><code>remoteControl &lt;Taste&gt;</code><br />
            Sendet eine Fernbedienungstaste &uuml;ber den WebOS Pointer-Input-Socket (z.B. <code>HOME</code>, <code>BACK</code>, <code>ENTER</code>, <code>UP</code>, <code>DOWN</code>, <code>LEFT</code>, <code>RIGHT</code>, <code>MENU</code>, <code>EXIT</code>, <code>INFO</code>, <code>GUIDE</code>, <code>LIST</code>, <code>PLAY</code>, <code>PAUSE</code>, <code>STOP</code>, <code>RED</code>, <code>GREEN</code>, <code>YELLOW</code>, <code>BLUE</code>, <code>CLICK</code>, <code>0</code>-<code>9</code>).</li>
            <li><a id="LGTV_WebOS-set-sendText"></a><code>sendText &lt;Text&gt;</code><br />
            F&uuml;gt Text in ein aktives Eingabefeld auf dem Fernseher ein (WebOS IME).</li>
            <li><a id="LGTV_WebOS-set-sendEnterKey"></a><code>sendEnterKey</code><br />
            Sendet die Eingabetaste (Enter) an ein aktives Eingabefeld.</li>
            <li><a id="LGTV_WebOS-set-deleteCharacters"></a><code>deleteCharacters [&lt;Anzahl&gt;]</code><br />
            L&ouml;scht Zeichen r&uuml;ckw&auml;rts aus einem aktiven Eingabefeld (Standard: 1).</li>
            <li><a id="LGTV_WebOS-set-openURL"></a><code>openURL &lt;http(s)://URL&gt;</code><br />
            &Ouml;ffnet die angegebene URL im Webbrowser des Fernsehers.</li>
            <li><a id="LGTV_WebOS-set-launchApp"></a><code>launchApp &lt;Anwendung|AppId&gt;</code><br />
            Startet eine vordefinierte, dynamisch erkannte oder direkt angegebene WebOS App-ID (Gro&szlig;-/Kleinschreibung wird ignoriert inkl. Aliase wie <code>livetv</code>, <code>youtube</code>, <code>amazon</code>, <code>netflix</code>, <code>browser</code>; Achtung: <code>TV</code> ist eine Anwendung und kein Ger&auml;teeingang).</li>
            <li><a id="LGTV_WebOS-set-closeApp"></a><code>closeApp [&lt;Anwendung|AppId&gt;]</code><br />
            Schlie&szlig;t die angegebene Anwendung oder ohne Parameter die aktuell aktive Anwendung.</li>
            <li><a id="LGTV_WebOS-set-input"></a><code>input &lt;Eingang|InputId&gt;</code><br />
            W&auml;hlt einen erkannten Ger&auml;teeingang aus (z.B. <code>HDMI_1</code>, <code>HDMI_2</code>), wechselt per <code>LiveTV</code> zum Fernsehprogramm oder sendet direkt eine rohe WebOS-<code>inputId</code>.</li>
            <li><a id="LGTV_WebOS-set-clearInputList"></a><code>clearInputList</code><br />
            L&ouml;scht die zwischengespeicherte Liste der Ger&auml;teeing&auml;nge.</li>
            <li><a id="LGTV_WebOS-set-clearAppList"></a><code>clearAppList</code><br />
            L&ouml;scht die Liste der dynamisch erkannten Anwendungen.</li>
            <li><a id="LGTV_WebOS-set-getServiceList"></a><code>getServiceList</code><br />
            Fragt die laufenden Dienste des Fernsehers ab und aktualisiert die <code>service_*</code>-Readings.</li>
            <li><a id="LGTV_WebOS-set-getChannelList"></a><code>getChannelList</code><br />
            Fragt die TV-Senderliste ab und speichert sie zwischen (aktualisiert <code>channelCount</code>).</li>
            <li><a id="LGTV_WebOS-set-getChannelProgramInfo"></a><code>getChannelProgramInfo</code><br />
            Fragt den EPG-Programmplan (aktuelle und n&auml;chste Sendung) ab.</li>
            <li><a id="LGTV_WebOS-set-getCurrentProgramInfo"></a><code>getCurrentProgramInfo</code><br />
            Fragt Informationen zur aktuell laufenden Sendung ab (Titel, Beschreibung, Altersfreigabe, Zeiten).</li>
            <li><a id="LGTV_WebOS-set-getAppList"></a><code>getAppList</code><br />
            Fragt installierte Benutzer-Anwendungen &uuml;ber <code>listApps</code> ab.</li>
            <li><a id="LGTV_WebOS-set-getLaunchPoints"></a><code>getLaunchPoints</code><br />
            Fragt startbare Anwendungen &uuml;ber <code>listLaunchPoints</code> ab.</li>
            <li><a id="LGTV_WebOS-set-getExternalInputList"></a><code>getExternalInputList</code><br />
            Fragt angeschlossene externe Eing&auml;nge ab.</li>
            <li><a id="LGTV_WebOS-set-getSystemInfo"></a><code>getSystemInfo</code><br />
            Fragt Systeminformationen des TV ab (<code>modelName</code>, <code>receiverType</code>, <code>serialNumber</code>, <code>featuresDvr</code>, <code>programMode</code>).</li>
            <li><a id="LGTV_WebOS-set-getSoftwareInfo"></a><code>getSoftwareInfo</code><br />
            Fragt Software-/Firmware-Informationen ab (<code>productName</code>, <code>firmwareVersion</code>, <code>modelCode</code>, <code>deviceId</code>, <code>country</code>).</li>
            <li><a id="LGTV_WebOS-set-getPowerState"></a><code>getPowerState</code><br />
            Fragt den aktuellen WebOS Power-/Bildschirmstatus ab.</li>
            <li><a id="LGTV_WebOS-set-getSoundOutput"></a><code>getSoundOutput</code><br />
            Fragt die aktuelle Audioausgabe ab.</li>
            <li><a id="LGTV_WebOS-set-rawCommand"></a><code>rawCommand &lt;ssap://uri&gt; [&lt;JSON-Payload&gt;]</code><br />
            Sendet einen beliebigen SSAP-Befehl mit optionalem JSON-Objekt als Payload.</li>
        </ul>
    </ul>

    <a id="LGTV_WebOS-get"></a>
    <h4>Get</h4>
    <ul>
        <code>get &lt;Name&gt; &lt;Kommando&gt;</code><br /><br />
        <ul>
            <li><a id="LGTV_WebOS-get-appList"></a><code>appList</code><br />
            Zeigt bekannte und dynamisch erkannte Anwendungen mit ihren WebOS App-IDs.</li>
            <li><a id="LGTV_WebOS-get-channelList"></a><code>channelList</code><br />
            Zeigt die zwischengespeicherte Senderliste (zuvor <code>set &lt;Name&gt; getChannelList</code> ausf&uuml;hren).</li>
            <li><a id="LGTV_WebOS-get-inputList"></a><code>inputList</code><br />
            Zeigt die zwischengespeicherte Liste der externen Eing&auml;nge (inkl. inputId, Port und appId).</li>
            <li><a id="LGTV_WebOS-get-serviceList"></a><code>serviceList</code><br />
            Zeigt die zwischengespeicherte Liste der WebOS-Dienste (zuvor <code>set &lt;Name&gt; getServiceList</code> ausf&uuml;hren).</li>
            <li><a id="LGTV_WebOS-get-systemInfo"></a><code>systemInfo</code><br />
            Zeigt eine &Uuml;bersicht der bekannten System- und Software-Readings.</li>
        </ul>
    </ul>

    <a id="LGTV_WebOS-attr"></a>
    <h4>Attribute</h4>
    <ul>
        <li><a id="LGTV_WebOS-attr-disable"></a><code>disable &lt;0|1&gt;</code><br />
        Optionales Attribut zur Deaktivierung des zyklischen Status-Updates und Trennung der Verbindung. Ein manuelles Update via <code>statusRequest</code> bleibt bei bestehender Verbindung m&ouml;glich.<br />
        M&ouml;gliche Werte: <code>0</code> =&gt; aktiv, <code>1</code> =&gt; deaktiviert.</li>
        <li><a id="LGTV_WebOS-attr-channelGuide"></a><code>channelGuide &lt;0|1&gt;</code><br />
        Optionales Attribut zur Aktivierung der zyklischen Updates des TV-Guides (EPG) sowie der Subscription f&uuml;r das aktuelle Programm. Dies kann je nach Hardware zus&auml;tzlichen Netzwerkverkehr und CPU-Last verursachen.<br />
        M&ouml;gliche Werte: <code>0</code> =&gt; deaktiviert (Standard), <code>1</code> =&gt; aktiviert.</li>
        <li><a id="LGTV_WebOS-attr-pingPresence"></a><code>pingPresence &lt;0|1&gt;</code><br />
        Aktiviert die nicht-blockierende Anwesenheitserkennung per Ping (Reading <code>presence</code>).<br />
        M&ouml;gliche Werte: <code>0</code> =&gt; deaktiviert (Standard), <code>1</code> =&gt; aktiviert.</li>
        <li><a id="LGTV_WebOS-attr-keepAliveCheckTime"></a><code>keepAliveCheckTime &lt;Sekunden&gt;</code><br />
        Wert in Sekunden - &uuml;berwacht unbeantwortete Anfragen auf dem TCP-Socket und schlie&szlig;t h&auml;ngende Verbindungen, um FHEM-Freezes zu verhindern.</li>
        <li><a id="LGTV_WebOS-attr-interval"></a><code>interval &lt;Sekunden&gt;</code><br />
        Abfrageintervall in Sekunden f&uuml;r zyklische Statusabfragen (Standard: <code>10</code>, Minimum: <code>5</code>).</li>
        <li><a id="LGTV_WebOS-attr-port"></a><code>port &lt;auto|3001|3000&gt;</code><br />
        Verbindungsmodus f&uuml;r den WebSocket-Port: <code>auto</code> (zuerst WSS 3001, Fallback WS 3000), <code>3001</code> (nur WSS) oder <code>3000</code> (nur WS). Standard: <code>auto</code>.</li>
        <li><a id="LGTV_WebOS-attr-connectTimeout"></a><code>connectTimeout &lt;Sekunden&gt;</code><br />
        Verbindungs-Timeout in Sekunden f&uuml;r den Socket-Aufbau (Standard: <code>0.1</code>, Maximum: <code>10</code>).</li>
        <li><a id="LGTV_WebOS-attr-autoDiscoverApps"></a><code>autoDiscoverApps &lt;0|1&gt;</code><br />
        Fragt nach dem Pairing automatisch die installierten Apps (LaunchPoints) ab, sodass diese in <code>launchApp</code> verf&uuml;gbar sind (Standard: <code>1</code>).</li>
        <li><a id="LGTV_WebOS-attr-useSubscriptions"></a><code>useSubscriptions &lt;0|1&gt;</code><br />
        Aktiviert Echtzeit-Subscriptions f&uuml;r Audio, Vordergrund-App, Kanal, Power-Status und laufendes Programm (bei aktivem <code>channelGuide</code>) inkl. automatischer Erneuerung nach QuickStart+ Aufwachen (Standard: <code>1</code>).</li>
        <li><a id="LGTV_WebOS-attr-reconnectBackoff"></a><code>reconnectBackoff &lt;0|1&gt;</code><br />
        Aktiviert schrittweises Backoff des Reconnect-Intervalls (bis max. 60s), solange der TV nicht erreichbar ist (Standard: <code>0</code>).</li>
        <li><a id="LGTV_WebOS-attr-wakeOnLanMAC"></a><code>wakeOnLanMAC &lt;AA:BB:CC:DD:EE:FF&gt;</code><br />
        MAC-Adresse der Netzwerkkarte des LG TV f&uuml;r Wake-on-LAN.</li>
        <li><a id="LGTV_WebOS-attr-wakeOnLanBroadcast"></a><code>wakeOnLanBroadcast &lt;IPv4&gt;</code><br />
        Broadcast-Netzwerkadresse (z.B. <code>192.168.0.255</code>, Standard: <code>255.255.255.255</code>).</li>
        <li><a id="LGTV_WebOS-attr-wakeupCmd"></a><code>wakeupCmd &lt;Befehl&gt;</code><br />
        Befehl zum Einschalten des LG TV. M&ouml;glich ist ein FHEM-Befehl oder Perl-Code in <code>{}</code>.</li>
        <li><a href="#readingFnAttributes">readingFnAttributes</a></li>
    </ul>

    <a id="LGTV_WebOS-readings"></a>
    <h4>Generierte Readings/Events</h4>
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
        <li><strong>channelCurrentTime</strong> - Formatierte Laufzeit der laufenden Sendung (<code>HH:MM - HH:MM</code>)</li>
        <li><strong>channelCurrentTitle</strong> - Der Name der laufenden Sendung</li>
        <li><strong>channelNextDescription</strong> - Beschreibung der n&auml;chsten Sendung</li>
        <li><strong>channelNextEndTime</strong> - Ende der n&auml;chsten Sendung</li>
        <li><strong>channelNextRating</strong> - Altersfreigabe / Rating der n&auml;chsten Sendung</li>
        <li><strong>channelNextStartTime</strong> - Start der n&auml;chsten Sendung</li>
        <li><strong>channelNextTime</strong> - Formatierte Laufzeit der n&auml;chsten Sendung (<code>HH:MM - HH:MM</code>)</li>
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
        <li><strong>lgKey</strong> - Der Client-Key, der f&uuml;r die Verbindung verwendet wird (zus&auml;tzlich im FHEM KeyValue-Speicher gesichert)</li>
        <li><strong>modelCode</strong> - Interner Firmware-Modellcode</li>
        <li><strong>modelName</strong> - Modellbezeichnung des Fernsehers</li>
        <li><strong>mute</strong> - Der aktuelle Stumm-Status (<code>on</code> =&gt; Stumm, <code>off</code> =&gt; Laut)</li>
        <li><strong>pairing</strong> - Der Status des Pairing (<code>paired</code> / <code>prompt</code> / <code>unpaired</code>)</li>
        <li><strong>power</strong> - Aktueller Power-Status (<code>on</code> / <code>off</code>; wechselt auch bei QuickStart+/Always-Ready-Standby wie <code>Active Standby</code> oder <code>Suspend</code> auf <code>off</code>)</li>
        <li><strong>powerState</strong> - Detaillierter WebOS-Power-Status (z.B. <code>Active</code>, <code>Screen Off</code>, <code>Active Standby</code>, <code>Suspend</code>, <code>Standby</code>, <code>Shutting Down</code>, <code>Power Off</code>)</li>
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
  "version": "v4.0.1",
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
