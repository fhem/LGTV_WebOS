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
package FHEM::Devices::LGTV::LGTVWebOS;

use strict;
use warnings;

use JSON::PP     ();
use Scalar::Util qw(blessed);
use Socket       qw(inet_aton sockaddr_in);
use Try::Tiny;
use autodie qw(:io);

use FHEM::Meta;
use GPUtils qw(GP_Import);

#-- Run before package compilation
BEGIN {
    #-- Export to main context with different name
    GP_Import(
        qw(
          modules
          init_done
          selectlist
          defs
        )
    );
}

my $missingModul = q{};

eval { require MIME::Base64;     1 } or $missingModul .= 'MIME::Base64 ';
eval { require IO::Socket::INET; 1 } or $missingModul .= 'IO::Socket::INET ';
eval { require IO::Socket::SSL;  1 } or $missingModul .= 'IO::Socket::SSL ';
eval { require Digest::SHA;      1 } or $missingModul .= 'Digest::SHA ';
eval { require Encode;           1 } or $missingModul .= 'Encode ';
eval { require Blocking;         1 } or $missingModul .= 'Blocking ';

# try to use JSON::MaybeXS wrapper
#   for chance of better performance + open code
eval {
    require JSON::MaybeXS;
    import JSON::MaybeXS qw( decode_json encode_json );
    1;
} or do {

    # try to use JSON wrapper
    #   for chance of better performance
    eval {
        # JSON preference order
        local $ENV{PERL_JSON_BACKEND} =
          'Cpanel::JSON::XS,JSON::XS,JSON::PP,JSON::backportPP'
          unless ( defined( $ENV{PERL_JSON_BACKEND} ) );

        require JSON;
        import JSON qw( decode_json encode_json );
        1;
    } or do {

        # In rare cases, Cpanel::JSON::XS may
        #   be installed but JSON|JSON::MaybeXS not ...
        eval {
            require Cpanel::JSON::XS;
            import Cpanel::JSON::XS qw(decode_json encode_json);
            1;
        } or do {

            # In rare cases, JSON::XS may
            #   be installed but JSON not ...
            eval {
                require JSON::XS;
                import JSON::XS qw(decode_json encode_json);
                1;
            } or do {

                # Fallback to built-in JSON which SHOULD
                #   be available since 5.014 ...
                eval {
                    require JSON::PP;
                    import JSON::PP qw(decode_json encode_json);
                    1;
                } or do {

                    # Fallback to JSON::backportPP in really rare cases
                    require JSON::backportPP;
                    import JSON::backportPP qw(decode_json encode_json);
                    1;
                };
            };
        };
    };
};

my $WS_GUID           = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
my $MAX_BUFFER_LENGTH = 1_048_576;
my $DEFAULT_INTERVAL  = 10;
my $MIN_INTERVAL      = 5;
my $MAX_BACKOFF       = 60;
my $HANDSHAKE_TIMEOUT = 10;
my $REQUEST_TTL       = 60;

my %lgCommands = (
    'getServiceList'        => ['ssap://api/getServiceList'],
    'getChannelList'        => ['ssap://tv/getChannelList'],
    'getVolume'             => ['ssap://audio/getVolume'],
    'getAudioStatus'        => ['ssap://audio/getStatus'],
    'getCurrentChannel'     => ['ssap://tv/getCurrentChannel'],
    'getChannelProgramInfo' => ['ssap://tv/getChannelProgramInfo'],
    'getCurrentProgramInfo' => ['ssap://tv/getChannelCurrentProgramInfo'],
    'getForegroundAppInfo'  =>
      ['ssap://com.webos.applicationManager/getForegroundAppInfo'],
    'getAppList'      => ['ssap://com.webos.applicationManager/listApps'],
    'getLaunchPoints' =>
      ['ssap://com.webos.applicationManager/listLaunchPoints'],
    'getAppStatus' => ['ssap://com.webos.service.appstatus/getAppStatus'],
    'getExternalInputList' => ['ssap://tv/getExternalInputList'],
    'get3DStatus'     => ['ssap://com.webos.service.tv.display/get3DStatus'],
    'getSystemInfo'   => ['ssap://system/getSystemInfo'],
    'getSoftwareInfo' =>
      ['ssap://com.webos.service.update/getCurrentSWInformation'],
    'getPowerState' => ['ssap://com.webos.service.tvpower/power/getPowerState'],
    'getSoundOutput' =>
      ['ssap://com.webos.service.apiadapter/audio/getSoundOutput'],
    'getPointerInputSocket' =>
      ['ssap://com.webos.service.networkinput/getPointerInputSocket'],
    'getSystemSettings' => ['ssap://settings/getSystemSettings'],
    'setSystemSettings' =>
      ['ssap://com.webos.settingsservice/setSystemSettings'],
    'setSystemSettingsLegacy' => ['ssap://settings/setSystemSettings'],
    'powerOff'                => ['ssap://system/turnOff'],
    'powerOffAlt'             => ['ssap://system/power/turnOff'],
    'powerOn'                 => ['ssap://system/turnOn'],
    'turnOffScreen' => ['ssap://com.webos.service.tvpower/power/turnOffScreen'],
    'turnOnScreen'  => ['ssap://com.webos.service.tvpower/power/turnOnScreen'],
    'turnOffScreenLegacy' =>
      ['ssap://com.webos.service.tv.power/turnOffScreen'],
    'turnOnScreenLegacy' => ['ssap://com.webos.service.tv.power/turnOnScreen'],
    '3DOn'               => ['ssap://com.webos.service.tv.display/set3DOn'],
    '3DOff'              => ['ssap://com.webos.service.tv.display/set3DOff'],
    'volumeUp'           => ['ssap://audio/volumeUp'],
    'volumeDown'         => ['ssap://audio/volumeDown'],
    'channelDown'        => ['ssap://tv/channelDown'],
    'channelUp'          => ['ssap://tv/channelUp'],
    'play'               => ['ssap://media.controls/play'],
    'stop'               => ['ssap://media.controls/stop'],
    'pause'              => ['ssap://media.controls/pause'],
    'rewind'             => ['ssap://media.controls/rewind'],
    'fastForward'        => ['ssap://media.controls/fastForward'],
    'skipForward'        => ['ssap://media.controls/skipForward'],
    'skipBackward'       => ['ssap://media.controls/skipBackward'],
    'closeViewer'        => ['ssap://media.viewer/close'],
    'closeApp'           => [ 'ssap://system.launcher/close', 'id' ],
    'openApp'            => [ 'ssap://system.launcher/open',  'target' ],
    'closeWebApp'        => ['ssap://webapp/closeWebApp'],
    'openChannel' => [ 'ssap://tv/openChannel',         'channelNumber' ],
    'launchApp'   => [ 'ssap://system.launcher/launch', 'id' ],
    'screenMsg'   => [ 'ssap://system.notifications/createToast', 'message' ],
    'screenAlert' => [ 'ssap://system.notifications/createAlert', 'message' ],
    'mute'        => [ 'ssap://audio/setMute',                    'mute' ],
    'volume'      => [ 'ssap://audio/setVolume',                  'volume' ],
    'switchInput' => [ 'ssap://tv/switchInput',                   'inputId' ],
    'changeSoundOutput' => [
        'ssap://com.webos.service.apiadapter/audio/changeSoundOutput', 'output'
    ],
    'insertText'       => [ 'ssap://com.webos.service.ime/insertText', 'text' ],
    'sendEnterKey'     => ['ssap://com.webos.service.ime/sendEnterKey'],
    'deleteCharacters' =>
      [ 'ssap://com.webos.service.ime/deleteCharacters', 'count' ],
);

my %openApps = (
    'Maxdome'            => 'maxdome',
    'AmazonLovefilm'     => 'lovefilm.de',
    'AmazonVideo'        => 'amazon',
    'YouTube'            => 'youtube.leanback.v4',
    'Netflix'            => 'netflix',
    'TV'                 => 'com.webos.app.livetv',
    'GooglePlay'         => 'googleplaymovieswebos',
    'Browser'            => 'com.webos.app.browser',
    'Chili.tv'           => 'Chilieu',
    'TVCast'             => 'de.2kit.castbrowsing',
    'Smartshare'         => 'com.webos.app.smartshare',
    'Scheduler'          => 'com.webos.app.scheduler',
    'Miracast'           => 'com.webos.app.miracast',
    'TVGuide'            => 'com.webos.app.tvguide',
    'Timemachine'        => 'com.webos.app.timemachine',
    'ARDMediathek'       => 'ard.mediathek',
    'Arte'               => 'com.3827031.168353',
    'WetterMeteo'        => 'meteonews',
    'Notificationcenter' => 'com.webos.app.notificationcenter',
    'Plex'               => 'cdp-30',
    'SkyOnline'          => 'de.sky.skyonline',
    'Smart-IPTV-Legacy'  => 'com.1827622.109556',
    'Spotify'            => 'spotify-beehive',
    'DuplexIPTV'         => 'com.duplexiptv.app',
    'Disney+'            => 'com.disney.disneyplus-prod',
    'Smart-IPTV'         => 'siptv',
    'AppleTV'            => 'com.apple.appletv',
    'Joyn'               => 'joyn',
    'YouTube-Kids'       => 'youtube.leanback.kids.v4',
    'DAZN'               => 'dazn',
    'SkyQ'               => 'com.skygo.app.de.q',
    'WaipuTv'            => 'tv.waipu.app.waipu-lg',
    'JellyFin'           => 'org.jellyfin.webos',
    'ZDF'                => 'de.zdf.app.zdfm3',
    'Twitch'             => 'tv.twitch.tv.starshot.lg',
    'Paramount+'         => 'com.cbs-all-access.webapp.prod',
    'WOW'                => 'wow',
    'RTL+'               => 'rtl.plus',
    'MagentaTV'          => 'magenta.tv',
    'Crunchyroll'        => 'crunchyroll',
    'HomeDashboard'      => 'com.webos.app.home',
    'Settings'           => 'com.palm.app.settings',
    'PhotoAndVideo'      => 'com.webos.app.photovideo',
    'Music'              => 'com.webos.app.music',
    'LGChannels'         => 'com.webos.app.lgchannels',
);

my %openAppsPackageName = reverse %openApps;

my %appAliases = (
    'livetv'  => 'com.webos.app.livetv',
    'amazon'  => 'amazon',
    'youtube' => 'youtube.leanback.v4',
    'netflix' => 'netflix',
    'browser' => 'com.webos.app.browser',
);

my @remoteButtons = qw(
  HOME BACK ENTER UP DOWN LEFT RIGHT MENU EXIT INFO GUIDE LIST
  PLAY PAUSE STOP REWIND FASTFORWARD RECORD
  VOLUMEUP VOLUMEDOWN MUTE CHANNELUP CHANNELDOWN POWER
  DASH ASTERISK CC RED GREEN YELLOW BLUE NETFLIX AMAZON
  MYAPPS PROGRAM QMENU ASPECT_RATIO SAP AD CLICK
  0 1 2 3 4 5 6 7 8 9
);

my @soundOutputs = qw(
  tv_speaker external_arc external_optical external_speaker
  lineout headphone bt_soundbar tv_external_speaker
  tv_speaker_headphone wisa_speaker
);

my @pictureModes = qw(
  vivid standard eco cinema sports game expert1 expert2 filmMaker aps
);

my @energySavingModes = qw(
  off min med max auto screen_off screen_on
);

my %standbyPowerStates = map { $_ => 1 } (
    'Active Standby',
    'Suspend',
    'Standby',
    'Power Off',
    'Power Off Ready',
    'Deep Sleep',
    'Shutting Down',
);

my %knownPowerStates = (
    'Active'       => 1,
    'Screen Off'   => 1,
    'Screen Saver' => 1,
    %standbyPowerStates,
);

my %simpleNoArgCommands = map { $_ => 1 } qw(
  volumeUp volumeDown
  getServiceList getAppList getLaunchPoints
  getExternalInputList getSystemInfo getSoftwareInfo
  getPowerState getSoundOutput
  getChannelProgramInfo getCurrentProgramInfo
  play stop pause rewind fastForward skipForward skipBackward sendEnterKey
);

sub Define {
    my $hash = shift;
    my $def  = shift;
    my $version;

    return $@ unless ( FHEM::Meta::SetInternals($hash) );

    $version = FHEM::Meta::Get( $hash, 'version' );
    our $VERSION = $version;

    my @a = split( "[ \t][ \t]*", $def );

    return "too few parameters: define <name> LGTV_WebOS <HOST>" if ( @a != 3 );
    return
      "Cannot define LGTV_WebOS device. Perl modul ${missingModul} is missing."
      if ($missingModul);

    my $name = $a[0];
    my $host = $a[2];

    $hash->{HOST}                          = $host;
    $hash->{NOTIFYDEV}                     = 'global';
    $hash->{VERSION}                       = version->parse($VERSION)->normal;
    $hash->{PARTIAL}                       = q{};
    $hash->{helper}{wsUpgraded}            = 0;
    $hash->{helper}{wsFrag}                = q{};
    $hash->{helper}{reqSeq}                = 0;
    $hash->{helper}{requests}              = {};
    $hash->{helper}{subscriptions}         = {};
    $hash->{helper}{awaitingResponseSince} = 0;
    $hash->{helper}{device}{channelguide}{counter} = 0;
    $hash->{helper}{device}{programEndTime}        = 0;
    $hash->{helper}{device}{registered}            = 0;
    $hash->{helper}{device}{runsetcmd}             = 0;
    $hash->{helper}{device}{unsignedPairing}       = 0;
    $hash->{helper}{device}{legacyScreenPower}     = 0;
    $hash->{helper}{device}{unsupported}           = {};

    ::Log3( $name, 3, "LGTV_WebOS ($name) - defined with host $host" );

    ::CommandAttr( undef,
        $name . ' devStateIcon on:10px-kreis-gruen:off off:10px-kreis-rot:on' )
      if ( ::AttrVal( $name, 'devStateIcon', 'none' ) eq 'none' );
    ::CommandAttr( undef, $name . ' room LGTV' )
      if ( ::AttrVal( $name, 'room', 'none' ) eq 'none' );

    ::CommandDeleteReading( undef, $name . ' presence' )
      if ( ::AttrVal( $name, 'pingPresence', 0 ) == 0 );

    $modules{LGTV_WebOS}{defptr}{ $hash->{HOST} } = $hash;

    ::readingsSingleUpdate( $hash, 'state', 'Initialized', 1 );

    if ($init_done) {
        TimerStatusRequest($hash);
    }
    else {
        ::InternalTimer( ::gettimeofday() + 15,
            \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest, $hash );
    }

    $hash->{helper}->{lastResponse} =
      int( ::gettimeofday() );    # Check Socket KeepAlive

    return;
}

sub Undef {
    my $hash = shift;
    my $arg  = shift;

    my $name = $hash->{NAME};

    ::RemoveInternalTimer($hash);
    Close($hash);

    if ( exists( $hash->{helper}{RUNNING_PID} ) ) {
        ::BlockingKill( $hash->{helper}{RUNNING_PID} );
        delete $hash->{helper}{RUNNING_PID};
    }

    delete $modules{LGTV_WebOS}{defptr}{ $hash->{HOST} };
    ::Log3( $name, 3, "LGTV_WebOS ($name) - device $name deleted" );

    return;
}

sub Shutdown {
    my $hash = shift;

    Close($hash);

    return;
}

sub Delete {
    my ( $hash, $name ) = @_;

    my $keyName = KeyValueIndex($name);
    if ( main->can('setKeyValue') ) {
        ::setKeyValue( $keyName, undef );
    }

    return;
}

sub Rename {
    my ( $new, $old ) = @_;
    my $hash = $defs{$new};

    return unless ( defined($hash) );

    if ( main->can('getKeyValue') && main->can('setKeyValue') ) {
        my $oldIdx = KeyValueIndex($old);
        my $newIdx = KeyValueIndex($new);
        my ( $err, $storedKey ) = ::getKeyValue($oldIdx);
        if ( !defined($err) && defined($storedKey) && $storedKey ne q{} ) {
            ::setKeyValue( $newIdx, $storedKey );
        }
        ::setKeyValue( $oldIdx, undef );
    }

    delete $selectlist{$old};
    delete $selectlist{ $old . '_pointer' };
    ::RemoveInternalTimer($hash);
    Close($hash);

    if ( !::IsDisabled($new) ) {
        ::readingsSingleUpdate( $hash, 'state', 'Initialized', 1 );
        ::InternalTimer( ::gettimeofday() + 1,
            \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest, $hash );
    }

    return;
}

sub Notify {
    my ( $hash, $devHash ) = @_;
    my $name = $hash->{NAME};

    return q{} if ( ::IsDisabled($name) );
    return q{} if ( !defined($devHash) || $devHash->{NAME} ne 'global' );

    my $events = ::deviceEvents( $devHash, 1 );
    return q{} unless ( ref($events) eq 'ARRAY' );

    if ( grep { /\A(?:INITIALIZED|REREADCFG)\z/x } @{$events} ) {
        ::RemoveInternalTimer( $hash, \&TimerStatusRequest );
        ::InternalTimer( ::gettimeofday() + 1,
            \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest, $hash );
    }

    return;
}

sub Attr {
    my ( $cmd, $name, $attrName, $attrVal ) = @_;
    my $hash = $defs{$name};

    return unless ( defined($hash) );

    my %attrHandlers = (
        disable              => \&AttrDisable,
        disabledForIntervals => \&AttrDisabledForIntervals,
        interval             => \&AttrInterval,
        connectTimeout       => \&AttrConnectTimeout,
        port                 => \&AttrPort,
        pingPresence         => \&AttrPingPresence,
        wakeOnLanMAC         => \&AttrWakeOnLanMAC,
        reconnectBackoff     => \&AttrReconnectBackoff,
    );

    if ( exists( $attrHandlers{$attrName} ) ) {
        return $attrHandlers{$attrName}->( $hash, $cmd, $name, $attrVal );
    }

    return;
}

sub AttrDisable {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    if ( $cmd eq 'set' ) {
        if ( !defined($attrVal) || $attrVal !~ /\A[01]\z/x ) {
            return "Invalid value for disable: must be '0' or '1'";
        }
    }

    if ( $cmd eq 'set' && $attrVal eq '1' ) {
        ::RemoveInternalTimer($hash);
        Close($hash);
        ::readingsSingleUpdate( $hash, 'state', 'disabled', 1 );
        $hash->{PARTIAL} = q{};
        ::Log3( $name, 3, "LGTV_WebOS ($name) - disabled" );
    }
    elsif ( $cmd eq 'del' || ( $cmd eq 'set' && $attrVal eq '0' ) ) {
        ::readingsSingleUpdate( $hash, 'state', 'active', 1 );
        ::Log3( $name, 3, "LGTV_WebOS ($name) - enabled" );
        TimerStatusRequest($hash);
    }

    return;
}

sub AttrDisabledForIntervals {
    my ( $hash, $cmd, $name ) = @_;

    if ( $cmd eq 'set' ) {
        ::Log3( $name, 3, "LGTV_WebOS ($name) - enable disabledForIntervals" );
        ::readingsSingleUpdate( $hash, 'state', 'Unknown', 1 );
    }
    elsif ( $cmd eq 'del' ) {
        ::readingsSingleUpdate( $hash, 'state', 'active', 1 );
        ::Log3( $name, 3, "LGTV_WebOS ($name) - delete disabledForIntervals" );
    }

    return;
}

sub AttrInterval {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    return if ( $cmd ne 'set' );

    if (   !defined($attrVal)
        || $attrVal !~ /\A\d+\z/x
        || $attrVal < $MIN_INTERVAL )
    {
        return
          "Invalid value for interval: must be an integer >= $MIN_INTERVAL";
    }

    return;
}

sub AttrConnectTimeout {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    return if ( $cmd ne 'set' );

    if (   !defined($attrVal)
        || $attrVal !~ /\A\d+(?:\.\d+)?\z/x
        || $attrVal <= 0
        || $attrVal > 10 )
    {
        return
          'Invalid value for connectTimeout: must be a number > 0 and <= 10';
    }

    return;
}

sub AttrPort {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    return if ( $cmd ne 'set' );

    if ( !defined($attrVal) || $attrVal !~ /\A(?:auto|3000|3001)\z/x ) {
        return 'Invalid value for port: choose one of auto, 3000, 3001';
    }

    return;
}

sub AttrPingPresence {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    if ( $cmd eq 'del' || ( defined($attrVal) && $attrVal eq '0' ) ) {
        ::CommandDeleteReading( undef, $name . ' presence' );
    }

    return;
}

sub AttrWakeOnLanMAC {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    return if ( $cmd ne 'set' );

    if ( !defined($attrVal)
        || $attrVal !~ /\A(?:[0-9a-f]{2}[:-]){5}[0-9a-f]{2}\z/xi )
    {
        return "Invalid value for wakeOnLanMAC: $attrVal";
    }

    return;
}

sub AttrReconnectBackoff {
    my ( $hash, $cmd, $name, $attrVal ) = @_;

    if ( $cmd eq 'del' || ( defined($attrVal) && $attrVal eq '0' ) ) {
        delete $hash->{helper}{reconnectDelay};
    }

    return;
}

sub TimerStatusRequest {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash, \&TimerStatusRequest );

    my $interval = ::AttrVal( $name, 'interval', $DEFAULT_INTERVAL );
    $interval = $MIN_INTERVAL if ( $interval < $MIN_INTERVAL );

    SocketKeepAlive($hash)
      if ( $hash->{CD} && ::AttrVal( $name, 'keepAliveCheckTime', 0 ) > 0 );

    ::readingsBeginUpdate($hash);

    if (   !::IsDisabled($name)
        && $hash->{CD}
        && $hash->{helper}{device}{registered} == 1 )
    {
        ::Log3( $name, 4, "LGTV_WebOS ($name) - run get functions" );

        Presence($hash)
          if ( ::AttrVal( $name, 'pingPresence', 0 ) == 1 );

        RunStatusQueries($hash);
    }
    elsif ( !::IsDisabled($name) && $hash->{CD} ) {
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - connected, waiting for pairing registration"
        );
    }
    elsif ( ::IsDisabled($name) ) {
        Close($hash);
        Presence($hash)
          if ( ::AttrVal( $name, 'pingPresence', 0 ) == 1 );
        $hash->{helper}{device}{runsetcmd} = 0;
        ::readingsBulkUpdateIfChanged( $hash, 'state', 'disabled' );
    }
    else {
        ::readingsBulkUpdateIfChanged( $hash, 'state', 'off' )
          if ( ::ReadingsVal( $name, 'state', 'off' ) ne 'off' );
        ::readingsBulkUpdateIfChanged( $hash, 'power', 'off' )
          if ( ::ReadingsVal( $name, 'power', 'off' ) ne 'off' );

        Presence($hash)
          if ( ::AttrVal( $name, 'pingPresence', 0 ) == 1 );

        ClearChannelReadings($hash);

        $hash->{helper}{device}{runsetcmd} = 0;
    }

    ::readingsEndUpdate( $hash, 1 );

    Open($hash) if ( !::IsDisabled($name) && !$hash->{CD} );

    $hash->{helper}{device}{channelguide}{counter} =
      ( $hash->{helper}{device}{channelguide}{counter} // 0 ) + 1;

    my $nextDelay = ComputeNextPollDelay( $hash, $interval );

    ::InternalTimer( ::gettimeofday() + $nextDelay,
        \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest, $hash );

    return;
}

sub ComputeNextPollDelay {
    my ( $hash, $interval ) = @_;
    my $name = $hash->{NAME};

    if ( !$hash->{CD} && ::AttrVal( $name, 'reconnectBackoff', 0 ) == 1 ) {
        my $cur     = $hash->{helper}{reconnectDelay} // $interval;
        my $doubled = $cur * 2;
        $hash->{helper}{reconnectDelay} =
          $doubled < $MAX_BACKOFF ? $doubled : $MAX_BACKOFF;
        return $cur;
    }

    delete $hash->{helper}{reconnectDelay};
    return $interval;
}

sub RunStatusQueries {
    my $hash  = shift;
    my $force = shift // 0;
    my $name  = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::RunStatusQueries );

    return if ( !$hash->{CD} || $hash->{helper}{device}{registered} != 1 );

    PrunePendingRequests($hash);

    if ( $hash->{helper}{device}{standby} && !$force ) {
        if ( !$hash->{helper}{device}{unsupported}
            { $lgCommands{getPowerState}->[0] } )
        {
            GetPowerState($hash);
        }
        else {
            $hash->{helper}{awaitingResponseSince} = ::gettimeofday()
              unless ( $hash->{helper}{awaitingResponseSince} );
            Write( $hash, Hybi10Encode( q{}, 'ping', 1 ) );
        }
        return;
    }

    my $interval = ::AttrVal( $name, 'interval', $DEFAULT_INTERVAL );
    $interval = $MIN_INTERVAL if ( $interval < $MIN_INTERVAL );

    GetAudioStatus($hash);

    my @staggered;

    if ( ::ReadingsVal( $name, 'launchApp', 'TV' ) eq 'TV' ) {
        push @staggered, \&FHEM::Devices::LGTV::LGTVWebOS::GetCurrentChannel;
    }

    push @staggered, \&FHEM::Devices::LGTV::LGTVWebOS::GetForegroundAppInfo;

    if (
        !$hash->{helper}{device}{unsupported}{ $lgCommands{get3DStatus}->[0] } )
    {
        push @staggered, \&FHEM::Devices::LGTV::LGTVWebOS::Get3DStatus;
    }

    push @staggered, \&FHEM::Devices::LGTV::LGTVWebOS::GetExternalInputList;

    if (
        !$hash->{helper}{device}{unsupported}{ $lgCommands{getPowerState}->[0] }
      )
    {
        push @staggered, \&FHEM::Devices::LGTV::LGTVWebOS::GetPowerState;
    }

    if (   !$force
        && ( $hash->{helper}{device}{channelguide}{counter} // 0 ) > 2
        && ::AttrVal( $name, 'channelGuide', 0 ) == 1
        && ::ReadingsVal( $name, 'launchApp', 'TV' ) eq 'TV' )
    {
        push @staggered,
          \&FHEM::Devices::LGTV::LGTVWebOS::GetChannelProgramInfo;
        $hash->{helper}{device}{channelguide}{counter} = 0;
    }

    my $count = scalar(@staggered);
    if ( $count > 0 ) {
        my $step = $interval / ( $count + 1 );
        $step = 1 if ( $step < 1 );
        my $now = ::gettimeofday();

        for my $idx ( 0 .. $count - 1 ) {
            ::InternalTimer( $now + ( ( $idx + 1 ) * $step ),
                $staggered[$idx], $hash );
        }
    }

    return;
}

sub RunInitialDiscovery {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::RunInitialDiscovery );

    return if ( !$hash->{CD} || $hash->{helper}{device}{registered} != 1 );

    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - starting initial device discovery" );

    if ( ::AttrVal( $name, 'useSubscriptions', 1 ) == 1 ) {
        StartSubscriptions($hash);
    }

    GetSystemInfo($hash);
    GetSoftwareInfo($hash);
    GetPowerState($hash);
    GetSoundOutput($hash);

    if ( ::AttrVal( $name, 'autoDiscoverApps', 1 ) == 1 ) {
        GetLaunchPoints($hash);
    }

    ::InternalTimer( ::gettimeofday() + 2,
        \&FHEM::Devices::LGTV::LGTVWebOS::RunStatusQueries, $hash );

    return;
}

sub StartSubscriptions {
    my $hash = shift;
    my $name = $hash->{NAME};

    my @uris = (
        $lgCommands{getForegroundAppInfo}->[0],
        $lgCommands{getAudioStatus}->[0],
        $lgCommands{getCurrentChannel}->[0],
        $lgCommands{getPowerState}->[0],
    );

    if ( ::AttrVal( $name, 'channelGuide', 0 ) == 1 ) {
        push @uris, $lgCommands{getCurrentProgramInfo}->[0];
    }

    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - starting real-time WebOS subscriptions" );

    for my $uri (@uris) {
        next if ( $hash->{helper}{device}{unsupported}{$uri} );
        CreateSendCommand( $hash, $uri, undef, 'subscribe' );
    }

    return;
}

sub ClearChannelReadings {
    my $hash = shift;

    ::readingsBulkUpdateIfChanged( $hash, 'channel',                   '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelName',               '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelMedia',              '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentTitle',       '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentDescription', '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentRating',      '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentTime',        '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentStartTime',   '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelCurrentEndTime',     '-' );
    ClearNextProgramReadings($hash);
    $hash->{helper}{device}{programEndTime} = 0;

    return;
}

sub Set {
    my ( $hash, $name, $cmd, @args ) = @_;

    return "Unknown argument ?, choose one of " . BuildSetList($hash)
      if ( !defined($cmd) || $cmd eq '?' );

    if ( $cmd eq 'connect' ) {
        return 'usage: connect' if ( @args != 0 );
        Open($hash);
        return;
    }

    if ( $cmd eq 'disconnect' ) {
        return 'usage: disconnect' if ( @args != 0 );
        Close($hash);
        return;
    }

    if ( $cmd eq 'clearInputList' ) {
        return 'usage: clearInputList' if ( @args != 0 );
        delete $hash->{helper}{device}{inputs};
        delete $hash->{helper}{device}{inputapps};
        delete $hash->{helper}{device}{inputids};
        delete $hash->{helper}{device}{inputports};
        return;
    }

    if ( $cmd eq 'clearAppList' ) {
        return 'usage: clearAppList' if ( @args != 0 );
        delete $hash->{helper}{device}{apps};
        delete $hash->{helper}{device}{appnames};
        return;
    }

    if ( $cmd eq 'pairing' ) {
        return 'usage: pairing' if ( @args != 0 );
        $hash->{helper}{device}{unsignedPairing} = 0;
        Pairing($hash);
        return;
    }

    if ( $cmd eq 'on' ) {
        return SetOn( $hash, $name, @args );
    }

    if ( $cmd eq 'remoteControl' ) {
        return SetRemoteControl( $hash, @args );
    }

    return DispatchSetCommand( $hash, $cmd, @args );
}

sub DispatchSetCommand {
    my ( $hash, $cmd, @args ) = @_;

    my %handlers = (
        'reconnect'        => \&SetReconnect,
        'statusRequest'    => \&SetStatusRequest,
        'off'              => \&SetOff,
        'screen'           => \&SetScreen,
        '3D'               => \&Set3D,
        'mute'             => \&SetMute,
        'volume'           => \&SetVolume,
        'soundOutput'      => \&SetSoundOutput,
        'pictureMode'      => \&SetPictureMode,
        'energySaving'     => \&SetEnergySaving,
        'showHome'         => \&SetShowHome,
        'showSettings'     => \&SetShowSettings,
        'launchApp'        => \&SetLaunchApp,
        'closeApp'         => \&SetCloseApp,
        'openURL'          => \&SetOpenURL,
        'input'            => \&SetInput,
        'channelUp'        => \&SetChannelUp,
        'channelDown'      => \&SetChannelDown,
        'channel'          => \&SetChannel,
        'station'          => \&SetStation,
        'getChannelList'   => \&SetGetChannelList,
        'screenMsg'        => \&SetScreenMsg,
        'screenAlert'      => \&SetScreenAlert,
        'sendText'         => \&SetSendText,
        'deleteCharacters' => \&SetDeleteCharacters,
        'rawCommand'       => \&SetRawCommand,
    );

    if ( exists( $handlers{$cmd} ) ) {
        return $handlers{$cmd}->( $hash, @args );
    }

    if ( exists( $simpleNoArgCommands{$cmd} ) ) {
        return "usage: $cmd" if ( @args != 0 );
        $hash->{helper}{device}{runsetcmd}++;
        return CreateSendCommand( $hash, $lgCommands{$cmd}->[0], undef );
    }

    return "Unknown argument $cmd, choose one of " . BuildSetList($hash);
}

sub SetReconnect {
    my ( $hash, @args ) = @_;
    my $name = $hash->{NAME};

    return 'usage: reconnect' if ( @args != 0 );

    Close($hash);
    delete $hash->{helper}{reconnectDelay};
    Open($hash) if ( !::IsDisabled($name) );

    return;
}

sub SetStatusRequest {
    my ( $hash, @args ) = @_;
    my $name = $hash->{NAME};

    return 'usage: statusRequest' if ( @args != 0 );

    if ( $hash->{CD} && $hash->{helper}{device}{registered} == 1 ) {
        RunStatusQueries( $hash, 1 );
        GetSystemInfo($hash);
        GetSoftwareInfo($hash);
        GetSoundOutput($hash);
        if ( ::AttrVal( $name, 'autoDiscoverApps', 1 ) == 1 ) {
            GetLaunchPoints($hash);
        }
        if ( ::ReadingsVal( $name, 'launchApp', 'none' ) eq 'TV' ) {
            GetCurrentProgramInfo($hash);
            GetChannelProgramInfo($hash);
        }
    }
    elsif ( !::IsDisabled($name) ) {
        delete $hash->{helper}{reconnectDelay};
        Open($hash);
    }

    return;
}

sub BuildSetList {
    my $hash = shift;

    my %allApps = (%openApps);
    if ( exists( $hash->{helper}{device}{apps} )
        && ref( $hash->{helper}{device}{apps} ) eq 'HASH' )
    {
        for my $appName ( keys %{ $hash->{helper}{device}{apps} } ) {
            $allApps{$appName} = $hash->{helper}{device}{apps}{$appName}
              unless ( exists( $allApps{$appName} ) );
        }
    }

    my @parts = (
        'connect:noArg',
        'disconnect:noArg',
        'reconnect:noArg',
        'pairing:noArg',
        'statusRequest:noArg',
        'on:noArg',
        'off:noArg',
        'screen:on,off',
        'pictureMode:' . join( q{,}, @pictureModes ),
        'energySaving:' . join( q{,}, @energySavingModes ),
        'showHome:noArg',
        'showSettings:noArg',
        'screenMsg',
        'screenAlert',
        'mute:on,off',
        'volume:slider,0,1,100',
        'volumeUp:noArg',
        'volumeDown:noArg',
        'soundOutput:' . join( q{,}, @soundOutputs ),
        'channelUp:noArg',
        'channelDown:noArg',
        'channel',
        'station',
        '3D:on,off',
        'play:noArg',
        'pause:noArg',
        'stop:noArg',
        'rewind:noArg',
        'fastForward:noArg',
        'skipForward:noArg',
        'skipBackward:noArg',
        'remoteControl:' . join( q{,}, @remoteButtons ),
        'sendText',
        'sendEnterKey:noArg',
        'deleteCharacters',
        'openURL',
        'launchApp:' . join( q{,}, sort keys %allApps ),
        'closeApp',
        'clearInputList:noArg',
        'clearAppList:noArg',
        'getServiceList:noArg',
        'getChannelList:noArg',
        'getChannelProgramInfo:noArg',
        'getCurrentProgramInfo:noArg',
        'getAppList:noArg',
        'getLaunchPoints:noArg',
        'getExternalInputList:noArg',
        'getSystemInfo:noArg',
        'getSoftwareInfo:noArg',
        'getPowerState:noArg',
        'getSoundOutput:noArg',
        'rawCommand',
    );

    if (   exists( $hash->{helper}{device}{inputs} )
        && ref( $hash->{helper}{device}{inputs} ) eq 'HASH'
        && scalar( keys %{ $hash->{helper}{device}{inputs} } ) > 0 )
    {
        my @inputNames =
          grep { $_ ne 'LiveTV' }
          sort keys %{ $hash->{helper}{device}{inputs} };
        push @parts, 'input:' . join( q{,}, 'LiveTV', @inputNames );
    }
    else {
        push @parts, 'input';
    }

    return join( q{ }, @parts );
}

sub ScheduleWakeupReconnect {
    my $hash = shift;
    my $name = $hash->{NAME};

    delete $hash->{helper}{reconnectDelay};

    if ( !$hash->{CD} && !::IsDisabled($name) ) {
        ::RemoveInternalTimer( $hash,
            \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest );
        ::InternalTimer( ::gettimeofday() + 2,
            \&FHEM::Devices::LGTV::LGTVWebOS::TimerStatusRequest, $hash );
    }

    return;
}

sub SetOn {
    my ( $hash, $name, @args ) = @_;

    return 'usage: on' if ( @args != 0 );

    if ( ::AttrVal( $name, 'wakeOnLanMAC', 'none' ) ne 'none' ) {
        WakeUp_Udp(
            $hash,
            ::AttrVal( $name, 'wakeOnLanMAC',       0 ),
            ::AttrVal( $name, 'wakeOnLanBroadcast', '255.255.255.255' )
        );
        ScheduleWakeupReconnect($hash);
        return;
    }

    if ( ::AttrVal( $name, 'wakeupCmd', 'none' ) ne 'none' ) {
        my $wakeupCmd = ::AttrVal( $name, 'wakeupCmd', 'none' );
        if ( $wakeupCmd =~ s/\A[ \t]*\{|\}[ \t]*\z//xg ) {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - executing wake-up command (Perl): $wakeupCmd"
            );
            my $err = ::AnalyzePerlCommand( undef, $wakeupCmd );
            if ( defined($err) && $err ne q{} ) {
                ::Log3( $name, 2,
"LGTV_WebOS ($name) - executing wake-up command (Perl) returned: $err"
                );
            }
            ScheduleWakeupReconnect($hash);
            return;
        }

        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - executing wake-up command (fhem): $wakeupCmd"
        );
        ::fhem($wakeupCmd);
        ScheduleWakeupReconnect($hash);
        return;
    }

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{powerOn}->[0], undef );
}

sub SetOff {
    my ( $hash, @args ) = @_;

    return 'usage: off' if ( @args != 0 );

    my %meta = ( fallbackUri => $lgCommands{powerOffAlt}->[0] );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{powerOff}->[0],
        undef, 'request', \%meta );
}

sub SetPictureMode {
    my ( $hash, @args ) = @_;

    return 'usage: pictureMode <mode>' if ( @args != 1 );

    my %payload = (
        category => 'picture',
        settings => { pictureMode => $args[0] },
    );
    my %meta = (
        fallbackUri => $lgCommands{setSystemSettingsLegacy}->[0],
        payload     => \%payload,
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{setSystemSettings}->[0],
        \%payload, 'request', \%meta );
}

sub SetEnergySaving {
    my ( $hash, @args ) = @_;

    return 'usage: energySaving <off|min|med|max|auto|screen_off|screen_on>'
      if ( @args != 1 );

    my $mode = $args[0];

    if ( $mode eq 'screen_off' ) {
        return SetScreen( $hash, 'off' );
    }

    if ( $mode eq 'screen_on' ) {
        return SetScreen( $hash, 'on' );
    }

    my %payload = (
        category => 'picture',
        settings => { energySaving => $mode },
    );
    my %meta = (
        fallbackUri => $lgCommands{setSystemSettingsLegacy}->[0],
        payload     => \%payload,
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{setSystemSettings}->[0],
        \%payload, 'request', \%meta );
}

sub SetShowHome {
    my ( $hash, @args ) = @_;

    return 'usage: showHome' if ( @args != 0 );

    my %payload = ( $lgCommands{launchApp}->[1] => $openApps{HomeDashboard} );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{launchApp}->[0], \%payload );
}

sub SetShowSettings {
    my ( $hash, @args ) = @_;

    return 'usage: showSettings' if ( @args != 0 );

    my %payload = ( $lgCommands{launchApp}->[1] => $openApps{Settings} );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{launchApp}->[0], \%payload );
}

sub SetScreen {
    my ( $hash, @args ) = @_;

    return 'usage: screen on/off'
      if ( @args != 1 || ( $args[0] ne 'on' && $args[0] ne 'off' ) );

    my $target   = $args[0];
    my $isLegacy = $hash->{helper}{device}{legacyScreenPower} ? 1 : 0;
    my $uri;
    my $fallbackUri;

    if ( $target eq 'off' ) {
        $uri =
            $isLegacy
          ? $lgCommands{turnOffScreenLegacy}->[0]
          : $lgCommands{turnOffScreen}->[0];
        $fallbackUri =
          $isLegacy ? undef : $lgCommands{turnOffScreenLegacy}->[0];
    }
    else {
        $uri =
            $isLegacy
          ? $lgCommands{turnOnScreenLegacy}->[0]
          : $lgCommands{turnOnScreen}->[0];
        $fallbackUri = $isLegacy ? undef : $lgCommands{turnOnScreenLegacy}->[0];
    }

    my %payload = ( standbyMode => 'active' );
    my %meta    = (
        screenTarget => $target,
        fallbackUri  => $fallbackUri,
        payload      => \%payload,
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $uri, \%payload, 'request', \%meta );
}

sub Set3D {
    my ( $hash, @args ) = @_;

    return 'usage: 3D on/off'
      if ( @args != 1 || ( $args[0] ne 'on' && $args[0] ne 'off' ) );

    my $uri =
        $args[0] eq 'on'
      ? $lgCommands{'3DOn'}->[0]
      : $lgCommands{'3DOff'}->[0];

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $uri, undef );
}

sub SetMute {
    my ( $hash, @args ) = @_;

    return 'usage: mute on/off'
      if ( @args != 1 || ( $args[0] ne 'on' && $args[0] ne 'off' ) );

    my %payload = ( $lgCommands{mute}->[1] => JsonBool( $args[0] eq 'on' ) );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{mute}->[0], \%payload );
}

sub SetVolume {
    my ( $hash, @args ) = @_;

    return 'usage: volume <0-100>'
      if ( @args != 1
        || $args[0] !~ /\A\d+\z/x
        || $args[0] < 0
        || $args[0] > 100 );

    my %payload = ( $lgCommands{volume}->[1] => int( $args[0] ) );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{volume}->[0], \%payload );
}

sub SetSoundOutput {
    my ( $hash, @args ) = @_;

    return 'usage: soundOutput <output>' if ( @args != 1 );

    my %payload = ( $lgCommands{changeSoundOutput}->[1] => $args[0] );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{changeSoundOutput}->[0],
        \%payload );
}

sub ResolveAppId {
    my $hash    = shift;
    my $appName = shift;

    return if ( !defined($appName) || $appName eq q{} );

    return $openApps{$appName} if ( exists( $openApps{$appName} ) );

    my $dynApps =
      ( exists( $hash->{helper}{device}{apps} )
          && ref( $hash->{helper}{device}{apps} ) eq 'HASH' )
      ? $hash->{helper}{device}{apps}
      : {};

    return $dynApps->{$appName} if ( exists( $dynApps->{$appName} ) );

    my $lcName = lc($appName);

    for my $key ( sort keys %{$dynApps} ) {
        return $dynApps->{$key} if ( lc($key) eq $lcName );
    }

    for my $key ( sort keys %openApps ) {
        return $openApps{$key} if ( lc($key) eq $lcName );
    }

    return $appAliases{$lcName} if ( exists( $appAliases{$lcName} ) );

    # Allow passing raw WebOS appId directly
    return $appName;
}

sub SetLaunchApp {
    my ( $hash, @args ) = @_;

    return 'usage: launchApp <appName|appId>' if ( @args < 1 );

    my $appArg = join( q{ }, @args );
    my $appId  = ResolveAppId( $hash, $appArg );

    my %payload = ( $lgCommands{launchApp}->[1] => $appId );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{launchApp}->[0], \%payload );
}

sub SetCloseApp {
    my ( $hash, @args ) = @_;

    my $appId;
    if ( @args >= 1 ) {
        $appId = ResolveAppId( $hash, join( q{ }, @args ) );
    }
    else {
        $appId = $hash->{helper}{device}{currentAppId};
    }

    return 'usage: closeApp [<appName|appId>] (no active app known)'
      if ( !defined($appId) || $appId eq q{} );

    my %payload = ( $lgCommands{closeApp}->[1] => $appId );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{closeApp}->[0], \%payload );
}

sub SetOpenURL {
    my ( $hash, @args ) = @_;

    return 'usage: openURL <http(s)://url>' if ( @args != 1 );

    my $url = $args[0];
    return 'usage: openURL <http(s)://url>'
      if ( $url !~ m{\Ahttps?://\S+\z}xi );

    my %payload = (
        id     => $openApps{Browser},
        params => { target => $url },
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{launchApp}->[0], \%payload );
}

sub SetInput {
    my ( $hash, @args ) = @_;

    return 'usage: input <inputLabel|inputId>' if ( @args < 1 );

    my $inputLabel = join( q{ }, @args );

    if ( lc($inputLabel) eq 'livetv' || lc($inputLabel) eq 'tv' ) {
        my %payload = ( $lgCommands{launchApp}->[1] => $openApps{TV} );
        $hash->{helper}{device}{runsetcmd}++;
        return CreateSendCommand( $hash, $lgCommands{launchApp}->[0],
            \%payload );
    }

    if ( exists( $hash->{helper}{device}{inputids}{$inputLabel} )
        && defined( $hash->{helper}{device}{inputids}{$inputLabel} ) )
    {
        my %payload = ( $lgCommands{switchInput}->[1] =>
              $hash->{helper}{device}{inputids}{$inputLabel}, );
        $hash->{helper}{device}{runsetcmd}++;
        return CreateSendCommand( $hash, $lgCommands{switchInput}->[0],
            \%payload );
    }

    if ( exists( $hash->{helper}{device}{inputs}{$inputLabel} )
        && defined( $hash->{helper}{device}{inputs}{$inputLabel} ) )
    {
        my %payload = ( $lgCommands{launchApp}->[1] =>
              $hash->{helper}{device}{inputs}{$inputLabel}, );
        $hash->{helper}{device}{runsetcmd}++;
        return CreateSendCommand( $hash, $lgCommands{launchApp}->[0],
            \%payload );
    }

    if ( $inputLabel =~ /\A[A-Za-z0-9_-]+\z/x ) {
        my %payload = ( $lgCommands{switchInput}->[1] => $inputLabel );
        $hash->{helper}{device}{runsetcmd}++;
        return CreateSendCommand( $hash, $lgCommands{switchInput}->[0],
            \%payload );
    }

    return "Unknown input '$inputLabel', try getExternalInputList first";
}

sub SetChannelUp {
    my ( $hash, @args ) = @_;

    return 'usage: channelUp' if ( @args != 0 );

    my %meta = ( channelStep => 1 );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{channelUp}->[0],
        undef, 'request', \%meta );
}

sub SetChannelDown {
    my ( $hash, @args ) = @_;

    return 'usage: channelDown' if ( @args != 0 );

    my %meta = ( channelStep => -1 );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{channelDown}->[0],
        undef, 'request', \%meta );
}

sub SetGetChannelList {
    my ( $hash, @args ) = @_;

    return 'usage: getChannelList' if ( @args != 0 );

    my %payload = ( mode => 'all' );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{getChannelList}->[0],
        \%payload );
}

sub FindChannelByNumber {
    my ( $hash, $targetNum ) = @_;

    return unless ( ref( $hash->{helper}{device}{channels} ) eq 'HASH' );

    for my $ch ( values %{ $hash->{helper}{device}{channels} } ) {
        if ( defined( $ch->{channelNumber} )
            && $ch->{channelNumber} eq $targetNum )
        {
            return $ch;
        }
    }

    return;
}

sub NormalizeChannelName {
    my $val = shift;

    return q{} unless ( defined($val) );

    my $decoded = $val;
    if ( !Encode::is_utf8($decoded) ) {
        try {
            $decoded = Encode::decode_utf8( $val, Encode::FB_CROAK() );
        }
        catch {
            $decoded = $val;
        };
    }

    utf8::upgrade($decoded);
    $decoded = lc($decoded);
    $decoded =~ s/\s+//xg;

    return $decoded;
}

sub FindChannelByName {
    my ( $hash, $targetName ) = @_;

    return unless ( ref( $hash->{helper}{device}{channels} ) eq 'HASH' );

    my $needle = NormalizeChannelName($targetName);

    for my $ch ( values %{ $hash->{helper}{device}{channels} } ) {
        next unless ( defined( $ch->{channelName} ) );
        return $ch if ( NormalizeChannelName( $ch->{channelName} ) eq $needle );
    }

    return;
}

sub GetNextChannel {
    my ( $hash, $direction ) = @_;

    return unless ( ref( $hash->{helper}{device}{channels} ) eq 'HASH' );

    my @channels = sort {
             ( $a->{channelNumber} // 0 ) <=> ( $b->{channelNumber} // 0 )
          || ( $a->{channelNumber} // q{} ) cmp( $b->{channelNumber} // q{} )
    } values %{ $hash->{helper}{device}{channels} };

    my $total = scalar(@channels);
    return if ( $total == 0 );

    my $curName = ::ReadingsVal( $hash->{NAME}, 'channelName', q{} );
    my $curNum  = ::ReadingsVal( $hash->{NAME}, 'channel',     q{} );
    my $curPos  = -1;

    for my $i ( 0 .. $total - 1 ) {
        if (
            (
                $curName ne q{}
                && ( $channels[$i]->{channelName} // q{} ) eq $curName
            )
            || ( $curNum ne q{}
                && ( $channels[$i]->{channelNumber} // q{} ) eq $curNum )
          )
        {
            $curPos = $i;
            last;
        }
    }

    my $nextIdx = $curPos == -1 ? 0 : ( $curPos + $direction ) % $total;
    return $channels[$nextIdx];
}

sub SetChannel {
    my ( $hash, @args ) = @_;

    return 'usage: channel <channelNumber|channelName>' if ( @args < 1 );

    my $target = join( q{ }, @args );
    my %payload;

    my $match =
      $target =~ /\A\d+(?:[-.]\d+)?\z/x
      ? FindChannelByNumber( $hash, $target )
      : FindChannelByName( $hash, $target );

    if ( defined($match) ) {
        if ( defined( $match->{channelId} ) && $match->{channelId} ne q{} ) {
            $payload{channelId} = $match->{channelId};
        }
        else {
            $payload{ $lgCommands{openChannel}->[1] } =
              $match->{channelNumber};
        }
    }
    else {
        $payload{ $lgCommands{openChannel}->[1] } = $target;
    }

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{openChannel}->[0], \%payload );
}

sub SetStation {
    my ( $hash, @args ) = @_;

    return 'usage: station <stationName>' if ( @args < 1 );

    my $target = join( q{ }, @args );
    my $match  = FindChannelByName( $hash, $target );

    return
"Station '$target' not found in cached channel list (run getChannelList first)"
      unless ( defined($match) );

    my %payload =
        ( defined( $match->{channelId} ) && $match->{channelId} ne q{} )
      ? ( channelId => $match->{channelId} )
      : ( $lgCommands{openChannel}->[1] => $match->{channelNumber} );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{openChannel}->[0], \%payload );
}

sub SetScreenMsg {
    my ( $hash, @args ) = @_;

    return 'usage: screenMsg <message>' if ( @args < 1 );

    my $msg     = join( q{ }, @args );
    my $decoded = Encode::is_utf8($msg) ? $msg : Encode::decode_utf8($msg);
    my %payload = ( $lgCommands{screenMsg}->[1] => $decoded );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{screenMsg}->[0], \%payload );
}

sub SetScreenAlert {
    my ( $hash, @args ) = @_;

    return 'usage: screenAlert <message>' if ( @args < 1 );

    my $msg     = join( q{ }, @args );
    my $decoded = Encode::is_utf8($msg) ? $msg : Encode::decode_utf8($msg);
    my %payload = (
        $lgCommands{screenAlert}->[1] => $decoded,
        buttons                       => [
            {
                label      => 'OK',
                focus      => JsonBool(1),
                buttonType => 'ok',
            }
        ],
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{screenAlert}->[0], \%payload );
}

sub SetSendText {
    my ( $hash, @args ) = @_;

    return 'usage: sendText <text>' if ( @args < 1 );

    my $text    = join( q{ }, @args );
    my $decoded = Encode::is_utf8($text) ? $text : Encode::decode_utf8($text);
    my %payload = (
        $lgCommands{insertText}->[1] => $decoded,
        replace                      => JsonBool(0),
    );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{insertText}->[0], \%payload );
}

sub SetDeleteCharacters {
    my ( $hash, @args ) = @_;

    my $count = @args >= 1 ? $args[0] : 1;
    return 'usage: deleteCharacters [<count>]'
      if ( @args > 1 || $count !~ /\A\d+\z/x || $count < 1 );

    my %payload = ( $lgCommands{deleteCharacters}->[1] => int($count) );

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $lgCommands{deleteCharacters}->[0],
        \%payload );
}

sub SetRemoteControl {
    my ( $hash, @args ) = @_;

    return 'usage: remoteControl <button>' if ( @args != 1 );

    my $button = uc( $args[0] );
    return 'usage: remoteControl <button>'
      if ( $button !~ /\A[A-Z0-9_]+\z/x );

    my $cmdStr =
      $button eq 'CLICK'
      ? "type:click\n\n"
      : "type:button\nname:${button}\n\n";

    return SendPointerCommand( $hash, $cmdStr );
}

sub SetRawCommand {
    my ( $hash, @args ) = @_;

    return 'usage: rawCommand <ssap://uri> [<jsonPayload>]' if ( @args < 1 );

    my $uri = shift @args;
    $uri = 'ssap://' . $uri if ( $uri !~ m{\Assap://}xi );

    my $payload;
    if ( @args >= 1 ) {
        my $rawJson = join( q{ }, @args );
        my $bytes =
          Encode::is_utf8($rawJson) ? Encode::encode_utf8($rawJson) : $rawJson;
        my $decodeErr;
        try {
            $payload = decode_json($bytes);
        }
        catch {
            $decodeErr = $_;
        };
        return "Invalid JSON payload: $decodeErr" if ( defined($decodeErr) );
        return 'JSON payload must be an object'
          if ( ref($payload) ne 'HASH' );
    }

    $hash->{helper}{device}{runsetcmd}++;
    return CreateSendCommand( $hash, $uri, $payload );
}

sub Get {
    my ( $hash, $name, $cmd, @args ) = @_;

    return 'Unknown argument ?, choose one of '
      . 'appList:noArg channelList:noArg inputList:noArg serviceList:noArg systemInfo:noArg'
      if ( !defined($cmd) || $cmd eq '?' );

    if ( $cmd eq 'appList' ) {
        return FormatAppList($hash);
    }

    if ( $cmd eq 'channelList' ) {
        return FormatChannelList($hash);
    }

    if ( $cmd eq 'inputList' ) {
        return FormatInputList($hash);
    }

    if ( $cmd eq 'serviceList' ) {
        return FormatServiceList($hash);
    }

    if ( $cmd eq 'systemInfo' ) {
        return FormatSystemInfo($hash);
    }

    return "Unknown argument $cmd, choose one of "
      . 'appList:noArg channelList:noArg inputList:noArg serviceList:noArg systemInfo:noArg';
}

sub FormatAppList {
    my $hash = shift;

    my %apps = (%openApps);
    if ( exists( $hash->{helper}{device}{apps} )
        && ref( $hash->{helper}{device}{apps} ) eq 'HASH' )
    {
        for my $title ( keys %{ $hash->{helper}{device}{apps} } ) {
            $apps{$title} = $hash->{helper}{device}{apps}{$title};
        }
    }

    my @lines = map { sprintf( '%-24s => %s', $_, $apps{$_} ) } sort keys %apps;
    return join( "\n", @lines );
}

sub FormatChannelList {
    my $hash = shift;

    if (  !exists( $hash->{helper}{device}{channels} )
        || ref( $hash->{helper}{device}{channels} ) ne 'HASH'
        || !%{ $hash->{helper}{device}{channels} } )
    {
        return
            'No channel list cached. Run "set '
          . $hash->{NAME}
          . ' getChannelList" first.';
    }

    my @channels = sort {
             ( $a->{channelNumber} // 0 ) <=> ( $b->{channelNumber} // 0 )
          || ( $a->{channelNumber} // q{} ) cmp( $b->{channelNumber} // q{} )
    } values %{ $hash->{helper}{device}{channels} };

    my @lines = map {
        sprintf( '%-6s %-30s (%s)',
            $_->{channelNumber} // '-',
            $_->{channelName}   // '-',
            $_->{channelId}     // '-' )
    } @channels;

    return join( "\n", @lines );
}

sub FormatInputList {
    my $hash = shift;

    if (  !exists( $hash->{helper}{device}{inputs} )
        || ref( $hash->{helper}{device}{inputs} ) ne 'HASH'
        || !%{ $hash->{helper}{device}{inputs} } )
    {
        return
            'No external inputs cached. Run "set '
          . $hash->{NAME}
          . ' getExternalInputList" first.';
    }

    my @lines;
    for my $label ( sort keys %{ $hash->{helper}{device}{inputs} } ) {
        my $appId   = $hash->{helper}{device}{inputs}{$label}     // '-';
        my $inputId = $hash->{helper}{device}{inputids}{$label}   // '-';
        my $port    = $hash->{helper}{device}{inputports}{$label} // '-';
        push @lines,
          sprintf( '%-20s => %s (port: %s, app: %s)',
            $label, $inputId, $port, $appId );
    }

    return join( "\n", @lines );
}

sub FormatServiceList {
    my $hash = shift;

    if (  !exists( $hash->{helper}{device}{services} )
        || ref( $hash->{helper}{device}{services} ) ne 'HASH'
        || !%{ $hash->{helper}{device}{services} } )
    {
        return
            'No service list cached. Run "set '
          . $hash->{NAME}
          . ' getServiceList" first.';
    }

    my @lines = map {
        sprintf( '%-36s => %s', $_, $hash->{helper}{device}{services}{$_} )
    } sort keys %{ $hash->{helper}{device}{services} };

    return join( "\n", @lines );
}

sub FormatSystemInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    my @fields = qw(
      modelName productName deviceOS deviceOSVersion firmwareVersion modelCode
      receiverType serialNumber deviceId country featuresDvr programMode
      powerState soundOutput
    );

    my @lines;
    for my $field (@fields) {
        my $val = ::ReadingsVal( $name, $field, undef );
        push @lines, sprintf( '%-18s: %s', $field, $val )
          if ( defined($val) );
    }

    return @lines
      ? join( "\n", @lines )
      : 'No system info available yet. Connect or run getSystemInfo / getSoftwareInfo.';
}

sub Open {
    my $hash = shift;
    my $name = $hash->{NAME};

    if ( $hash->{CD} ) {
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - socket already open, skipping Open" );
        return;
    }

    my $host     = $hash->{HOST};
    my $portMode = ::AttrVal( $name, 'port',           'auto' );
    my $timeout  = ::AttrVal( $name, 'connectTimeout', 0.1 );

    ::Log3( $name, 4, "LGTV_WebOS ($name) - Baue Socket Verbindung auf" );

    my $socket;
    my $connectedPort;

    if ( $portMode eq 'auto' || $portMode eq '3001' ) {
        $socket = IO::Socket::SSL->new(
            PeerHost           => $host,
            PeerPort           => 3001,
            Proto              => 'tcp',
            SSL_startHandshake => 1,
            SSL_verify_mode    => IO::Socket::SSL::SSL_VERIFY_NONE(),
            KeepAlive          => 1,
            Timeout            => $timeout,
        );
        $connectedPort = 3001 if ($socket);
    }

    if ( !$socket && ( $portMode eq 'auto' || $portMode eq '3000' ) ) {
        $socket = IO::Socket::INET->new(
            PeerHost  => $host,
            PeerPort  => 3000,
            Proto     => 'tcp',
            KeepAlive => 1,
            Timeout   => $timeout,
        );
        $connectedPort = 3000 if ($socket);
    }

    if ( !$socket ) {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) Couldn't connect to $host (port mode: $portMode)"
        );
        return;
    }

    $hash->{FD}                            = $socket->fileno();
    $hash->{CD}                            = $socket;
    $hash->{PORT}                          = $connectedPort;
    $hash->{PARTIAL}                       = q{};
    $hash->{helper}{wsUpgraded}            = 0;
    $hash->{helper}{wsFrag}                = q{};
    $hash->{helper}{device}{registered}    = 0;
    $hash->{helper}{device}{standby}       = 0;
    $hash->{helper}{device}{runsetcmd}     = 0;
    $hash->{helper}{device}{unsupported}   = {};
    $hash->{helper}{requests}              = {};
    $hash->{helper}{subscriptions}         = {};
    $hash->{helper}{awaitingResponseSince} = 0;
    $selectlist{$name}                     = $hash;

    $hash->{helper}->{lastResponse} =
      int( ::gettimeofday() );    # Check Socket KeepAlive

    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - Socket Connected on port $connectedPort" );

    Handshake($hash);
    ::Log3( $name, 4, "LGTV_WebOS ($name) - start Handshake" );

    return;
}

sub Close {
    my $hash = shift;
    my $name = $hash->{NAME};

    ClosePointerSocket($hash);

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::CheckConnectTimeout );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::RunInitialDiscovery );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::RunStatusQueries );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetCurrentChannel );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetForegroundAppInfo );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::Get3DStatus );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetExternalInputList );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetPowerState );
    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetChannelProgramInfo );

    return if ( !$hash->{CD} );

    delete( $hash->{PARTIAL} );

    try {
        close( $hash->{CD} ) if ( $hash->{CD} );
    }
    catch {
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - error while closing socket: $_" );
    };

    delete( $hash->{CD} );
    delete( $selectlist{$name} );
    delete( $hash->{FD} );

    $hash->{helper}{wsUpgraded}            = 0;
    $hash->{helper}{wsFrag}                = q{};
    $hash->{helper}{device}{registered}    = 0;
    $hash->{helper}{device}{standby}       = 0;
    $hash->{helper}{device}{runsetcmd}     = 0;
    $hash->{helper}{requests}              = {};
    $hash->{helper}{subscriptions}         = {};
    $hash->{helper}{pointerQueue}          = [];
    $hash->{helper}{awaitingResponseSince} = 0;

    if ( !::IsDisabled($name) ) {
        ::readingsBeginUpdate($hash);
        ::readingsBulkUpdateIfChanged( $hash, 'state', 'off' );
        ::readingsBulkUpdateIfChanged( $hash, 'power', 'off' );
        ::readingsEndUpdate( $hash, 1 );
    }

    ::Log3( $name, 4, "LGTV_WebOS ($name) - Socket Disconnected" );

    return;
}

sub Write {
    my $hash   = shift;
    my $string = shift;

    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - WriteFn called" );

    if ( !$hash->{CD} ) {
        ::Log3( $name, 4, "LGTV_WebOS ($name) - socket not connected" );
        return;
    }

    ::Log3( $name, 5, "LGTV_WebOS ($name) - Write bytes: " . length($string) );

    try {
        syswrite( $hash->{CD}, $string );
    }
    catch {
        if (   blessed($_)
            && $_->isa('autodie::exception')
            && $_->matches(':io') )
        {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - can't write to socket, autodie exception: $_"
            );
            Close($hash);
        }
        else {
            ::Log3( $name, 2,
                "LGTV_WebOS ($name) - can't write to socket: $_" );
        }
    };

    return;
}

sub SocketKeepAlive {
    my $hash = shift;
    my $name = $hash->{NAME};

    return if ( !$hash->{CD} );

    my $keepAliveTime = ::AttrVal( $name, 'keepAliveCheckTime', 0 );
    return if ( $keepAliveTime <= 0 );

    my $awaitingSince = $hash->{helper}{awaitingResponseSince} // 0;
    return if ( $awaitingSince <= 0 );

    if ( ::gettimeofday() - $awaitingSince > $keepAliveTime ) {
        SocketClosePresenceAbsent( $hash, 'absent' );
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - KeepAlive It looks like there no Data more response"
        );
    }

    return;
}

sub Read {
    my $hash = shift;
    my $name = $hash->{NAME};

    my $len;
    my $buf;
    my $readError = 0;

    ::Log3( $name, 4, "LGTV_WebOS ($name) - ReadFn started" );

    try {
        $len = sysread( $hash->{CD}, $buf, 16384 );
    }
    catch {
        $readError = 1;
        if (   blessed($_)
            && $_->isa('autodie::exception')
            && $_->matches(':io') )
        {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - can't read from socket, autodie exception: $_"
            );
            Close($hash);
        }
        else {
            ::Log3( $name, 2,
                "LGTV_WebOS ($name) - can't read from socket: $_" );
        }
    };

    return if ($readError);

    if ( !defined($len) || !$len ) {
        Close($hash);
        return;
    }

    unless ( defined($buf) ) {
        ::Log3( $name, 3, "LGTV_WebOS ($name) - no data received" );
        return;
    }

    ProcessRead( $hash, $buf );

    return;
}

sub ProcessRead {
    my $hash = shift;
    my $data = shift;

    my $name   = $hash->{NAME};
    my $buffer = ( $hash->{PARTIAL} // q{} ) . $data;

    $hash->{helper}->{lastResponse} = int( ::gettimeofday() );
    $hash->{helper}{awaitingResponseSince} = 0;

    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - process read, buffer length: "
          . length($buffer) );

    # Handle initial HTTP 101 WebSocket upgrade response
    if ( !$hash->{helper}{wsUpgraded} ) {
        if ( $buffer =~ /\A(.*?\r\n\r\n)(.*)\z/xs ) {
            my ( $headerBlock, $remaining ) = ( $1, $2 );
            $hash->{PARTIAL} = q{};

            my $hasImmediateClose =
              ( length($remaining) >= 2
                  && ( unpack( 'C', $remaining ) & 0x0F ) == 0x8 ) ? 1 : 0;

            my $ok =
              ProcessHttpUpgrade( $hash, $headerBlock, $hasImmediateClose );
            return unless ($ok);

            $buffer = $remaining;
            return if ( $buffer eq q{} );
        }
        else {
            $buffer = q{} if ( length($buffer) > $MAX_BUFFER_LENGTH );
            $hash->{PARTIAL} = $buffer;
            return;
        }
    }

    # Decode RFC 6455 WebSocket frames
    my $tail = DecodeWebSocketFrames( $hash, $buffer );

    if ( length($tail) > $MAX_BUFFER_LENGTH ) {
        ::Log3( $name, 3,
"LGTV_WebOS ($name) - PARTIAL buffer exceeded limit ($MAX_BUFFER_LENGTH), clearing"
        );
        $tail = q{};
    }

    $hash->{PARTIAL} = $tail;
    ::Log3( $name, 5,
        "LGTV_WebOS ($name) - remaining PARTIAL length: " . length($tail) );

    return;
}

sub DecodeWebSocketFrames {
    my $hash   = shift;
    my $buffer = shift;
    my $name   = $hash->{NAME};

    while ( length($buffer) >= 2 ) {
        my ( $b0, $b1 ) = unpack( 'CC', $buffer );
        my $fin        = ( $b0 & 0x80 ) >> 7;
        my $opcode     = $b0 & 0x0F;
        my $masked     = ( $b1 & 0x80 ) >> 7;
        my $payloadLen = $b1 & 0x7F;
        my $offset     = 2;

        if ( $payloadLen == 126 ) {
            last if ( length($buffer) < 4 );
            $payloadLen = unpack( 'n', substr( $buffer, 2, 2 ) );
            $offset     = 4;
        }
        elsif ( $payloadLen == 127 ) {
            last if ( length($buffer) < 10 );
            my ( $hi, $lo ) = unpack( 'NN', substr( $buffer, 2, 8 ) );
            $payloadLen = $hi * 4_294_967_296 + $lo;
            $offset     = 10;
        }

        my $maskKey;
        if ($masked) {
            last if ( length($buffer) < $offset + 4 );
            $maskKey = substr( $buffer, $offset, 4 );
            $offset += 4;
        }

        last if ( length($buffer) < $offset + $payloadLen );

        my $framePayload = substr( $buffer, $offset, $payloadLen );
        substr( $buffer, 0, $offset + $payloadLen, q{} );

        if ( $masked && defined($maskKey) ) {
            my $unmasked = q{};
            for my $i ( 0 .. $payloadLen - 1 ) {
                $unmasked .=
                  substr( $framePayload, $i,     1 ) ^
                  substr( $maskKey,      $i % 4, 1 );
            }
            $framePayload = $unmasked;
        }

        $hash->{LAST_RECV} = time();

        if ( $opcode == 0x9 ) {
            ::Log3( $name, 4,
                "LGTV_WebOS ($name) - received WebSocket PING, sending PONG" );
            Write( $hash, Hybi10Encode( $framePayload, 'pong', 1 ) );
            next;
        }

        if ( $opcode == 0xA ) {
            ::Log3( $name, 5, "LGTV_WebOS ($name) - received WebSocket PONG" );
            next;
        }

        if ( $opcode == 0x8 ) {
            HandleWebSocketClose( $hash, $framePayload );
            return q{};
        }

        if ( $opcode == 0x1 || $opcode == 0x2 || $opcode == 0x0 ) {
            if ( !$fin ) {
                $hash->{helper}{wsFrag} .= $framePayload;
                next;
            }

            my $message = ( $hash->{helper}{wsFrag} // q{} ) . $framePayload;
            $hash->{helper}{wsFrag} = q{};

            ResponseProcessing( $hash, $message );
        }
    }

    return $buffer;
}

sub Handshake {
    my $hash = shift;

    my $name  = $hash->{NAME};
    my $host  = $hash->{HOST};
    my $port  = $hash->{PORT} // 3000;
    my $wsKey = GenerateWsKey();

    my $wsHandshakeCmd = q{};
    $wsHandshakeCmd .= "GET / HTTP/1.1\r\n";
    $wsHandshakeCmd .= "Host: ${host}:${port}\r\n";
    $wsHandshakeCmd .= "User-Agent: FHEM\r\n";
    $wsHandshakeCmd .= "Upgrade: websocket\r\n";
    $wsHandshakeCmd .= "Connection: Upgrade\r\n";
    $wsHandshakeCmd .= "Sec-WebSocket-Version: 13\r\n";
    $wsHandshakeCmd .= "Sec-WebSocket-Key: ${wsKey}\r\n";
    $wsHandshakeCmd .= "\r\n";

    $hash->{helper}{wsKey}                 = $wsKey;
    $hash->{helper}{awaitingResponseSince} = ::gettimeofday()
      unless ( $hash->{helper}{awaitingResponseSince} );

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::CheckConnectTimeout );
    ::InternalTimer( ::gettimeofday() + $HANDSHAKE_TIMEOUT,
        \&FHEM::Devices::LGTV::LGTVWebOS::CheckConnectTimeout, $hash );

    Write( $hash, $wsHandshakeCmd );
    ::Log3( $name, 4, "LGTV_WebOS ($name) - send Handshake to WriteFn" );

    return;
}

sub CheckConnectTimeout {
    my $hash = shift;
    my $name = $hash->{NAME};

    if ( $hash->{CD} && !$hash->{helper}{wsUpgraded} ) {
        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - Handshake timeout, resetting connection" );
        Close($hash);
    }

    return;
}

sub UpdateSleepPowerState {
    my ( $hash, $powerState ) = @_;

    $hash->{helper}{device}{standby} = 1;

    ::readingsBeginUpdate($hash);
    ::readingsBulkUpdateIfChanged( $hash, 'powerState', $powerState );
    ::readingsBulkUpdateIfChanged( $hash, 'screen',     'off' );
    ::readingsEndUpdate( $hash, 1 );

    return;
}

sub HandleWebSocketClose {
    my ( $hash, $framePayload ) = @_;
    my $name = $hash->{NAME};

    my $closeCode;
    my $reason = q{};

    if ( defined($framePayload) && length($framePayload) >= 2 ) {
        my $candidate = unpack( 'n', substr( $framePayload, 0, 2 ) );
        if ( $candidate >= 1000 && $candidate <= 4999 ) {
            $closeCode = $candidate;
            $reason = EncodeReadingValue( substr( $framePayload, 2 ) ) // q{};
        }
        else {
            $reason = EncodeReadingValue($framePayload) // q{};
        }
        $reason =~ s/[\r\n]+/ /xg;
        $reason =~ s/\A\s+|\s+\z//xg;
    }

    my $codeDesc = defined($closeCode) ? $closeCode : 'none';

    if ( $reason =~ /server[ ]shutting[ ]down/xi
        || ( defined($closeCode) && $closeCode == 1001 ) )
    {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - TV is shutting down WebSocket server (code: $codeDesc, reason: $reason)"
        );
        UpdateSleepPowerState( $hash, 'Shutting Down' );
    }
    elsif ( $reason =~ /try[ ]again[ ]later/xi
        || ( defined($closeCode) && $closeCode == 1013 ) )
    {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - TV WebSocket server unavailable / sleeping (code: $codeDesc, reason: $reason)"
        );
        UpdateSleepPowerState( $hash, 'Standby' );
    }
    else {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - received WebSocket CLOSE frame (code: $codeDesc, reason: $reason)"
        );
    }

    Close($hash);

    return;
}

sub ProcessHttpUpgrade {
    my ( $hash, $response, $hasImmediateClose ) = @_;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::CheckConnectTimeout );

    if ( $response !~ m{\AHTTP/1\.1[ ]101\b}xi ) {
        if ( $response =~ /server[ ]shutting[ ]down/xi ) {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - TV is shutting down WebSocket server during handshake"
            );
            UpdateSleepPowerState( $hash, 'Shutting Down' );
        }
        elsif ($response =~ /try[ ]again[ ]later/xi
            || $response =~ m{\AHTTP/1\.1[ ]503\b}xi )
        {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - TV WebSocket server unavailable during handshake (Try Again Later)"
            );
            UpdateSleepPowerState( $hash, 'Standby' );
        }
        else {
            ::Log3( $name, 3,
"LGTV_WebOS ($name) - ERROR: Unexpected handshake response: $response"
            );
        }
        Close($hash);
        return 0;
    }

    my $header    = Header2Hash($response);
    my $keyAccept = $header->{'sec-websocket-accept'};

    if ( !defined($keyAccept) ) {
        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - ERROR: Missing Sec-WebSocket-Accept header" );
        Close($hash);
        return 0;
    }

    ::Log3( $name, 5, "LGTV_WebOS ($name) - keyAccept: $keyAccept" );

    my $expectedResponse = ComputeWsAccept( $hash->{helper}{wsKey} );

    if ( $keyAccept eq $expectedResponse ) {
        $hash->{helper}{wsUpgraded} = 1;
        if ($hasImmediateClose) {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - WS upgrade followed immediately by CLOSE frame"
            );
            return 1;
        }

        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - Successful WS connection to $hash->{HOST}" );

        Pairing($hash);
        ::Log3( $name, 4, "LGTV_WebOS ($name) - start pairing routine" );
        return 1;
    }

    Close($hash);
    ::Log3( $name, 3,
"LGTV_WebOS ($name) - ERROR: Unsuccessful WS connection to $hash->{HOST}"
    );
    return 0;
}

sub ResponseProcessing {
    my ( $hash, $response ) = @_;
    my $name = $hash->{NAME};

    return if ( !defined($response) || $response eq q{} );

    if ( $response =~ m{\AHTTP/1\.1[ ]101\b}xi ) {
        ProcessHttpUpgrade( $hash, $response );
        return;
    }

    my $rawJson =
      Encode::is_utf8($response) ? Encode::encode_utf8($response) : $response;

    ::Log3( $name, 5, "LGTV_WebOS ($name) - JSON received: $rawJson" );

    my $decode_json;
    try {
        $decode_json = decode_json($rawJson);
    }
    catch {
        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - JSON error while decoding response: $_" );
    };

    return unless ( defined($decode_json) && ref($decode_json) eq 'HASH' );

    WriteReadings( $hash, $decode_json );

    return;
}

sub WriteServiceReadings {
    my $hash        = shift;
    my $decode_json = shift;

    $hash->{helper}{device}{services} = {};

    for my $service ( @{ $decode_json->{payload}{services} } ) {
        next if ( ref($service) ne 'HASH' || !defined( $service->{name} ) );
        my $ver = 'v.' . ( $service->{version} // q{} );
        $hash->{helper}{device}{services}{ $service->{name} } = $ver;
        ::readingsBulkUpdateIfChanged( $hash, 'service_' . $service->{name},
            $ver );
    }

    return;
}

sub WriteDeviceReadings {
    my $hash        = shift;
    my $decode_json = shift;

    my $devices = $decode_json->{payload}{devices};
    return if ( ref($devices) ne 'ARRAY' || scalar( @{$devices} ) == 0 );

    $hash->{helper}{device}{inputs}     = {};
    $hash->{helper}{device}{inputapps}  = {};
    $hash->{helper}{device}{inputids}   = {};
    $hash->{helper}{device}{inputports} = {};

    for my $device ( @{$devices} ) {
        next if ( ref($device) ne 'HASH' || !defined( $device->{label} ) );

        my $label = ::makeDeviceName( EncodeReadingValue( $device->{label} ) );
        my $appId = $device->{appId};
        my $id    = $device->{id};

        if ( defined($appId) ) {
            $hash->{helper}{device}{inputs}{$label}    = $appId;
            $hash->{helper}{device}{inputapps}{$appId} = $label;
        }

        if ( defined($id) ) {
            $hash->{helper}{device}{inputids}{$label} = $id;
        }

        if ( defined( $device->{port} ) ) {
            $hash->{helper}{device}{inputports}{$label} = $device->{port};
        }

        my $connState = IsJsonTrue( $device->{connected} ) ? 'true' : 'false';
        ::readingsBulkUpdateIfChanged(
            $hash,
            'extInput_' . $label,
            'connect_' . $connState
        );
    }

    return;
}

sub WriteProgramEntry {
    my ( $hash, $prefix, $program, $startStr, $endStr ) = @_;

    my $title = EncodeReadingValue( $program->{programName} // '-' );
    my $desc  = EncodeReadingValue( $program->{description} // '-' );
    my $rating =
      (      ref( $program->{rating} ) eq 'ARRAY'
          && ref( $program->{rating}->[0] ) eq 'HASH'
          && defined( $program->{rating}->[0]->{ratingValue} ) )
      ? EncodeReadingValue( $program->{rating}->[0]->{ratingValue} )
      : '-';
    my $timeRange =
      FormatTimeRange( $program->{localStartTime}, $program->{localEndTime} );

    ::readingsBulkUpdateIfChanged(
        $hash,
        $prefix . 'Title',
        $title ne q{} ? $title : '-'
    );
    ::readingsBulkUpdateIfChanged(
        $hash,
        $prefix . 'Description',
        $desc ne q{} ? $desc : '-'
    );
    ::readingsBulkUpdateIfChanged(
        $hash,
        $prefix . 'Rating',
        $rating ne q{} ? $rating : '-'
    );
    ::readingsBulkUpdateIfChanged( $hash, $prefix . 'Time', $timeRange );
    ::readingsBulkUpdateIfChanged(
        $hash,
        $prefix . 'StartTime',
        $startStr // '-'
    );
    ::readingsBulkUpdateIfChanged( $hash, $prefix . 'EndTime', $endStr // '-' );

    return;
}

sub ClearNextProgramReadings {
    my $hash = shift;

    ::readingsBulkUpdateIfChanged( $hash, 'channelNextTitle',       '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelNextDescription', '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelNextRating',      '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelNextTime',        '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelNextStartTime',   '-' );
    ::readingsBulkUpdateIfChanged( $hash, 'channelNextEndTime',     '-' );

    return;
}

sub WriteCurrentProgramReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};

    require Date::Parse;

    my $startStr = FormatStartEndTime( $payload->{localStartTime} );
    my $endStr   = FormatStartEndTime( $payload->{localEndTime} );

    if ( defined($endStr) ) {
        my $endEpoch = Date::Parse::str2time($endStr);
        $hash->{helper}{device}{programEndTime} = $endEpoch
          if ( defined($endEpoch) );
    }

    WriteProgramEntry( $hash, 'channelCurrent', $payload, $startStr, $endStr );

    return;
}

sub WriteProgramlistReadings {
    my $hash        = shift;
    my $decode_json = shift;

    require Date::Parse;

    my $count = 0;
    for my $program ( @{ $decode_json->{payload}{programList} } ) {
        next if ( ref($program) ne 'HASH' );

        my $endStr   = FormatStartEndTime( $program->{localEndTime} );
        my $startStr = FormatStartEndTime( $program->{localStartTime} );
        next unless ( defined($endStr) );

        my $endEpoch = Date::Parse::str2time($endStr);
        next if ( !defined($endEpoch) || $endEpoch <= time() );

        if ( $count == 0 ) {
            $hash->{helper}{device}{programEndTime} = $endEpoch;
            WriteProgramEntry( $hash, 'channelCurrent', $program, $startStr,
                $endStr );
        }
        elsif ( $count == 1 ) {
            WriteProgramEntry( $hash, 'channelNext', $program, $startStr,
                $endStr );
        }

        $count++;
        last if ( $count > 1 );
    }

    ClearNextProgramReadings($hash) if ( $count < 2 );

    return;
}

sub WriteAppListReadings {
    my $hash        = shift;
    my $decode_json = shift;

    my $isFullAppList =
      (     !ref( $decode_json->{payload}{launchPoints} )
          && ref( $decode_json->{payload}{apps} ) eq 'ARRAY' )
      ? 1
      : 0;
    my $items =
         $decode_json->{payload}{launchPoints}
      || $decode_json->{payload}{apps}
      || [];

    return if ( ref($items) ne 'ARRAY' || scalar( @{$items} ) == 0 );

    $hash->{helper}{device}{apps}     = {};
    $hash->{helper}{device}{appnames} = {};

    for my $app ( @{$items} ) {
        next if ( ref($app) ne 'HASH' );

        my $appId = $app->{id} // $app->{appId};
        my $title = $app->{title};
        next if ( !defined($appId) || $appId eq q{} );
        next if ( !defined($title) || $title eq q{} );

        # Skip external input apps from launchApp list
        next
          if ( $appId =~ /com\.webos\.app\.(?:externalinput|hdmi)/x );

        # Filter internal system/overlay apps when parsing full listApps
        if ($isFullAppList) {
            next if ( $appId =~ /\Acom\.webos\.app\.(?!browser\z|livetv\z)/x );
            next if ( $appId =~ /\Acom\.palm\.app\./x );
            next if ( $appId =~ /overlay|delivery|hdmi/xi );
        }

        my $cleanTitle = ::makeDeviceName( EncodeReadingValue($title) );
        next if ( !defined($cleanTitle) || $cleanTitle eq q{} );

        $hash->{helper}{device}{apps}{$cleanTitle} = $appId;
        $hash->{helper}{device}{appnames}{$appId}  = $cleanTitle;
    }

    return;
}

sub WriteChannelListReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};

    my $channels =
         $payload->{channelList}
      || $payload->{list}
      || $payload->{channels};
    return unless ( ref($channels) eq 'ARRAY' );

    my %cached;
    for my $ch ( @{$channels} ) {
        next if ( ref($ch) ne 'HASH' );

        my $num  = $ch->{channelNumber} // $ch->{channelNo};
        my $name = EncodeReadingValue( $ch->{channelName} // q{} );
        my $id   = $ch->{channelId} // q{};
        next unless ( defined($num) );

        my $key = $id ne q{} ? $id : $num;
        $cached{$key} = {
            channelNumber => $num,
            channelName   => $name,
            channelId     => $id,
        };
    }

    $hash->{helper}{device}{channels} = \%cached;
    ::readingsBulkUpdateIfChanged( $hash, 'channelCount',
        scalar( keys %cached ) );

    return;
}

sub WriteSystemInfoReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};

    ::readingsBulkUpdateIfChanged( $hash, 'modelName',
        EncodeReadingValue( $payload->{modelName} ) )
      if ( defined( $payload->{modelName} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'receiverType',
        EncodeReadingValue( $payload->{receiverType} ) )
      if ( defined( $payload->{receiverType} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'serialNumber',
        EncodeReadingValue( $payload->{serialNumber} ) )
      if ( defined( $payload->{serialNumber} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'programMode',
        IsJsonTrue( $payload->{programMode} ) ? 'true' : 'false' )
      if ( exists( $payload->{programMode} ) );

    if ( ref( $payload->{features} ) eq 'HASH' ) {
        my $dvr =
          exists( $payload->{features}{dvr} )
          ? $payload->{features}{dvr}
          : $payload->{features}{drv};
        ::readingsBulkUpdateIfChanged( $hash, 'featuresDvr',
            IsJsonTrue($dvr) ? 'true' : 'false' )
          if ( defined($dvr) );
    }

    return;
}

sub WriteSoftwareInfoReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};

    ::readingsBulkUpdateIfChanged( $hash, 'productName',
        EncodeReadingValue( $payload->{product_name} ) )
      if ( defined( $payload->{product_name} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'modelCode',
        EncodeReadingValue( $payload->{model_name} ) )
      if ( defined( $payload->{model_name} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'deviceId',
        EncodeReadingValue( $payload->{device_id} ) )
      if ( defined( $payload->{device_id} ) );
    ::readingsBulkUpdateIfChanged( $hash, 'country',
        EncodeReadingValue( $payload->{country} ) )
      if ( defined( $payload->{country} ) );

    if ( defined( $payload->{major_ver} ) && defined( $payload->{minor_ver} ) )
    {
        ::readingsBulkUpdateIfChanged( $hash, 'firmwareVersion',
            $payload->{major_ver} . '.' . $payload->{minor_ver} );
    }

    return;
}

sub WritePowerStateReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $name        = $hash->{NAME};
    my $state       = $decode_json->{payload}{state};

    return unless ( defined($state) );

    my $prevState = ::ReadingsVal( $name, 'powerState', q{} );
    my $newState  = EncodeReadingValue($state);

    ::readingsBulkUpdateIfChanged( $hash, 'powerState', $newState );

    if ( exists( $standbyPowerStates{$newState} ) ) {
        $hash->{helper}{device}{standby} = 1;
        ::readingsBulkUpdateIfChanged( $hash, 'screen', 'off' );
        return;
    }

    $hash->{helper}{device}{standby} = 0;

    if ( $newState eq 'Screen Off' ) {
        ::readingsBulkUpdateIfChanged( $hash, 'screen', 'off' );
    }
    elsif ( $newState eq 'Active' || $newState eq 'Screen Saver' ) {
        ::readingsBulkUpdateIfChanged( $hash, 'screen', 'on' );
    }

    # Renew subscriptions and state after QuickStart+ standby -> Active wake-up
    if ( $newState eq 'Active' ) {
        if (   $prevState ne q{}
            && $prevState ne 'Active'
            && $prevState ne 'Screen Saver' )
        {
            ::Log3( $name, 3,
"LGTV_WebOS ($name) - TV woke up ($prevState -> $newState), refreshing subscriptions"
            );
            ::RemoveInternalTimer( $hash,
                \&FHEM::Devices::LGTV::LGTVWebOS::RunInitialDiscovery );
            ::InternalTimer( ::gettimeofday() + 2,
                \&FHEM::Devices::LGTV::LGTVWebOS::RunInitialDiscovery, $hash );
        }

        if (   ::AttrVal( $name, 'channelGuide', 0 ) == 1
            && ::ReadingsVal( $name, 'launchApp', 'none' ) eq 'TV'
            && ( $hash->{helper}{device}{programEndTime} // 0 ) > 0
            && time() > $hash->{helper}{device}{programEndTime} )
        {
            $hash->{helper}{device}{programEndTime} = 0;
            GetCurrentProgramInfo($hash);
        }
    }

    return;
}

sub WriteHelloReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};

    return unless ( ref($payload) eq 'HASH' );

    ::readingsBulkUpdateIfChanged( $hash, 'deviceOS',
        EncodeReadingValue( $payload->{deviceOS} ) )
      if ( defined( $payload->{deviceOS} ) );

    my $osVer = $payload->{deviceOSReleaseVersion}
      // $payload->{deviceOSVersion};
    ::readingsBulkUpdateIfChanged( $hash, 'deviceOSVersion',
        EncodeReadingValue($osVer) )
      if ( defined($osVer) );

    return;
}

sub WriteAudioReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $payload     = $decode_json->{payload};
    my $volStatus =
      ( exists( $payload->{volumeStatus} )
          && ref( $payload->{volumeStatus} ) eq 'HASH' )
      ? $payload->{volumeStatus}
      : {};

    my $muteVal;
    if ( exists( $payload->{mute} ) ) {
        $muteVal = $payload->{mute};
    }
    elsif ( exists( $payload->{muted} ) ) {
        $muteVal = $payload->{muted};
    }
    elsif ( exists( $volStatus->{muteStatus} ) ) {
        $muteVal = $volStatus->{muteStatus};
    }

    if ( defined($muteVal) ) {
        if ( IsJsonTrue($muteVal) ) {
            ::readingsBulkUpdateIfChanged( $hash, 'mute', 'on' );
        }
        elsif ( IsJsonFalse($muteVal) ) {
            ::readingsBulkUpdateIfChanged( $hash, 'mute', 'off' );
        }
    }

    my $volume =
      exists( $payload->{volume} ) ? $payload->{volume} : $volStatus->{volume};
    ::readingsBulkUpdateIfChanged( $hash, 'volume', $volume )
      if ( defined($volume) );

    my $soundOutput =
      exists( $payload->{soundOutput} )
      ? $payload->{soundOutput}
      : $volStatus->{soundOutput};
    ::readingsBulkUpdateIfChanged( $hash, 'soundOutput',
        EncodeReadingValue($soundOutput) )
      if ( defined($soundOutput) && $soundOutput ne q{} );

    return;
}

sub Write3dReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $status3D    = $decode_json->{payload}{status3D};

    if ( IsJsonFalse( $status3D->{status} ) ) {
        ::readingsBulkUpdateIfChanged( $hash, '3D', 'off' );
    }
    elsif ( IsJsonTrue( $status3D->{status} ) ) {
        ::readingsBulkUpdateIfChanged( $hash, '3D', 'on' );
    }

    ::readingsBulkUpdateIfChanged( $hash, '3DMode', $status3D->{pattern} )
      if ( defined( $status3D->{pattern} ) );

    return;
}

sub WriteAppIdReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $appId       = $decode_json->{payload}{appId};

    return if ( !defined($appId) || $appId eq q{} );

    $hash->{helper}{device}{currentAppId} = $appId;

    if (
        (
               $appId =~ /com\.webos\.app\.externalinput/x
            || $appId =~ /com\.webos\.app\.hdmi/x
        )
        && exists( $hash->{helper}{device}{inputapps}{$appId} )
        && $hash->{helper}{device}{inputapps}{$appId}
      )
    {
        ::readingsBulkUpdateIfChanged( $hash, 'input',
            $hash->{helper}{device}{inputapps}{$appId} );
        ::readingsBulkUpdateIfChanged( $hash, 'launchApp', '-' );
    }
    elsif ( exists( $openAppsPackageName{$appId} )
        && $openAppsPackageName{$appId} )
    {
        ::readingsBulkUpdateIfChanged( $hash, 'launchApp',
            $openAppsPackageName{$appId} );
        ::readingsBulkUpdateIfChanged( $hash, 'input', '-' );
    }
    elsif ( exists( $hash->{helper}{device}{appnames}{$appId} )
        && $hash->{helper}{device}{appnames}{$appId} )
    {
        ::readingsBulkUpdateIfChanged( $hash, 'launchApp',
            $hash->{helper}{device}{appnames}{$appId} );
        ::readingsBulkUpdateIfChanged( $hash, 'input', '-' );
    }
    else {
        ::readingsBulkUpdateIfChanged( $hash, 'launchApp',
            EncodeReadingValue($appId) );
        ::readingsBulkUpdateIfChanged( $hash, 'input', '-' );
    }

    return;
}

sub WriteTypeReadings {
    my $hash        = shift;
    my $decode_json = shift;
    my $req         = shift;
    my $name        = $hash->{NAME};

    my $type = $decode_json->{type} // q{};
    my $payload =
      ref( $decode_json->{payload} ) eq 'HASH'
      ? $decode_json->{payload}
      : {};
    my $response;

    if ( $type eq 'hello' ) {
        WriteHelloReadings( $hash, $decode_json );
        return 'ok';
    }

    my $isSub =
      ( $req && defined( $req->{type} ) && $req->{type} eq 'subscribe' )
      ? 1
      : 0;

    if ( $type eq 'registered' && exists( $payload->{'client-key'} ) ) {
        my $wasRegistered = $hash->{helper}{device}{registered} // 0;
        $hash->{helper}{device}{registered} = 1;
        $hash->{helper}{device}{runsetcmd}  = 0;
        delete $hash->{helper}{reconnectDelay};
        $response = 'ok';

        StoreLgKey( $hash, $payload->{'client-key'} );
        ::readingsBulkUpdateIfChanged( $hash, 'pairing', 'paired' );

        if ( !$wasRegistered ) {
            RunInitialDiscovery($hash);
        }
    }
    elsif ( $type eq 'response' ) {
        $response = WriteResponseTypeReadings( $hash, $payload, $req );
        $hash->{helper}{device}{runsetcmd}--
          if ( !$isSub && ( $hash->{helper}{device}{runsetcmd} // 0 ) > 0 );
    }
    elsif ( $type eq 'error' ) {
        my $errMsg = $decode_json->{error} // 'unknown error';
        $response = HandleErrorResponse( $hash, $errMsg, $req );

        $hash->{helper}{device}{runsetcmd}--
          if ( !$isSub && ( $hash->{helper}{device}{runsetcmd} // 0 ) > 0 );
    }

    return $response;
}

sub WriteResponseTypeReadings {
    my ( $hash, $payload, $req ) = @_;
    my $name = $hash->{NAME};

    if ( exists( $payload->{pairingType} ) ) {
        ::Log3( $name, 2,
"LGTV_WebOS ($name) - TV is waiting for pairing confirmation on screen ($payload->{pairingType})"
        );
        ::readingsBulkUpdateIfChanged( $hash, 'pairing', 'prompt' );
        return;
    }

    return unless ( exists( $payload->{returnValue} ) );

    if ( IsJsonTrue( $payload->{returnValue} ) ) {
        ::readingsBulkUpdateIfChanged( $hash, 'pairing', 'paired' );

        if ( $req && $req->{meta} && $req->{meta}{screenTarget} ) {
            ::readingsBulkUpdateIfChanged( $hash, 'screen',
                $req->{meta}{screenTarget} );
        }
        return 'ok';
    }

    return 'error';
}

sub HandleErrorResponse {
    my ( $hash, $errMsg, $req ) = @_;
    my $name = $hash->{NAME};

    # WebOS 25/26 blacklisted certificate fallback: retry with unsigned manifest
    if (   $req
        && defined( $req->{type} )
        && $req->{type} eq 'register'
        && $errMsg =~ /\A403\b/x
        && !$hash->{helper}{device}{unsignedPairing} )
    {
        ::Log3( $name, 3,
"LGTV_WebOS ($name) - Pairing rejected ($errMsg), retrying without legacy signature"
        );
        $hash->{helper}{device}{unsignedPairing} = 1;
        Pairing($hash);
        return "error - $errMsg";
    }

    my ( $handled, $fallbackResp ) =
      HandleFallbackError( $hash, $errMsg, $req );
    return $fallbackResp if ($handled);

    # Clear pending pointer queue if getPointerInputSocket failed
    if (   $req
        && defined( $req->{uri} )
        && $req->{uri} eq $lgCommands{getPointerInputSocket}->[0] )
    {
        $hash->{helper}{pointerConnecting} = 0;
        $hash->{helper}{pointerQueue}      = [];
    }

    # Remember unsupported polled endpoints to avoid repeated 404 errors
    if (   $errMsg eq '404 no such service or method'
        && $req
        && defined( $req->{uri} ) )
    {
        $hash->{helper}{device}{unsupported}{ $req->{uri} } = 1;
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - marking unsupported endpoint $req->{uri}" );
        return;
    }

    if (   $errMsg eq '401 insufficient permissions'
        || $errMsg eq '401 insufficient permissions (not registered)' )
    {
        if ( $errMsg eq '401 insufficient permissions (not registered)'
            || !$hash->{helper}{device}{registered} )
        {
            ::readingsBulkUpdateIfChanged( $hash, 'pairing', 'unpaired' );
        }
        elsif ( $req && defined( $req->{uri} ) ) {
            $hash->{helper}{device}{unsupported}{ $req->{uri} } = 1;
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - insufficient permissions for optional endpoint $req->{uri}, disabling polling"
            );
        }
    }

    return "error - $errMsg"
      if ( $errMsg ne '404 no such service or method' );

    return;
}

sub HandleFallbackError {
    my ( $hash, $errMsg, $req ) = @_;
    my $name = $hash->{NAME};

    return ( 0, undef ) unless ( $req && ref( $req->{meta} ) eq 'HASH' );

    # Generic 404 fallback (webOS 4.x screen power, settings, powerOff)
    if ( $errMsg =~ /\A404\b/x && $req->{meta}{fallbackUri} ) {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - endpoint unsupported, falling back to $req->{meta}{fallbackUri}"
        );
        $hash->{helper}{device}{legacyScreenPower} = 1
          if ( defined( $req->{meta}{screenTarget} ) );
        my %nextMeta;
        $nextMeta{screenTarget} = $req->{meta}{screenTarget}
          if ( defined( $req->{meta}{screenTarget} ) );
        CreateSendCommand(
            $hash,
            $req->{meta}{fallbackUri},
            $req->{meta}{payload},
            'request', \%nextMeta
        );
        return ( 1, undef );
    }

    # ChannelUp / ChannelDown fallback via cached channel list
    if ( defined( $req->{meta}{channelStep} ) ) {
        my $nextCh = GetNextChannel( $hash, $req->{meta}{channelStep} );
        if (   defined($nextCh)
            && defined( $nextCh->{channelId} )
            && $nextCh->{channelId} ne q{} )
        {
            ::Log3( $name, 4,
"LGTV_WebOS ($name) - channel step error ($errMsg), falling back to cached channel list"
            );
            CreateSendCommand(
                $hash,
                $lgCommands{openChannel}->[0],
                { channelId => $nextCh->{channelId} }
            );
            return ( 1, undef );
        }
    }

   # WebOS 4.x quirk: turnOnScreen succeeds even when returning POWER_ERROR_0005
    if (   $errMsg =~ /POWER_ERROR_0005/x
        && defined( $req->{meta}{screenTarget} )
        && $req->{meta}{screenTarget} eq 'on' )
    {
        ::Log3( $name, 4,
"LGTV_WebOS ($name) - ignoring known webOS 4.x quirk ($errMsg) on turnOnScreen"
        );
        ::readingsBulkUpdateIfChanged( $hash, 'screen', 'on' );
        return ( 1, 'ok' );
    }

    return ( 0, undef );
}

sub WriteCollectionReadings {
    my ( $hash, $decode_json, $payload ) = @_;

    if ( ref( $payload->{services} ) eq 'ARRAY'
        && scalar( @{ $payload->{services} } ) > 0 )
    {
        WriteServiceReadings( $hash, $decode_json );
        return;
    }

    if ( ref( $payload->{devices} ) eq 'ARRAY'
        && scalar( @{ $payload->{devices} } ) > 0 )
    {
        WriteDeviceReadings( $hash, $decode_json );
        return;
    }

    if ( ref( $payload->{programList} ) eq 'ARRAY' ) {
        WriteProgramlistReadings( $hash, $decode_json );
        return;
    }

    if (   ref( $payload->{launchPoints} ) eq 'ARRAY'
        || ref( $payload->{apps} ) eq 'ARRAY' )
    {
        WriteAppListReadings( $hash, $decode_json );
        return;
    }

    if (   ref( $payload->{channelList} ) eq 'ARRAY'
        || ref( $payload->{list} ) eq 'ARRAY'
        || ref( $payload->{channels} ) eq 'ARRAY' )
    {
        WriteChannelListReadings( $hash, $decode_json );
    }

    return;
}

sub WriteStatusReadings {
    my ( $hash, $decode_json, $payload, $req ) = @_;

    if (   exists( $payload->{mute} )
        || exists( $payload->{muted} )
        || exists( $payload->{volume} )
        || exists( $payload->{volumeStatus} )
        || exists( $payload->{soundOutput} ) )
    {
        WriteAudioReadings( $hash, $decode_json );
    }
    elsif (exists( $payload->{status3D} )
        && ref( $payload->{status3D} ) eq 'HASH'
        && exists( $payload->{status3D}{status} ) )
    {
        Write3dReadings( $hash, $decode_json );
    }
    elsif ( exists( $payload->{appId} ) ) {
        WriteAppIdReadings( $hash, $decode_json );
    }

    if ( defined( $payload->{programName} )
        && !ref( $payload->{programList} ) )
    {
        WriteCurrentProgramReadings( $hash, $decode_json );
    }

    WriteSystemInfoReadings( $hash, $decode_json );
    WriteSoftwareInfoReadings( $hash, $decode_json );

    if ( IsPowerStatePayload( $payload, $req ) ) {
        WritePowerStateReadings( $hash, $decode_json );
    }

    return;
}

sub IsPowerStatePayload {
    my ( $payload, $req ) = @_;

    return 0 unless ( defined( $payload->{state} ) );
    return 1 if ( exists( $knownPowerStates{ $payload->{state} } ) );

    return 1
      if ( $req
        && defined( $req->{uri} )
        && $req->{uri} eq $lgCommands{getPowerState}->[0] );

    return 0;
}

sub WriteReadings {
    my ( $hash, $decode_json ) = @_;

    my $name = $hash->{NAME};
    my $payload =
      ref( $decode_json->{payload} ) eq 'HASH' ? $decode_json->{payload} : {};
    my $req;
    if ( defined( $decode_json->{id} ) ) {
        $req = delete $hash->{helper}{requests}{ $decode_json->{id} };
        $req //= $hash->{helper}{subscriptions}{ $decode_json->{id} };
    }

    ::Log3( $name, 4, "LGTV_WebOS ($name) - Beginn Readings writing" );

    ::readingsBeginUpdate($hash);

    WriteCollectionReadings( $hash, $decode_json, $payload );
    WriteStatusReadings( $hash, $decode_json, $payload, $req );

    if ( defined( $payload->{socketPath} ) && $payload->{socketPath} ne q{} ) {
        OpenPointerSocket( $hash, $payload->{socketPath} );
    }

    my $response;
    if ( exists( $decode_json->{type} ) ) {
        $response = WriteTypeReadings( $hash, $decode_json, $req );
    }

    ::readingsBulkUpdateIfChanged( $hash, 'lgKey', $payload->{'client-key'} )
      if ( defined( $payload->{'client-key'} )
        && $payload->{'client-key'} ne q{} );
    ::readingsBulkUpdateIfChanged( $hash, 'lastResponse', $response )
      if ( defined($response) );

    WriteChannelReadings( $hash, $payload );

    my $powerVal = $hash->{helper}{device}{standby} ? 'off' : 'on';
    ::readingsBulkUpdateIfChanged( $hash, 'state', $powerVal );
    ::readingsBulkUpdateIfChanged( $hash, 'power', $powerVal );

    ::readingsEndUpdate( $hash, 1 );

    return;
}

sub WriteChannelReadings {
    my ( $hash, $payload ) = @_;
    my $name = $hash->{NAME};

    if ( $hash->{helper}{device}{standby}
        || ::ReadingsVal( $name, 'launchApp', 'none' ) ne 'TV' )
    {
        ClearChannelReadings($hash);
        return;
    }

    my $prevChannel = ::ReadingsVal( $name, 'channelName', q{} );
    my $newChannel;

    if ( defined( $payload->{channelId} ) ) {
        $hash->{helper}{device}{currentChannelId} = $payload->{channelId};
    }

    if ( defined( $payload->{channelNumber} ) ) {
        ::readingsBulkUpdateIfChanged( $hash, 'channel',
            EncodeReadingValue( $payload->{channelNumber} ) );
    }

    if ( defined( $payload->{channelName} ) ) {
        $newChannel = EncodeReadingValue( $payload->{channelName} );
        ::readingsBulkUpdateIfChanged( $hash, 'channelName', $newChannel );
    }

    if ( defined( $payload->{channelTypeName} ) ) {
        ::readingsBulkUpdateIfChanged( $hash, 'channelMedia',
            EncodeReadingValue( $payload->{channelTypeName} ) );
    }

    if (   defined($newChannel)
        && $newChannel ne $prevChannel
        && ::AttrVal( $name, 'channelGuide', 0 ) == 1 )
    {
        GetCurrentProgramInfo($hash);
        GetChannelProgramInfo($hash);
    }

    return;
}

sub Pairing {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - HASH handshakePayload" );

    my @basePermissions = qw(
      LAUNCH
      LAUNCH_WEBAPP
      APP_TO_APP
      CLOSE
      TEST_OPEN
      TEST_PROTECTED
      CONTROL_AUDIO
      CONTROL_DISPLAY
      CONTROL_INPUT_JOYSTICK
      CONTROL_INPUT_MEDIA_RECORDING
      CONTROL_INPUT_MEDIA_PLAYBACK
      CONTROL_INPUT_TV
      CONTROL_POWER
      CONTROL_TV_SCREEN
      CONTROL_TV_STANDBY
      CONTROL_FAVORITE_GROUP
      CONTROL_USER_INFO
      CHECK_BLUETOOTH_DEVICE
      CONTROL_BLUETOOTH
      CONTROL_TIMER_INFO
      STB_INTERNAL_CONNECTION
      CONTROL_RECORDING
      READ_RECORDING_STATE
      WRITE_RECORDING_LIST
      READ_RECORDING_LIST
      READ_RECORDING_SCHEDULE
      WRITE_RECORDING_SCHEDULE
      RECONNECT_FROM_REMOTE
      READ_APP_STATUS
      READ_CURRENT_CHANNEL
      READ_INPUT_DEVICE_LIST
      READ_NETWORK_STATE
      READ_RUNNING_APPS
      READ_TV_CHANNEL_LIST
      WRITE_NOTIFICATION_TOAST
      READ_POWER_STATE
      READ_COUNTRY_INFO
      READ_SETTINGS
      READ_STORAGE_DEVICE_LIST
    );

    my @signedPermissions = qw(
      TEST_SECURE
      CONTROL_INPUT_TEXT
      CONTROL_MOUSE_AND_KEYBOARD
      READ_INSTALLED_APPS
      READ_LGE_SDX
      READ_NOTIFICATIONS
      SEARCH
      WRITE_SETTINGS
      WRITE_NOTIFICATION_ALERT
      CONTROL_POWER
      READ_CURRENT_CHANNEL
      READ_RUNNING_APPS
      READ_UPDATE_INFO
      UPDATE_FROM_REMOTE_APP
      READ_LGE_TV_INPUT_EVENTS
      READ_TV_CURRENT_TIME
    );

    my %manifest;
    if ( $hash->{helper}{device}{unsignedPairing} ) {
        my %seen;
        my @merged =
          grep { !$seen{$_}++ } ( @basePermissions, @signedPermissions );
        %manifest = (
            manifestVersion => 1,
            appVersion      => '1.1',
            permissions     => \@merged,
        );
    }
    else {
        %manifest = (
            manifestVersion => 1,
            appVersion      => '1.1',
            signed          => {
                created           => '20161123',
                appId             => 'com.lge.test',
                vendorId          => 'com.lge',
                localizedAppNames => {
                    q{}     => 'FHEM LG Remote',
                    'de-DE' => 'FHEM LG Fernbedienung',
                },
                localizedVendorNames => {
                    q{} => 'LG Electronics',
                },
                permissions => \@signedPermissions,
                serial      => '2f930e2d2cfe083771f68e4fe7bb07',
            },
            permissions => \@basePermissions,
            signatures  => [
                {
                    signatureVersion => 1,
                    signature        =>
'eyJhbGdvcml0aG0iOiJSU0EtU0hBMjU2Iiwia2V5SWQiOiJ0ZXN0LXNpZ25pbmctY2VydCIsInNpZ25hdHVyZVZlcnNpb24iOjF9.hrVRgjCwXVvE2OOSpDZ58hR+59aFNwYDyjQgKk3auukd7pcegmE2CzPCa0bJ0ZsRAcKkCTJrWo5iDzNhMBWRyaMOv5zWSrthlf7G128qvIlpMT0YNY+n/FaOHE73uLrS/g7swl3/qH/BGFG2Hu4RlL48eb3lLKqTt2xKHdCs6Cd4RMfJPYnzgvI4BNrFUKsjkcu+WD4OO2A27Pq1n50cMchmcaXadJhGrOqH5YmHdOCj5NSHzJYrsW0HPlpuAx/ECMeIZYDh6RMqaFM2DXzdKX9NmmyqzJ3o/0lkk/N97gfVRLW5hA29yeAwaCViZNCP8iC9aO0q9fQojoa7NQnAtw==',
                }
            ],
        );
    }

    my %handshakePayload = (
        forcePairing => JsonBool(0),
        pairingType  => 'PROMPT',
        manifest     => \%manifest,
    );

    my $key = GetStoredLgKey($hash);
    $handshakePayload{'client-key'} = $key
      if ( defined($key) && $key ne q{} );

    CreateSendCommand( $hash, undef, \%handshakePayload, 'register' );
    ::Log3( $name, 4, "LGTV_WebOS ($name) - Send pairing informations" );

    return;
}

sub CreateSendCommand {
    my ( $hash, $uri, $payload, $type, $meta ) = @_;

    my $name = $hash->{NAME};

    $type = 'request' if ( !defined($type) );
    $uri  = $uri->[0] if ( ref($uri) eq 'ARRAY' );

    $hash->{helper}{reqSeq} = ( $hash->{helper}{reqSeq} // 0 ) + 1;
    my $reqId = $type . '_' . $hash->{helper}{reqSeq};

    my $command = {};
    $command->{'client-key'} = GetStoredLgKey($hash)
      if ( $type ne 'register' );
    $command->{id}      = $reqId;
    $command->{type}    = $type;
    $command->{uri}     = $uri     if ( defined($uri) && $uri ne q{} );
    $command->{payload} = $payload if ( defined($payload) );

    my $cmd;
    try {
        $cmd = encode_json($command);
    }
    catch {
        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - can't encode command to json: $_" );
    };

    return unless ( defined($cmd) );

    my $entry = {
        uri  => $uri,
        type => $type,
        time => time(),
        meta => $meta,
    };

    if ( $type eq 'subscribe' ) {
        $hash->{helper}{subscriptions}{$reqId} = $entry;
    }
    else {
        $hash->{helper}{requests}{$reqId} = $entry;
    }

    ::Log3( $name, 5, "LGTV_WebOS ($name) - Sending command: $cmd" );

    $hash->{helper}{awaitingResponseSince} = ::gettimeofday()
      unless ( $hash->{helper}{awaitingResponseSince} );

    Write( $hash, Hybi10Encode( $cmd, 'text', 1 ) );

    return;
}

sub SendPointerCommand {
    my ( $hash, $cmdStr ) = @_;
    my $name = $hash->{NAME};

    if ( !$hash->{CD} || !$hash->{helper}{device}{registered} ) {
        return 'TV is not connected or not paired';
    }

    my $pointer = $hash->{helper}{pointer};

    if ( $pointer && $pointer->{CD} && $pointer->{upgraded} ) {
        WritePointer( $hash, Hybi10Encode( $cmdStr, 'text', 1 ) );
        return;
    }

    push @{ $hash->{helper}{pointerQueue} }, $cmdStr;

    if ( !$hash->{helper}{pointerConnecting} ) {
        $hash->{helper}{pointerConnecting} = 1;
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - requesting pointer input socket" );
        CreateSendCommand( $hash, $lgCommands{getPointerInputSocket}->[0],
            undef );
    }

    return;
}

sub OpenPointerSocket {
    my ( $hash, $socketPath ) = @_;
    my $name = $hash->{NAME};

    ClosePointerSocket($hash);

    my ( $scheme, $host, $port, $path ) =
      $socketPath =~ m{\A(wss?)://([^:/]+)(?::(\d+))?(/.*)\z}xi;
    if ( !defined($scheme) ) {
        ::Log3( $name, 3,
            "LGTV_WebOS ($name) - invalid pointer socketPath: $socketPath" );
        $hash->{helper}{pointerConnecting} = 0;
        $hash->{helper}{pointerQueue}      = [];
        return;
    }

    $scheme = lc($scheme);
    $port //= ( $scheme eq 'wss' ? 3001 : 3000 );
    my $timeout = ::AttrVal( $name, 'connectTimeout', 0.1 );

    ::Log3( $name, 4,
"LGTV_WebOS ($name) - opening pointer socket $scheme://${host}:${port}${path}"
    );

    my $socket;
    if ( $scheme eq 'wss' ) {
        $socket = IO::Socket::SSL->new(
            PeerHost           => $host,
            PeerPort           => $port,
            Proto              => 'tcp',
            SSL_startHandshake => 1,
            SSL_verify_mode    => IO::Socket::SSL::SSL_VERIFY_NONE(),
            KeepAlive          => 1,
            Timeout            => $timeout,
        );
    }
    else {
        $socket = IO::Socket::INET->new(
            PeerHost  => $host,
            PeerPort  => $port,
            Proto     => 'tcp',
            KeepAlive => 1,
            Timeout   => $timeout,
        );
    }

    if ( !$socket ) {
        ::Log3( $name, 3,
"LGTV_WebOS ($name) - couldn't connect to pointer socket $socketPath"
        );
        $hash->{helper}{pointerConnecting} = 0;
        $hash->{helper}{pointerQueue}      = [];
        return;
    }

    my $wsKey       = GenerateWsKey();
    my $pointerName = $name . '_pointer';
    my $pointerHash = {
        NAME         => $pointerName,
        FD           => $socket->fileno(),
        CD           => $socket,
        PARENT       => $hash,
        wsKey        => $wsKey,
        upgraded     => 0,
        PARTIAL      => q{},
        directReadFn => \&PointerRead,
    };

    $hash->{helper}{pointer}           = $pointerHash;
    $hash->{helper}{pointerConnecting} = 0;
    $selectlist{$pointerName}          = $pointerHash;

    my $wsHandshakeCmd = q{};
    $wsHandshakeCmd .= "GET ${path} HTTP/1.1\r\n";
    $wsHandshakeCmd .= "Host: ${host}:${port}\r\n";
    $wsHandshakeCmd .= "User-Agent: FHEM\r\n";
    $wsHandshakeCmd .= "Upgrade: websocket\r\n";
    $wsHandshakeCmd .= "Connection: Upgrade\r\n";
    $wsHandshakeCmd .= "Sec-WebSocket-Version: 13\r\n";
    $wsHandshakeCmd .= "Sec-WebSocket-Key: ${wsKey}\r\n";
    $wsHandshakeCmd .= "\r\n";

    WritePointer( $hash, $wsHandshakeCmd );

    return;
}

sub ClosePointerSocket {
    my $hash = shift;
    my $name = $hash->{NAME};

    $hash->{helper}{pointerConnecting} = 0;

    my $pointer = delete $hash->{helper}{pointer};
    return unless ( defined($pointer) && ref($pointer) eq 'HASH' );

    delete $selectlist{ $pointer->{NAME} } if ( defined( $pointer->{NAME} ) );

    if ( $pointer->{CD} ) {
        try {
            close( $pointer->{CD} );
        }
        catch {
            ::Log3( $name, 4,
                "LGTV_WebOS ($name) - error closing pointer socket: $_" );
        };
    }

    ::Log3( $name, 4, "LGTV_WebOS ($name) - pointer socket closed" );

    return;
}

sub WritePointer {
    my ( $hash, $data ) = @_;
    my $name    = $hash->{NAME};
    my $pointer = $hash->{helper}{pointer};

    return unless ( $pointer && $pointer->{CD} );

    try {
        syswrite( $pointer->{CD}, $data );
    }
    catch {
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - can't write to pointer socket: $_" );
        ClosePointerSocket($hash);
    };

    return;
}

sub PointerRead {
    my $pointer = shift;
    my $hash    = $pointer->{PARENT};
    my $name    = $hash->{NAME};

    my $len;
    my $buf;
    my $readError = 0;

    try {
        $len = sysread( $pointer->{CD}, $buf, 4096 );
    }
    catch {
        $readError = 1;
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - can't read from pointer socket: $_" );
        ClosePointerSocket($hash);
    };

    return if ($readError);

    if ( !defined($len) || !$len ) {
        ClosePointerSocket($hash);
        return;
    }

    my $buffer = ( $pointer->{PARTIAL} // q{} ) . $buf;

    if ( !$pointer->{upgraded} ) {
        if ( $buffer =~ /\A(.*?\r\n\r\n)(.*)\z/xs ) {
            my ( $headerBlock, $remaining ) = ( $1, $2 );
            $pointer->{PARTIAL} = $remaining;

            my $header    = Header2Hash($headerBlock);
            my $keyAccept = $header->{'sec-websocket-accept'};
            my $expected  = ComputeWsAccept( $pointer->{wsKey} );

            if (   $headerBlock =~ m{\AHTTP/1\.1[ ]101\b}xi
                && defined($keyAccept)
                && $keyAccept eq $expected )
            {
                $pointer->{upgraded} = 1;
                ::Log3( $name, 4,
                    "LGTV_WebOS ($name) - pointer socket upgraded" );

                while ( my $queued = shift @{ $hash->{helper}{pointerQueue} } )
                {
                    WritePointer( $hash, Hybi10Encode( $queued, 'text', 1 ) );
                }
            }
            else {
                ::Log3( $name, 3,
                    "LGTV_WebOS ($name) - pointer socket handshake failed" );
                $hash->{helper}{pointerQueue} = [];
                ClosePointerSocket($hash);
            }
        }
        else {
            $pointer->{PARTIAL} = $buffer;
        }
        return;
    }

    # Handle incoming control frames on pointer socket (PING / CLOSE)
    while ( length($buffer) >= 2 ) {
        my ( $b0, $b1 ) = unpack( 'CC', $buffer );
        my $opcode     = $b0 & 0x0F;
        my $payloadLen = $b1 & 0x7F;
        my $offset     = 2;

        if ( $payloadLen == 126 ) {
            last if ( length($buffer) < 4 );
            $payloadLen = unpack( 'n', substr( $buffer, 2, 2 ) );
            $offset     = 4;
        }
        elsif ( $payloadLen == 127 ) {
            last if ( length($buffer) < 10 );
            my ( $hi, $lo ) = unpack( 'NN', substr( $buffer, 2, 8 ) );
            $payloadLen = $hi * 4_294_967_296 + $lo;
            $offset     = 10;
        }

        last if ( length($buffer) < $offset + $payloadLen );

        my $framePayload = substr( $buffer, $offset, $payloadLen );
        substr( $buffer, 0, $offset + $payloadLen, q{} );

        if ( $opcode == 0x9 ) {
            WritePointer( $hash, Hybi10Encode( $framePayload, 'pong', 1 ) );
        }
        elsif ( $opcode == 0x8 ) {
            ClosePointerSocket($hash);
            return;
        }
    }

    $pointer->{PARTIAL} = $buffer;

    return;
}

sub Hybi10Encode {
    my $payload = shift;
    my $type    = shift // 'text';
    my $masked  = shift // 1;

    $payload //= q{};
    $payload = Encode::encode_utf8($payload) if ( Encode::is_utf8($payload) );

    my %opcodes = (
        text   => 0x81,
        binary => 0x82,
        close  => 0x88,
        ping   => 0x89,
        pong   => 0x8A,
    );

    my $firstByte     = $opcodes{$type} // 0x81;
    my $maskBit       = $masked ? 0x80 : 0x00;
    my $payloadLength = length($payload);
    my $frameHead;

    if ( $payloadLength > 65535 ) {
        my $hi = int( $payloadLength / 4_294_967_296 );
        my $lo = $payloadLength % 4_294_967_296;
        return if ( $hi > 0x7FFFFFFF );
        $frameHead = pack( 'CCNN', $firstByte, $maskBit | 127, $hi, $lo );
    }
    elsif ( $payloadLength > 125 ) {
        $frameHead = pack( 'CCn', $firstByte, $maskBit | 126, $payloadLength );
    }
    else {
        $frameHead = pack( 'CC', $firstByte, $maskBit | $payloadLength );
    }

    if ($masked) {
        my @maskBytes = map { int( rand(256) ) } 1 .. 4;
        my $maskKey   = pack( 'C4', @maskBytes );
        $frameHead .= $maskKey;

        my $maskedPayload = q{};
        for my $i ( 0 .. $payloadLength - 1 ) {
            $maskedPayload .=
              substr( $payload, $i, 1 ) ^ substr( $maskKey, $i % 4, 1 );
        }
        return $frameHead . $maskedPayload;
    }

    return $frameHead . $payload;
}

sub GetAudioStatus {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetAudioStatus: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getAudioStatus}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetCurrentChannel {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetCurrentChannel );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetCurrentChannel: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getCurrentChannel}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetForegroundAppInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetForegroundAppInfo );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetForegroundAppInfo: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getForegroundAppInfo}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetExternalInputList {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetExternalInputList );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetExternalInputList: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getExternalInputList}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub Get3DStatus {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::Get3DStatus );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - Get3DStatus: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{get3DStatus}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetChannelProgramInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetChannelProgramInfo );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetChannelProgramInfo: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getChannelProgramInfo}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetCurrentProgramInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - GetCurrentProgramInfo" );
    CreateSendCommand( $hash, $lgCommands{getCurrentProgramInfo}->[0], undef )
      if ( !$hash->{helper}{device}{unsupported}
        { $lgCommands{getCurrentProgramInfo}->[0] } );

    return;
}

sub KeyValueIndex {
    my $name = shift;

    return 'LGTV_WebOS_' . $name . '_lgKey';
}

sub GetStoredLgKey {
    my $hash = shift;
    my $name = $hash->{NAME};

    my $readingKey = ::ReadingsVal( $name, 'lgKey', q{} );
    if ( defined($readingKey) && $readingKey ne q{} ) {
        return $readingKey;
    }

    if ( main->can('getKeyValue') ) {
        my ( $err, $storedKey ) = ::getKeyValue( KeyValueIndex($name) );
        if ( !defined($err) && defined($storedKey) && $storedKey ne q{} ) {
            return $storedKey;
        }
    }

    return q{};
}

sub StoreLgKey {
    my ( $hash, $key ) = @_;
    my $name = $hash->{NAME};

    return if ( !defined($key) || $key eq q{} );
    return unless ( main->can('getKeyValue') && main->can('setKeyValue') );

    my $idx = KeyValueIndex($name);
    my ( $err, $storedKey ) = ::getKeyValue($idx);
    if ( defined($err) || !defined($storedKey) || $storedKey ne $key ) {
        my $setErr = ::setKeyValue( $idx, $key );
        ::Log3( $name, 2, "LGTV_WebOS ($name) - setKeyValue error: $setErr" )
          if ( defined($setErr) );
    }

    return;
}

sub GetPowerState {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::RemoveInternalTimer( $hash,
        \&FHEM::Devices::LGTV::LGTVWebOS::GetPowerState );
    ::Log3( $name, 4,
        "LGTV_WebOS ($name) - GetPowerState: "
          . ( $hash->{helper}{device}{runsetcmd} // 0 ) );
    CreateSendCommand( $hash, $lgCommands{getPowerState}->[0], undef )
      if ( ( $hash->{helper}{device}{runsetcmd} // 0 ) == 0 );

    return;
}

sub GetSystemInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - GetSystemInfo" );
    CreateSendCommand( $hash, $lgCommands{getSystemInfo}->[0], undef );

    return;
}

sub GetSoftwareInfo {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - GetSoftwareInfo" );
    CreateSendCommand( $hash, $lgCommands{getSoftwareInfo}->[0], undef );

    return;
}

sub GetLaunchPoints {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - GetLaunchPoints" );
    CreateSendCommand( $hash, $lgCommands{getLaunchPoints}->[0], undef );

    return;
}

sub GetSoundOutput {
    my $hash = shift;
    my $name = $hash->{NAME};

    ::Log3( $name, 4, "LGTV_WebOS ($name) - GetSoundOutput" );
    CreateSendCommand( $hash, $lgCommands{getSoundOutput}->[0], undef )
      if ( !$hash->{helper}{device}{unsupported}
        { $lgCommands{getSoundOutput}->[0] } );

    return;
}

#############################################
### my little Helper

sub GenerateWsKey {
    my $raw = pack( 'C16', map { int( rand(256) ) } 1 .. 16 );

    return MIME::Base64::encode_base64( $raw, q{} );
}

sub ComputeWsAccept {
    my $wsKey = shift // q{};
    $wsKey =~ s/\A\s+|\s+\z//xg;

    return MIME::Base64::encode_base64(
        pack( 'H*', Digest::SHA::sha1_hex( $wsKey . $WS_GUID ) ), q{} );
}

sub JsonBool {
    my $val = shift;

    return $val ? JSON::PP::true() : JSON::PP::false();
}

sub IsJsonTrue {
    my $val = shift;

    return 0 if ( !defined($val) );
    return 1 if ( ref($val)  && $val );
    return 1 if ( !ref($val) && ( $val eq 'true' || $val eq '1' ) );

    return 0;
}

sub IsJsonFalse {
    my $val = shift;

    return 0 if ( !defined($val) );
    return 1 if ( ref($val) && !$val );
    return 1
      if ( !ref($val) && ( $val eq 'false' || $val eq '0' || $val eq q{} ) );

    return 0;
}

sub EncodeReadingValue {
    my $val = shift;

    return if ( !defined($val) );
    return Encode::is_utf8($val) ? Encode::encode_utf8($val) : $val;
}

sub PrunePendingRequests {
    my $hash = shift;
    my $now  = time();

    return unless ( ref( $hash->{helper}{requests} ) eq 'HASH' );

    my $expired = 0;
    for my $reqId ( keys %{ $hash->{helper}{requests} } ) {
        my $req = $hash->{helper}{requests}{$reqId};
        if ( !defined( $req->{time} ) || $now - $req->{time} > $REQUEST_TTL ) {
            delete $hash->{helper}{requests}{$reqId};
            $expired++;
        }
    }

    if ( $expired > 0 && ( $hash->{helper}{device}{runsetcmd} // 0 ) > 0 ) {
        $hash->{helper}{device}{runsetcmd} = 0;
    }

    return;
}

sub ParseMsg {
    my $hash   = shift;
    my $buffer = shift;

    my $name      = $hash->{NAME};
    my $jsonopen  = 0;
    my $jsonclose = 0;
    my $msg       = q{};
    my $tail      = q{};

    if ($buffer) {
        for my $c ( split //x, $buffer ) {
            if ( $jsonopen == $jsonclose && $jsonopen > 0 ) {
                $tail .= $c;
            }
            elsif ( ( $jsonopen == $jsonclose ) && ( $c ne '{' ) ) {
                next;
            }
            else {
                if ( $c eq '{' ) {
                    $jsonopen++;
                }
                elsif ( $c eq '}' ) {
                    $jsonclose++;
                }

                $msg .= $c;
            }
        }

        if ( $jsonopen != $jsonclose ) {
            $tail = $msg;
            $msg  = q{};
        }
    }

    ::Log3( $name, 5, "LGTV_WebOS ($name) - return msg: $msg and tail: $tail" );
    return ( $msg, $tail );
}

sub Header2Hash {
    my $string = shift;
    my %hash   = ();

    for my $line ( split( /\r?\n/x, $string ) ) {
        my ( $key, $value ) = split( /:\s*/x, $line, 2 );
        next if ( !defined($key) || !defined($value) );

        $value =~ s/\A\s+|\s+\z//xg;
        $hash{ lc($key) } = $value;
    }

    return \%hash;
}

sub FormatStartEndTime {
    my $string = shift;

    return unless ( defined($string) );

    my @timeArray = split( /,/x, $string );
    return if ( scalar(@timeArray) < 6 );

    return
"$timeArray[0]-$timeArray[1]-$timeArray[2] $timeArray[3]:$timeArray[4]:$timeArray[5]";
}

sub FormatTimeRange {
    my ( $startRaw, $endRaw ) = @_;

    my @parts;
    for my $raw ( $startRaw, $endRaw ) {
        next unless ( defined($raw) );
        my ( $hh, $mm ) =
          $raw =~ /\A\d{4},\d{1,2},\d{1,2},(\d{1,2}),(\d{1,2}),\d{1,2}\z/x;
        push @parts, sprintf( '%02d:%02d', $hh, $mm )
          if ( defined($hh) && defined($mm) );
    }

    return scalar(@parts) == 2 ? "$parts[0] - $parts[1]" : ( $parts[0] // '-' );
}

############ Presence Erkennung Begin #################
sub Presence {
    my $hash = shift;
    my $name = $hash->{NAME};

    $hash->{helper}{RUNNING_PID} = ::BlockingCall(
        'FHEM::Devices::LGTV::LGTVWebOS::PresenceRun',
        $name . '|' . $hash->{HOST},
        'FHEM::Devices::LGTV::LGTVWebOS::PresenceDone',
        5,
        'FHEM::Devices::LGTV::LGTVWebOS::PresenceAborted',
        $hash
    ) unless ( exists( $hash->{helper}{RUNNING_PID} ) );

    return;
}

sub PresenceRun {
    my $string = shift;
    my ( $name, $host ) = split( /\|/x, $string, 2 );

    if ( !defined($host) || $host !~ /\A[a-zA-Z0-9._:-]+\z/x ) {
        return "$name|Invalid host";
    }

    my $tmp;
    my $response;

    {
        no autodie qw(:io);
        if ( open( my $fh, '-|', 'ping', '-c', '3', '-w', '2', $host ) ) {
            local $/ = undef;
            $tmp = <$fh>;
            close($fh);
        }
    }

    if ( defined($tmp) && $tmp ne q{} ) {
        chomp $tmp;
        ::Log3( $name, 4,
            "LGTV_WebOS ($name) - ping command returned with output:\n$tmp" );
        $response =
          $name . '|'
          . (
            $tmp =~ /\d+[ ][Bb]ytes[ ](?:from|von)/x
              && $tmp !~ /[Uu]nreachable/x
            ? 'present'
            : 'absent'
          );
    }
    else {
        $response = "$name|absent";
    }

    ::Log3( $name, 4,
        "sub PresenceRun ($name) - Sub finish, Call PresenceDone" );

    return $response;
}

sub PresenceDone {
    my $string = shift;

    my ( $name, $response ) = split( /\|/x, $string, 2 );
    my $hash = $defs{$name};

    return unless ( defined($hash) );

    delete( $hash->{helper}{RUNNING_PID} );

    if ( exists( $hash->{helper}{DISABLED} ) || ::IsDisabled($name) ) {
        ::Log3( $name, 4,
            "sub PresenceDone ($name) - Device is disabled. Stop processing" );
        return;
    }

    ::readingsSingleUpdate( $hash, 'presence', $response, 1 );

    SocketClosePresenceAbsent( $hash, $response );

    ::Log3( $name, 4, "sub PresenceDone ($name) - presence done" );

    return;
}

sub PresenceAborted {
    my $hash = shift;
    my $name = $hash->{NAME};

    delete( $hash->{helper}{RUNNING_PID} );
    ::readingsSingleUpdate( $hash, 'presence', 'pingPresence timedout', 1 );

    ::Log3( $name, 4,
"sub PresenceAborted ($name) - The BlockingCall Process terminated unexpectedly. Timedout!"
    );

    return;
}

sub SocketClosePresenceAbsent {
    my $hash     = shift;
    my $presence = shift;

    my $name = $hash->{NAME};

    Close($hash)
      if ( $presence eq 'absent' && !::IsDisabled($name) && $hash->{CD} )
      ;   # https://forum.fhem.de/index.php/topic,66671.msg694578.html#msg694578
     # Sobald pingPresence absent meldet und der Socket noch steht soll er geschlossen werden, da sonst FHEM nach 4-6 min für 10 min blockiert

    return;
}

sub WakeUp_Udp {
    my ( $hash, $mac_addr, $host, $port ) = @_;
    my $name = $hash->{NAME};

    $port = 9 if ( !defined($port) || $port !~ /\A\d+\z/x );

    $mac_addr =~ s/[:-]//xg;
    if ( $mac_addr !~ /\A[0-9a-fA-F]{12}\z/x ) {
        ::Log3( $name, 3,
            "sub WakeUp_Udp ($name) - Invalid MAC address: $mac_addr" );
        return 1;
    }

    my $ip_addr = inet_aton($host);
    if ( !defined($ip_addr) ) {
        ::Log3( $name, 3,
            "sub WakeUp_Udp ($name) - Can't resolve broadcast host: $host" );
        return 1;
    }

    my $sock = IO::Socket::INET->new(
        Proto     => 'udp',
        Broadcast => 1,
        Timeout   => 3,
    );
    if ( !$sock ) {
        ::Log3( $name, 3,
            "sub WakeUp_Udp ($name) - Can't create WOL socket: $!" );
        return 1;
    }

    my $sock_addr = sockaddr_in( $port, $ip_addr );
    my $packet =
      pack( 'C6H*', 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, $mac_addr x 16 );

    if ( !$sock->send( $packet, 0, $sock_addr ) ) {
        ::Log3( $name, 3, "sub WakeUp_Udp ($name) - send failed: $!" );
    }
    {
        no autodie qw(:io);
        $sock->close();
    }

    return 1;
}

####### Presence Erkennung Ende ############

1;

__END__
