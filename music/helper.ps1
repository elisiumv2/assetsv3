param([string]$Key, [int]$Port = 47823, [switch]$Muted)

if ($Key -cnotmatch '^[0-9a-f]{32}\z') { Write-Host '  That key is not right. Copy the command from the music page again.' -ForegroundColor Red; Start-Sleep 5; return }

$ErrorActionPreference = 'Stop'
$Version = 3
$Base = "http://127.0.0.1:$Port/"
$Page = @'
<!doctype html>
<html><head><meta charset="utf-8"><title>elisium music</title>
<style>
html,body{margin:0;height:100%;background:#0c0c0c;color:#fff;font:13px Consolas,monospace;overflow:hidden}
iframe{width:100%;height:100%;border:0}p{padding:14px;margin:0}
</style></head><body><p>Pick a song in the game. You can minimize this window, but don't close it.</p>
<script src="https://w.soundcloud.com/player/api.js"></script>
<script>
const now = { id: "", state: "idle", position: 0, duration: 0, error: "" };
let cloud = null, volume = 50;
function load(url, level) {
	const frame = document.createElement("iframe"); frame.allow = "autoplay"; volume = level; cloud = null;
	frame.src = "https://w.soundcloud.com/player/?visual=true&auto_play=true&hide_related=true&show_comments=false&url=" + encodeURIComponent(url);
	Object.assign(now, { id: url, state: "loading", position: 0, duration: 0, error: "" });
	document.body.replaceChildren(frame);
	if (!window.SC) { now.state = "error"; now.error = "SoundCloud did not load."; return; }
	const widget = SC.Widget(frame), E = SC.Widget.Events, on = (name, call) => widget.bind(name, (e) => { if (now.id === url) call(e); });
	on(E.READY, () => { cloud = widget; widget.setVolume(volume); widget.getDuration((d) => { now.duration = d / 1000; }); widget.play(); });
	on(E.PLAY, () => { now.state = "playing"; }); on(E.PAUSE, () => { if (now.state !== "ended") now.state = "paused"; });
	on(E.FINISH, () => { now.state = "ended"; }); on(E.ERROR, () => { now.state = "error"; now.error = "SoundCloud can't play this song."; });
	on(E.PLAY_PROGRESS, (e) => { now.position = e.currentPosition / 1000; });
}
function control(action, value) {
	if (!cloud) return;
	if (action === "volume") { volume = value; cloud.setVolume(value); } else if (action === "pause") cloud.pause(); else if (action === "resume") cloud.play();
	else if (action === "seek") { now.position = value; now.state = "playing"; cloud.seekTo(value * 1000); }
}
</script></body></html>
'@

$Tube = @'
(() => {
	const wanted = "SONG", player = document.getElementById("movie_player"), answer = (state, error) => ({ id: wanted, state, position: 0, duration: 0, error: error || "" });
	if (window.elisiumGone) return answer("loading");
	if (location.host.startsWith("consent.") || document.querySelector("ytd-consent-bump-v2-lightbox")) return answer("consent");
	if (!player || !player.getPlayerState) return answer("loading");
	const problem = document.querySelector(".ytp-error-content-wrap-reason");
	if (problem && problem.offsetParent) return answer("error", problem.textContent.trim().slice(0, 140) || "YouTube can't play this song.");
	if (player.classList.contains("ad-showing")) {
		const button = document.querySelector(".ytp-skip-ad-button"), box = button && button.offsetParent && button.getBoundingClientRect(), result = answer("ad");
		if (box && box.width) { result.skip = true; result.x = box.x + box.width / 2; result.y = box.y + box.height / 2; }
		return result;
	}
	const data = player.getVideoData ? player.getVideoData() : null, state = player.getPlayerState(), now = data && data.video_id;
	if (now && state === 1 && !window.elisiumSong && location.host === "music.youtube.com") window.elisiumSong = now;
	if (now && now !== (window.elisiumSong || wanted)) {
		if (!window.elisiumSong) return answer("loading");
		player.pauseVideo(); return answer("ended");
	}
	if (state === 0) return answer("ended");
	if (state === 5) player.playVideo();
	if (state === 1) window.elisiumSong = now || wanted;
	const result = answer({ 1: "playing", 2: "paused" }[state] || "loading");
	result.signed = !!(window.ytcfg && ytcfg.get && ytcfg.get("LOGGED_IN"));
	result.position = player.getCurrentTime() || 0; result.duration = player.getDuration() || 0;
	return result;
})()
'@

$Guard = @'
(() => {
	window.elisiumBeat = Date.now();
	if (window.elisiumGuard) return;
	window.elisiumGuard = setInterval(() => {
		if (Date.now() - window.elisiumBeat < 12000) return;
		clearInterval(window.elisiumGuard); window.elisiumGuard = null;
		const player = document.getElementById("movie_player");
		if (player && player.pauseVideo) player.pauseVideo(); else if (typeof control === "function") control("pause");
		window.close();
		setTimeout(() => location.replace("about:blank"), 500);
	}, 2000);
})()
'@

$State = @{
	Player = @{ kind = ''; id = ''; state = 'idle'; position = 0; duration = 0; error = '' }
	Media = @{ app = ''; title = ''; artist = ''; album = ''; state = 'idle'; position = 0; duration = 0; art = '' }
	Volume = 50; Leveled = $false; Art = $null; Sessions = $null; Linked = $false; Socket = $null; Next = $null; Left = $false; Beat = [datetime]::MinValue; Message = 0
	GameSeen = Get-Date; MediaRead = [datetime]::MinValue; MediaApp = ''; Signing = ''
}
$Tubes = @{ youtube = 'www.youtube.com'; ytmusic = 'music.youtube.com' }
$Folder = "$env:LOCALAPPDATA\ElisiumMusic"
$Chrome = @("$env:ProgramFiles\Google\Chrome\Application\chrome.exe", "${env:ProgramFiles(x86)}\Google\Chrome\Application\chrome.exe", "$env:LOCALAPPDATA\Google\Chrome\Application\chrome.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
$Browser = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe", $Chrome) | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
$HasSpotify = (Test-Path 'Registry::HKEY_CLASSES_ROOT\spotify\shell\open\command') -or (Test-Path 'HKCU:\Software\Classes\Local Settings\Software\Microsoft\Windows\CurrentVersion\AppModel\Repository\Packages\SpotifyAB.SpotifyMusic_*')
$SignIn = @{
	youtube = 'https://accounts.google.com/ServiceLogin?service=youtube&continue=https%3A%2F%2Fwww.youtube.com%2F'
	soundcloud = 'https://soundcloud.com/signin'
	spotify = 'https://accounts.spotify.com/login?continue=https%3A%2F%2Fopen.spotify.com%2F'
}

function Wait-Result($Operation, $Type) {
	$Task = $AsTask.MakeGenericMethod($Type).Invoke($null, @($Operation))
	if (-not $Task.Wait(1500)) { throw 'Windows media controls did not answer.' }
	$Task.Result
}

try {
	Add-Type -AssemblyName System.Runtime.WindowsRuntime
	$AsTask = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
	$null = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
	$null = [Windows.Storage.Streams.DataReader, Windows.Storage.Streams, ContentType = WindowsRuntime]
	$State.Sessions = Wait-Result ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager]::RequestAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager])
} catch { Write-Host '  Spotify control is not available on this Windows version, everything else works.' -ForegroundColor Yellow }

function Get-Session {
	if (-not $State.Sessions) { return $null }
	$All = @($State.Sessions.GetSessions())
	if ($State.MediaApp -eq 'google') { return $All | Where-Object { $_.SourceAppUserModelId -match 'chrome' } | Sort-Object { $_.GetPlaybackInfo().PlaybackStatus -ne 'Playing' } | Select-Object -First 1 }
	$Found = $All | Where-Object { $_.SourceAppUserModelId -match 'spotify' } | Select-Object -First 1
	if (-not $Found -and $State.Player.kind -eq 'web') {
		$Name = if ($Browser -eq $Chrome) { 'chrome' } else { 'edge' }
		return $All | Where-Object { $_.SourceAppUserModelId -match $Name } | Sort-Object { $_.SourceAppUserModelId -notmatch 'UserData' } | Select-Object -First 1
	}
	if (-not $Found) { $Found = $All | Where-Object { $_.SourceAppUserModelId -notmatch 'msedge|chrome|firefox|opera|brave' } | Select-Object -First 1 }
	$Found
}

function Update-Media {
	if (((Get-Date) - $State.MediaRead).TotalMilliseconds -lt 700) { return }
	$State.MediaRead = Get-Date
	$Session = Get-Session
	if (-not $Session) { $State.Media = @{ app = ''; title = ''; artist = ''; album = ''; state = 'idle'; position = 0; duration = 0; art = '' }; return }
	$Info = Wait-Result ($Session.TryGetMediaPropertiesAsync()) ([Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties])
	$Line = $Session.GetTimelineProperties()
	$Playing = $Session.GetPlaybackInfo().PlaybackStatus -eq 'Playing'
	$Position = $Line.Position.TotalSeconds
	if ($Playing -and $Line.LastUpdatedTime.Year -gt 2000) { $Position += ([DateTimeOffset]::UtcNow - $Line.LastUpdatedTime).TotalSeconds }
	$Length = $Line.EndTime.TotalSeconds
	if ($Length -gt 0) { $Position = [Math]::Min($Position, $Length) }
	$Name = "$($Info.Title)|$($Info.Artist)"
	if ($State.Media.name -ne $Name -or -not $State.Media.art) {
		$State.Art = $null
		if ($Info.Thumbnail) {
			try {
				$Stream = Wait-Result ($Info.Thumbnail.OpenReadAsync()) ([Windows.Storage.Streams.IRandomAccessStreamWithContentType])
				if ($Stream.Size -gt 0 -and $Stream.Size -lt 4MB) {
					$Reader = New-Object Windows.Storage.Streams.DataReader($Stream.GetInputStreamAt(0))
					$null = Wait-Result ($Reader.LoadAsync([uint32]$Stream.Size)) ([uint32])
					$Bytes = New-Object byte[] ([int]$Stream.Size)
					$Reader.ReadBytes($Bytes)
					$State.Art = $Bytes
				}
			} catch { }
		}
	}
	$Hash = ''
	if ($State.Art) { $Hash = [BitConverter]::ToString([Security.Cryptography.MD5]::Create().ComputeHash($State.Art)).Replace('-', '').ToLower() }
	$State.Media = @{ name = $Name; app = $Session.SourceAppUserModelId; title = $Info.Title; artist = $Info.Artist; album = $Info.AlbumTitle; state = $(if ($Playing) { 'playing' } else { 'paused' }); position = $Position; duration = $Length; art = $Hash }
}

function Close-Socket {
	if ($State.Socket) { $State.Socket.Dispose(); $State.Socket = $null }
}

function Send-Browser($Method, $Params) {
	$State.Message++
	$Limit = New-Object Threading.CancellationTokenSource(4000)
	try {
		$Bytes = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject @{ id = $State.Message; method = $Method; params = $Params } -Compress -Depth 4))
		$State.Socket.SendAsync((New-Object ArraySegment[byte] (, $Bytes)), 'Text', $true, $Limit.Token).GetAwaiter().GetResult()
		$Buffer = New-Object ArraySegment[byte] (, (New-Object byte[] 32768))
		while ($true) {
			$Text = New-Object IO.MemoryStream
			do {
				$Part = $State.Socket.ReceiveAsync($Buffer, $Limit.Token).GetAwaiter().GetResult()
				if ($Part.MessageType -eq 'Close') { throw 'closed' }
				$Text.Write($Buffer.Array, 0, $Part.Count)
			} until ($Part.EndOfMessage)
			$Answer = ConvertFrom-Json ([Text.Encoding]::UTF8.GetString($Text.ToArray()))
			if ($Answer.id -eq $State.Message) { return $Answer.result }
		}
	} catch { Close-Socket; throw 'The player window was closed.' } finally { $Limit.Dispose() }
}

function Invoke-Script($Code) {
	(Send-Browser 'Runtime.evaluate' @{ expression = $Code; returnByValue = $true }).result.value
}

function Send-Beat {
	if (-not $State.Socket -or -not $State.Player.kind -or ((Get-Date) - $State.Beat).TotalSeconds -lt 3) { return }
	$State.Beat = Get-Date
	try {
		$null = Invoke-Script $Guard
		$Gone = ((Get-Date) - $State.GameSeen).TotalSeconds -gt 60
		if ($Gone -and -not $State.Left) { Invoke-Control @{ action = 'pause' }; Write-Host '  the game was closed, music paused' -ForegroundColor Gray }
		$State.Left = $Gone
	} catch { }
}

function Open-Address($Url) {
	$null = Invoke-Script "window.elisiumGone = true; location.href = '$Url'; true"
}

function Connect-Window {
	$File = "$Folder\DevToolsActivePort"
	if (-not (Test-Path $File)) { return $false }
	try {
		$DebugPort = [int](Get-Content $File -TotalCount 1)
		$Tab = @(Invoke-RestMethod "http://127.0.0.1:$DebugPort/json/list" -TimeoutSec 1) | ForEach-Object { $_ } | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
		if (-not $Tab) { return $false }
		$Socket = New-Object Net.WebSockets.ClientWebSocket
		$Socket.ConnectAsync([uri]$Tab.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
		$State.Socket = $Socket
		return $true
	} catch { return $false }
}

function Close-Player {
	if (-not $State.Socket) { $null = Connect-Window }
	if ($State.Socket) { try { $null = Send-Browser 'Browser.close' @{ } } catch { } }
	Close-Socket
	$State.Player = @{ kind = ''; id = ''; state = 'idle'; position = 0; duration = 0; error = '' }
	for ($Try = 0; $Try -lt 30 -and (Test-Path "$Folder\lockfile"); $Try++) { Start-Sleep -Milliseconds 200 }
}

function Update-SignIn {
	if ($State.Signing -and ((Get-Date) - $State.Signed).TotalSeconds -gt 4 -and -not (Test-Path "$Folder\lockfile")) {
		Write-Host "  the $($State.Signing) sign-in window was closed" -ForegroundColor Gray
		$State.Signing = ''
	}
}

function Open-SignIn($Service) {
	if (-not $SignIn.ContainsKey($Service)) { throw 'Unknown service.' }
	if ($Service -eq 'spotify' -and $HasSpotify) { throw 'You have the Spotify app, so sign in there.' }
	if (-not $Browser) { throw 'Install Microsoft Edge or Google Chrome first.' }
	Update-SignIn
	if (-not $State.Signing) { Close-Player }
	Remove-Item "$Folder\DevToolsActivePort" -ErrorAction SilentlyContinue
	Start-Process $Browser -ArgumentList "--user-data-dir=`"$Folder`"", '--new-window', '--window-size=1000,760', '--no-first-run', '--no-default-browser-check', "`"$($SignIn[$Service])`""
	$State.Signing = $Service
	$State.Signed = Get-Date
	Write-Host "  sign in to $Service in the new window, then close it" -ForegroundColor Cyan
}

function Open-Spotify($Uri) {
	if ($HasSpotify) { Start-Process $Uri; return 'app' }
	$null = Open-Player
	$Kind, $Rest = $Uri.Substring(8) -split ':', 2
	Open-Address "https://open.spotify.com/$Kind/$Rest"
	$State.Player = @{ kind = 'web'; id = $Uri; state = 'idle'; position = 0; duration = 0; error = '' }
	return 'web'
}

function Open-Google($Id) {
	if (-not $Chrome) { throw 'Install Google Chrome first.' }
	$State.MediaApp = 'google'
	$Session = Get-Session
	if ($Session) { try { $null = Wait-Result ($Session.TryPauseAsync()) ([bool]) } catch { } }
	Start-Process $Chrome -ArgumentList "https://music.youtube.com/watch?v=$Id"
}

function Open-Player {
	Update-SignIn
	if ($State.Signing) { throw 'Close the sign-in window first, then press play again.' }
	if ($State.Socket -and $State.Socket.State -eq 'Open') { return }
	Close-Socket
	if (Connect-Window) { return }
	if (-not $Browser) { throw 'Install Microsoft Edge or Google Chrome first.' }
	Remove-Item "$Folder\DevToolsActivePort" -ErrorAction SilentlyContinue
	$Options = @("--app=${Base}player?k=$Key", "--user-data-dir=`"$Folder`"", '--remote-debugging-port=0', '--window-size=480,400', '--autoplay-policy=no-user-gesture-required', '--no-first-run', '--no-default-browser-check', '--disable-background-timer-throttling', '--disable-renderer-backgrounding', '--disable-backgrounding-occluded-windows')
	if ($Muted) { $Options += '--mute-audio' }
	Start-Process $Browser -ArgumentList $Options
	for ($Try = 0; $Try -lt 40; $Try++) {
		Step-Server 250 $true
		if (Connect-Window) { Wait-Page; return }
	}
	throw 'The player window did not open.'
}

function Send-Answer($Context, $Code, $Value, $Type = 'application/json; charset=utf-8') {
	$Answer = $Context.Response
	$Bytes = if ($Value -is [byte[]]) { $Value } elseif ($Value -is [string]) { [Text.Encoding]::UTF8.GetBytes($Value) } else { [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json -InputObject $Value -Compress -Depth 5)) }
	$Answer.StatusCode = $Code
	$Answer.ContentType = $Type
	$Answer.Headers['Cache-Control'] = 'no-store'
	$Answer.Headers['X-Content-Type-Options'] = 'nosniff'
	$Answer.ContentLength64 = $Bytes.Length
	$Answer.OutputStream.Write($Bytes, 0, $Bytes.Length)
	$Answer.Close()
}

function Read-Body($Request) {
	if ($Request.ContentLength64 -lt 0 -or $Request.ContentLength64 -gt 8192) { throw 'The request is too big.' }
	$Reader = New-Object IO.StreamReader($Request.InputStream, [Text.Encoding]::UTF8)
	ConvertFrom-Json $Reader.ReadToEnd()
}

function Update-Player {
	if (-not $State.Player.kind -or $State.Player.kind -eq 'web' -or $State.Player.state -in 'ended', 'error') { return }
	$Now = $null
	try {
		if ($Tubes[$State.Player.kind]) { $Now = Invoke-Script $Tube.Replace('SONG', $State.Player.id) } else { $Now = Invoke-Script 'typeof now === "object" ? now : null' }
	} catch { $State.Player.state = 'error'; $State.Player.error = [string]$_.Exception.Message; return }
	if (-not $Now -or $Now.id -cne $State.Player.id) { return }
	if ($Now.state -eq 'playing' -and -not $State.Leveled) { $State.Leveled = $true; Set-Level }
	$State.Player.skip = $Now.skip -eq $true
	if ($Now.PSObject.Properties['signed']) { $State.Player.signed = $Now.signed }
	foreach ($Name in 'state', 'position', 'duration', 'error') { $State.Player[$Name] = $Now.$Name }
}

function Set-Level {
	if ($Tubes[$State.Player.kind]) { $null = Invoke-Script "(() => { const p = document.getElementById('movie_player'); if (p && p.setVolume) { p.unMute(); p.setVolume($($State.Volume)); } })()" }
	elseif ($State.Player.kind) { $null = Invoke-Script "typeof control === 'function' && control('volume', $($State.Volume))" }
}

function Wait-Page {
	for ($Try = 0; $Try -lt 24; $Try++) {
		Step-Server 250 $true
		if (Invoke-Script '!window.elisiumGone && typeof load === "function" && document.readyState === "complete"') { return }
	}
	throw 'The player window did not load.'
}

function Get-State {
	Update-SignIn
	@{ version = $Version; player = $State.Player; media = $State.Media; volume = $State.Volume; signing = $State.Signing; spotify = $HasSpotify; google = [bool]$Chrome }
}

function Start-Song($Kind, $Id) {
	Open-Player
	if ($Tubes[$Kind]) { Open-Address "https://$($Tubes[$Kind])/watch?v=$Id" }
	else {
		if (-not (Invoke-Script '!window.elisiumGone && typeof load === "function"')) {
			Open-Address "${Base}player?k=$Key"
			Wait-Page
		}
		$null = Invoke-Script "load('$Id', $($State.Volume))"
	}
}

function Invoke-Play($Order) {
	$Kind = [string]$Order.kind; $Id = [string]$Order.id
	$Fine = switch ($Kind) { { $Tubes[$_] } { $Id -cmatch '^[\w\-]{11}\z' } 'soundcloud' { $Id -match '^https://soundcloud\.com/[\w\-]+/(sets/)?[\w\-]+\z' } default { $false } }
	if (-not $Fine) { throw 'That song link is not valid.' }
	$State.Leveled = $false
	$State.Player = @{ kind = $Kind; id = $Id; state = 'loading'; position = 0; duration = 0; error = '' }
	try { Start-Song $Kind $Id } catch { $State.Player.state = 'error'; $State.Player.error = [string]$_.Exception.Message; throw }
	$Title = ([string]$Order.title -replace '[\x00-\x1f]', ' ').Trim()
	if ($Title.Length -gt 120) { $Title = $Title.Substring(0, 120) }
	Write-Host "  playing: $Title" -ForegroundColor Gray
}

function Invoke-Control($Order) {
	$Action = [string]$Order.action
	if ($Action -notin 'pause', 'resume', 'next', 'previous', 'seek', 'volume', 'stop', 'skip') { throw 'Unknown button.' }
	$Value = [double]0
	if ($Action -in 'seek', 'volume') { $Value = [Math]::Max(0, [Math]::Min([double]$Order.value, 86400)) }
	if ($Action -eq 'volume') { $State.Volume = [int][Math]::Min($Value, 100) }
	if ($Action -eq 'skip' -and $Order.target -eq 'media') { return }
	if ($Order.target -ne 'media') {
		if (-not $State.Player.kind -or -not $State.Socket) { return }
		if ($Action -eq 'volume') { Set-Level; return }
		if ($Action -eq 'stop') { Open-Address "${Base}player?k=$Key"; $State.Player = @{ kind = ''; id = ''; state = 'idle'; position = 0; duration = 0; error = '' }; return }
		if ($Action -eq 'skip') {
			if (-not $Tubes[$State.Player.kind]) { return }
			$Now = Invoke-Script $Tube.Replace('SONG', $State.Player.id)
			if (-not $Now.skip) { throw 'This ad can not be skipped yet.' }
			foreach ($Type in 'mousePressed', 'mouseReleased') { $null = Send-Browser 'Input.dispatchMouseEvent' @{ type = $Type; x = $Now.x; y = $Now.y; button = 'left'; clickCount = 1 } }
			return
		}
		$Seconds = $Value.ToString([Globalization.CultureInfo]::InvariantCulture)
		$Call = @{ pause = 'pauseVideo()'; resume = 'playVideo()'; seek = "seekTo($Seconds, true)" }[$Action]
		if (-not $Call) { return }
		if ($Tubes[$State.Player.kind]) { $null = Invoke-Script "(() => { const p = document.getElementById('movie_player'); if (p && p.pauseVideo) p.$Call; })()" }
		else { $null = Invoke-Script "typeof control === 'function' && control('$Action', $Seconds)" }
		return
	}
	$Session = Get-Session
	if (-not $Session) { throw $(if ($State.MediaApp -eq 'google') { 'Start a song in Google Chrome first.' } else { 'Open Spotify and start a song first.' }) }
	$Operation = switch ($Action) {
		'pause' { $Session.TryPauseAsync() } 'resume' { $Session.TryPlayAsync() } 'stop' { $Session.TryPauseAsync() } 'next' { $Session.TrySkipNextAsync() } 'previous' { $Session.TrySkipPreviousAsync() }
		'seek' { $Session.TryChangePlaybackPositionAsync([long]($Value * 1e7)) }
	}
	if ($Operation) { $null = Wait-Result $Operation ([bool]) }
	$State.MediaRead = [datetime]::MinValue
}

function Invoke-Request($Context, $Busy) {
	$Request = $Context.Request
	$Path = $Request.Url.AbsolutePath
	if ($Request.UserHostName -ne "127.0.0.1:$Port") { Send-Answer $Context 403 @{ error = 'Wrong address.' }; return }
	$Given = $Request.Headers['X-Elisium-Key']
	if ($Path -eq '/player') { $Given = $Request.QueryString['k'] }
	if ($Given -cne $Key) { Send-Answer $Context 401 @{ error = 'Copy the command from the menu again.' }; return }
	if ($Path -eq '/player') { Send-Answer $Context 200 $Page 'text/html; charset=utf-8'; return }
	$State.GameSeen = Get-Date
	if ($Busy) {
		if ($Path -eq '/state') { Send-Answer $Context 200 (Get-State) } else { Send-Answer $Context 409 @{ error = 'Still opening the player window.' } }
		return
	}
	if (-not $State.Linked) { $State.Linked = $true; Write-Host '  connected to the game' -ForegroundColor Green }
	switch ("$($Request.HttpMethod) $Path") {
		'GET /state' {
			$App = $Request.QueryString['media']
			if ($App -in 'spotify', 'google') {
				if ($State.MediaApp -ne $App) { $State.MediaApp = $App; $State.MediaRead = [datetime]::MinValue }
				try { Update-Media } catch { }
			}
			Update-Player
			Send-Answer $Context 200 (Get-State)
		}
		'GET /art' { if ($State.Art) { Send-Answer $Context 200 ([byte[]]$State.Art) 'application/octet-stream' } else { Send-Answer $Context 404 @{ error = 'No cover.' } } }
		'POST /play' { Invoke-Play (Read-Body $Request); Send-Answer $Context 200 (Get-State) }
		'POST /control' { Invoke-Control (Read-Body $Request); Send-Answer $Context 200 (Get-State) }
		'POST /open' {
			$Order = Read-Body $Request
			$Uri = [string]$Order.uri
			$Opened = 'google'
			if ($Order.app -eq 'google') {
				if ($Uri -cnotmatch '^[\w\-]{11}\z') { throw 'That song link is not valid.' }
				Open-Google $Uri
			} else {
				if ($Uri -cnotmatch '^spotify:(track|album|playlist|artist):[A-Za-z0-9]{22}\z' -and $Uri -cnotmatch '^spotify:search:[A-Za-z0-9%._~\-]{1,300}\z') { throw 'That Spotify link is not valid.' }
				$Opened = Open-Spotify $Uri
			}
			Send-Answer $Context 200 @{ opened = $Opened }
		}
		'POST /signin' { Open-SignIn ([string](Read-Body $Request).service); Send-Answer $Context 200 (Get-State) }
		default { Send-Answer $Context 404 @{ error = 'Unknown request.' } }
	}
}

function Step-Server($Time, $Busy) {
	if (-not $State.Next) { $State.Next = $Server.GetContextAsync() }
	if (-not $State.Next.AsyncWaitHandle.WaitOne($Time)) { return }
	$Context = $State.Next.Result
	$State.Next = $null
	try { Invoke-Request $Context $Busy } catch {
		$Text = [string]$_.Exception.Message
		try { Send-Answer $Context 400 @{ error = $Text } } catch { }
	}
}

$Server = New-Object System.Net.HttpListener
$Server.Prefixes.Add($Base)
try { $Server.Start() } catch { Write-Host '  The music connector is already open in another window. Close that one first.' -ForegroundColor Red; Start-Sleep 5; return }
$Host.UI.RawUI.WindowTitle = 'elisium music'
Write-Host ''
Write-Host '  elisium music connector' -ForegroundColor Cyan
Write-Host '  Keep this window open while you play. Close it to stop.' -ForegroundColor Gray
Write-Host '  waiting for the game...' -ForegroundColor Gray

try {
	while (((Get-Date) - $State.GameSeen).TotalMinutes -lt 20) { Step-Server 500 $false; Send-Beat }
	Write-Host '  The game was closed for 20 minutes, so the connector stopped.' -ForegroundColor Gray
} finally {
	try { if ($State.Socket) { $null = Send-Browser 'Browser.close' @{ } } } catch { }
	$Server.Close()
}
