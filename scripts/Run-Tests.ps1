<#
Runs every check in tests/ and exits with 1 if any of them fails.
  powershell -File scripts/Run-Tests.ps1              all of them, about 7 minutes
  powershell -File scripts/Run-Tests.ps1 -Only party  only those with "party" in the name
Logs go to a new folder in %TEMP%\bul-tests.
#>
[CmdletBinding()]
param(
    [string] $Only = '',
    [string] $Godot = "$HOME\Desktop\Godot_v4.7.2-stable_win64.exe",
    [int] $TimeoutSeconds = 420
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$logs = Join-Path $env:TEMP "bul-tests\$PID"  # its own folder, so two runs at once do not collide
New-Item -ItemType Directory -Path $logs -Force | Out-Null

# Name, what goes after "--", and extra Godot options. movement_feel, interaction_feel, hiding_items, item_glow without a level, karakundzula_ride, karakundzula_village, book_of_legends and
# the lady_phone tests need a real window, because they capture the mouse; leave the mouse alone while it is open. building_fronts needs one
# to see where the wall notices hang.
$tests = @(
    @('movement_feel', '', '--windowed --resolution 320x180 --fixed-fps 60'), @('interaction_feel', '', '--windowed --resolution 320x180 --fixed-fps 60'), @('body_weight', '', '--fixed-fps 60'),     @('campaign_saves'), @('phase_regressions'), @('forest_trees'), @('hanged_body'), @('hands_one_item'),
    @('held_quest_items'), @('supplies', 'baba_roga'), @('supplies', 'drekavac'), @('supplies', 'dancing_lady'), @('supplies', 'karakundzula'), @('item_glow', '', '--windowed --resolution 640x360'), @('item_glow', 'baba'), @('item_glow', 'drekavac'), @('item_glow', 'karakundzula'), @('item_glow', 'lady'), @('house_props'), @('house_outside'), @('house_inside'), @('hiding_items', '', '--windowed --resolution 640x360'), @('ending_controller_subtitles'),
    @('book_of_legends', '', '--windowed --resolution 640x360'),
    @('lady_phone_video', '', '--windowed --resolution 640x360'),
    @('lady_phone_clips', '', '--windowed --resolution 640x360'),
    @('building_fronts', '', '--windowed --resolution 640x360'),
    @('karakundzula_table', ''), @('karakundzula_snow', '', '--windowed --resolution 320x180'), @('karakundzula_floating', '', '--windowed --resolution 320x180'), @('karakundzula_graveyard'), @('karakundzula_village', '', '--windowed --resolution 640x360'),
    @('town_sidewalks'), @('plot_ground'), @('building_interiors'), @('landmark_buildings', '', '--fixed-fps 60'), @('gramophone_clues'), @('gramophone_rooms'), @('patient_list', '', '--fixed-fps 60'), @('street_lamps', '', '--fixed-fps 60'),
    @('baba_roga_bedroom_stairs'), @('baba_roga_stuck', '', '--fixed-fps 60'), @('baba_roga_pot_death'),
    @('gameplay_smoke', '', '--fixed-fps 60'),
    @('level_fairness', 'baba'), @('level_fairness', 'lady'),
    @('lady_stages', '', '--fixed-fps 60'),
    @('enemy_walks', 'baba', '--fixed-fps 60'), @('enemy_walks', 'lady', '--fixed-fps 60'),
    @('phone_call_monsters', 'baba', '--fixed-fps 60'), @('phone_call_monsters', 'lady', '--fixed-fps 60'),
    @('phone_call_monsters', 'drekavac', '--fixed-fps 60'),
    @('karakundzula_level', '', '--windowed --resolution 640x360 --fixed-fps 60'), @('karakundzula_ending', '', '--fixed-fps 60'), @('karakundzula_ride', '', '--windowed --resolution 640x360 --fixed-fps 60'), @('karakundzula_burial', '', '--windowed --resolution 640x360 --fixed-fps 60'),
    @('party_steam'), @('party_smoke'), @('party_tasks'), @('party_last_dance'), @('party_patient_list', '', '--fixed-fps 60'),
    @('party_hiding', 'baba'), @('party_hiding', 'lady'),
    @('party_monsters', 'relay'), @('party_monsters', 'drekavac'), @('party_monsters', 'lady'), @('party_monsters', 'karakundzula'),
    @('party_two_games', 'pair'), @('party_pot_death', 'pair'), @('party_karakundzula', 'pair'), @('party_buried', 'pair')
)

function Start-Game([string] $name, [string] $argument, [string] $options, [string] $log) {
    # baba_roga_pot_death is a scene, the rest are scripts.
    $what = if (Test-Path "$repo\tests\$name.tscn") { "res://tests/$name.tscn" } else { "--script res://tests/$name.gd" }
    if ($options -notlike '*--windowed*') { $options = "--headless $options" }
    $process = Start-Process -FilePath $Godot -PassThru -WindowStyle Hidden `
        -ArgumentList "--path `"$repo`" $options $what -- $argument" `
        -RedirectStandardOutput $log -RedirectStandardError "$log.errors"
    $null = $process.Handle  # without this Windows PowerShell forgets the exit code
    $process
}

$port = Get-Random -Minimum 24900 -Maximum 29900  # so two runs at once do not share a port
$failed = @()
foreach ($test in $tests) {
    $name, $argument, $options = $test
    $title = "$name $argument".Trim()
    if ($title -notlike "*$Only*") { continue }
    Write-Host -NoNewline "$title ... "
    $log = Join-Path $logs ($title -replace ' ', '_')
    $started = Get-Date
    if ($argument -eq 'pair') {
        $port++
        $games = @(foreach ($side in 'host', 'guest') {
            Start-Game $name "$side `"$logs`" $port" $options "${log}_$side.log"
        })
    } else {
        $games = @(Start-Game $name $argument $options "$log.log")
    }
    $problem = ''
    foreach ($game in $games) {
        $left = [Math]::Max(0, $TimeoutSeconds - ((Get-Date) - $started).TotalSeconds)
        if (-not $game.WaitForExit([int]($left * 1000))) {
            $game.Kill()
            $problem = 'took too long'
        } elseif ($game.ExitCode -ne 0) {
            $problem = "exit code $($game.ExitCode)"
        }
    }
    # A script error ends a test's function early, so its checks may never have run.
    $output = Get-ChildItem "$log*" | Get-Content
    if (-not $problem -and ($output -match 'SCRIPT ERROR|Parse Error')) { $problem = 'script error' }
    if ($problem) {
        $failed += $title
        Write-Host "FAILED ($problem)" -ForegroundColor Red
        $output -match '^\s*FAIL|SCRIPT ERROR|Parse Error' | Select-Object -First 10 | ForEach-Object { Write-Host "    $_" }
    } else {
        Write-Host ('ok, {0:n0} s' -f ((Get-Date) - $started).TotalSeconds) -ForegroundColor Green
    }
}

if ($failed) {
    Write-Host "`n$($failed.Count) failed: $($failed -join ', '). Logs: $logs" -ForegroundColor Red
    exit 1
}
Write-Host "`nEverything passed."
