# Runs every check of the project and prints one line for each.
# The output of each check is kept in target\check\. Exit code 0 = all passed.
#
#   powershell -ExecutionPolicy Bypass -File tools\check.ps1
#   powershell -ExecutionPolicy Bypass -File tools\check.ps1 -Only godot     (or: rules)
#
# Close the game first: Windows can't replace the Rust part while it is loaded.
# Godot somewhere else? Set the GODOT environment variable to its .exe.
param([ValidateSet('all', 'rules', 'godot')][string]$Only = 'all')

$root = Split-Path $PSScriptRoot
$logs = Join-Path $root 'target\check'
New-Item -ItemType Directory -Force $logs | Out-Null

$godot = if ($env:GODOT) { $env:GODOT } else { 'D:\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64.exe' }
# The console version waits until it is done and prints what happened.
$console = $godot -replace '\.exe$', '_console.exe'
if (Test-Path $console) { $godot = $console }
if ($Only -ne 'rules' -and -not (Test-Path $godot)) {
    Write-Host "Godot was not found at $godot. Set the GODOT environment variable to its .exe."
    exit 1
}

$bridge = Join-Path $root 'godot\rust'
$run = "`"$godot`" --headless --path godot"
# Two lanes run side by side. In a lane, checks with the same step number run at the same time.
$checks = ConvertFrom-Csv -Delimiter '|' -Header lane, step, name, seconds, folder, command @"
rules|1|rules format|60|$root|cargo fmt --all -- --check
rules|1|rules lint|1800|$root|cargo clippy --workspace --all-targets -- -D warnings
rules|2|rules tests|1800|$root|cargo test --workspace
godot|1|bridge format|60|$bridge|cargo fmt -- --check
godot|1|bridge lint|1800|$bridge|cargo clippy --all-targets -- -D warnings
godot|2|bridge build|1800|$bridge|cargo build
godot|3|sound files|60|$root|py -3.13 tools\sounds\check.py <nul
godot|3|godot import|300|$root|$($run -replace '"', '""') --import
godot|4|godot 3D test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/camera_test.gd
godot|4|godot match test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/match_test.gd
godot|4|godot hazard test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/hazard_test.gd
godot|4|godot heights test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/heights_test.gd
godot|4|godot foundry test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/foundry_test.gd
godot|4|godot zone test|180|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/zone_test.gd
godot|4|godot sound test|180|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/sound_test.gd
godot|4|godot body sound test|180|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/body_sound_test.gd
godot|4|godot stage sound test|180|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/stage_sound_test.gd
godot|4|godot music test|180|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/music_test.gd
godot|4|godot figure test|120|$root|$($run -replace '"', '""') --fixed-fps 60 -s res://tests/figure_test.gd
godot|4|godot 2D test|120|$root|$($run -replace '"', '""') -s res://tests/practice_test.gd
"@

$lane = {
    param($checks, $logs)
    foreach ($group in ($checks | Group-Object step | Sort-Object { [int]$_.Name })) {
        $clock = [Diagnostics.Stopwatch]::StartNew()
        $started = foreach ($c in $group.Group) {
            $log = Join-Path $logs (($c.name -replace ' ', '_') + '.log')
            $p = Start-Process cmd.exe "/d /s /c `"$($c.command) > `"$log`" 2>&1`"" -WorkingDirectory $c.folder -NoNewWindow -PassThru
            $null = $p.Handle # without this the exit code gets lost
            [pscustomobject]@{ Check = $c; Process = $p; Log = $log }
        }
        foreach ($s in $started) {
            $allowed = [int]$s.Check.seconds
            $left = [Math]::Max(0, $allowed * 1000 - $clock.ElapsedMilliseconds)
            $result = if (-not $s.Process.WaitForExit($left)) {
                taskkill /t /f /pid $s.Process.Id | Out-Null
                "stopped after $allowed s"
            } elseif ($s.Process.ExitCode -ne 0) {
                "exit code $($s.Process.ExitCode)"
            } elseif ($s.Check.name -like 'godot*' -and (Select-String -Path $s.Log -Pattern 'SCRIPT ERROR|Parse Error' -Quiet)) {
                'script error' # Godot can report a broken script and still exit with 0
            } else {
                'passed'
            }
            [pscustomobject]@{ Name = $s.Check.name; Result = $result; Log = $s.Log; Seconds = $(
                    if ($s.Process.HasExited) { ($s.Process.ExitTime - $s.Process.StartTime).TotalSeconds } else { $allowed }) }
        }
    }
}

$wanted = @($checks | Where-Object { $Only -in 'all', $_.lane })
$jobs = $wanted | Group-Object lane | ForEach-Object { Start-Job $lane -ArgumentList $_.Group, $logs }
$passed = 0
Receive-Job $jobs -Wait -AutoRemoveJob | ForEach-Object {
    $ok = $_.Result -eq 'passed'
    if ($ok) { $passed++ }
    Write-Host ('{0,-5} {1,-18} {2,5:n1} s  {3}' -f $(if ($ok) { 'ok' } else { 'FAIL' }), $_.Name, $_.Seconds, $(if (-not $ok) { "$($_.Result), see $($_.Log)" }))
}
Write-Host "$passed of $($wanted.Count) checks passed"
exit [int]($passed -ne $wanted.Count)
