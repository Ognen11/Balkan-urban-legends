param([switch]$movie)
Set-Location "$PSScriptRoot\..\..\..\..\.claude\worktrees\pot-cutscene"
$G = "C:\Users\ognje\Desktop\Godot_v4.7.2-stable_win64.exe"
$a = @('--path', '.', 'res://tests/baba_roga_pot_death.tscn')
if ($movie) { $a = @('--resolution', '1280x720', '--write-movie', "$PSScriptRoot\renders\game.avi", '--fixed-fps', '30') + $a } else { $a = @('--headless') + $a }
Remove-Item $env:TEMP\t.log, $env:TEMP\t.err -ErrorAction SilentlyContinue
$p = Start-Process $G -ArgumentList $a -PassThru -RedirectStandardOutput $env:TEMP\t.log -RedirectStandardError $env:TEMP\t.err
if (-not $p.WaitForExit(500000)) { $p.Kill(); "timeout" }
Get-Content $env:TEMP\t.log | Select-String 'PASS|FAIL|RESULT|CUTS' | % Line
Get-Content $env:TEMP\t.err -TotalCount 40 | Select-String -NotMatch 'invalid UID|resource_format_text|Case mismatch|file_access_windows' | % Line
"finished"
