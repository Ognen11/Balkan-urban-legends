param([string]$test = "party_pot_death", [int]$port = 24911)
Set-Location "$PSScriptRoot\..\..\..\..\.claude\worktrees\pot-cutscene"
$G = "C:\Users\ognje\Desktop\Godot_v4.7.2-stable_win64.exe"
$d = "$env:TEMP\potcoop_$port"; Remove-Item $d -Recurse -ErrorAction SilentlyContinue; $null = New-Item -ItemType Directory $d
$ps = foreach ($r in 'host', 'guest') { Start-Process $G -ArgumentList '--headless', '--path', '.', '--script', "res://tests/$test.gd", '--', $r, $d, $port -PassThru -RedirectStandardOutput "$d\$r.log" -RedirectStandardError "$d\$r.err"; Start-Sleep 1 }
foreach ($p in $ps) { if (-not $p.WaitForExit(120000)) { $p.Kill(); "timeout" } }
foreach ($r in 'host', 'guest') { "== $r"; Get-Content "$d\$r.log" | Select-String '^ok|FAIL|finished' | % Line; Select-String "$d\$r.err" -Pattern 'SCRIPT ERROR|^ERROR' -Context 0, 3 | select -First 6 | Out-String -Width 180 }
"finished"
