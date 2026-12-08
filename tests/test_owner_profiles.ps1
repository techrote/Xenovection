# Executable under stock Windows PowerShell 5.1 as well as the Linux test host.
[CmdletBinding()]
param([string]$OutputDirectory = (Join-Path ([System.IO.Path]::GetTempPath()) ('xeno-owner-contracts-' + [Guid]::NewGuid().ToString('N'))))

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
. (Join-Path $Root 'packaging/Profile-Owner.ps1') -FunctionsOnly
[System.IO.Directory]::CreateDirectory($OutputDirectory) | Out-Null
$OutputDirectory = [System.IO.Path]::GetFullPath($OutputDirectory)
$script:Checks = 0
$script:Failures = [System.Collections.Generic.List[string]]::new()

function Assert-OwnerContract {
    param([bool]$Condition, [string]$Message)
    $script:Checks += 1
    if (-not $Condition) { $script:Failures.Add($Message) }
    Write-Host ($(if ($Condition) { 'PASS ' } else { 'FAIL ' }) + $Message)
}

$script:Build = [pscustomobject]@{ source_sha = ('a' * 40); tree_sha = ('b' * 40) }
$Package = Join-Path $OutputDirectory 'package with spaces'
[System.IO.Directory]::CreateDirectory($Package) | Out-Null
Write-OwnerJson (Join-Path $Package 'BUILD.json') $script:Build
[System.IO.File]::WriteAllText((Join-Path $Package 'Xenovection.console.exe'), 'test fixture; never executed')

function New-FixtureReceipt {
    param($Job)
    $P = [pscustomobject]@{ available = $true; output_image_readback = $true; logical_canvas = @(1920, 1080); window_pixels = @(1920, 1080)
        output_image_pixels = @(1920, 1080); render_scale_3d = 1.0; scaling_mode_3d = 0; msaa_3d = 0; screen_space_aa = 1; taa = $false
        vsync_mode = 0; vsync_name = 'Disabled' }
    return [pscustomobject]@{
        schema = 'xenovection.performance.v1'; samples = 600; total_frames = 600; build = $script:Build; source_unchanged = $true
        preset = $Job.preset -replace '^phenomena\.', 'phenomena_' -replace '^composition\.', 'integrated_'
        composition_id = $(if ($Job.preset.Contains('.')) { $Job.preset } else { 'source.' + $Job.preset })
        platform = [pscustomobject]@{ headless = $false; driver = 'vulkan'; rendering_method = 'forward_plus'; device = 'contract fixture'; display = 'fixture'; software_device = $true }
        presentation = $P; measurement_presentation = [pscustomobject]@{ consistent = $true; current_matches_last_sample = $true
            segments = @([pscustomobject]@{ first_sample = 0; settings = $P }) }
        render_target_pixels = @(1920, 1080); wall_frame = @{ mean_ms = 10; p50_ms = 9; p95_ms = 11 }; duration_seconds = 6; render_gpu = $null
        ecology_schema = 'xenovection.ecology.observations.v1'; configuration = @{ preset = 1 }; mode = 'wall_clock'
        hud_visible = $false; control_panel_visible = $false; camera = @{ distance = 5; target = @(0, 0, 0) }
        phenomena = [pscustomobject]@{ tier = $Job.tier; ticks = 120; field = [pscustomobject]@{ state_digest = 'same-frozen-state' }
            optical = [pscustomobject]@{ film = $false; tier = $Job.volume_tier; raymarch_steps = $(if ($Job.volume_tier -ge 0) { @(16, 28, 40)[$Job.volume_tier] } else { 28 })
                volume = $Job.name -ne 'disabled'; adaptive_sampling = $Job.name -eq 'adaptive28'; fixed_steps = 20; history_mean = 0.2; history_peak = 0.7 } }
    }
}

$FixtureProcess = {
    param($Executable, $Arguments, $WorkingDirectory, $LogPrefix, $EngineLog, $TimeoutSeconds)
    $Index = $script:ProcessCalls
    $script:ProcessCalls += 1
    $Job = @(Get-OwnerProfileJobs $script:ActiveSuite)[$Index]
    $Path = @($Arguments | Where-Object { $_ -match '^--(eco-)?profile=' })[0] -replace '^--(eco-)?profile=', ''
    $Value = New-FixtureReceipt $Job
    switch ($script:Scenario) {
        'wrong-build' { $Value.build = @{ source_sha = ('c' * 40); tree_sha = ('b' * 40) } }
        'short' { $Value.samples = 599 }
        'headless' { $Value.platform.headless = $true }
        'fallback' { $Value.platform.driver = 'opengl3' }
        'no-readback' { $Value.presentation.output_image_readback = $false }
        'mixed' { $Value.measurement_presentation.consistent = $false }
        'late-change' { $Value.measurement_presentation.current_matches_last_sample = $false }
        'wrong-preset' { $Value.preset = 'hybrid' }
        'wrong-eco' { $Value.configuration.preset = 0 }
        'wrong-tier' { $Value.phenomena.tier = 0 }
        'wrong-volume' { $Value.phenomena.optical.raymarch_steps = 40 }
        'state-drift' { if ($Index -gt 0) { $Value.phenomena.field.state_digest = 'changed' } }
        'size-drift' { if ($Index -gt 0) { $Value.presentation.output_image_pixels = @(1280, 720); $Value.render_target_pixels = @(1280, 720) } }
        'scale-drift' { if ($Index -gt 0) { $Value.presentation.render_scale_3d = 0.5 } }
        'vsync-drift' { if ($Index -gt 0) { $Value.presentation.vsync_mode = 1; $Value.presentation.vsync_name = 'Enabled' } }
        'consistent-fallback' { $Value.presentation.vsync_mode = 1; $Value.presentation.vsync_name = 'Enabled'; $Value.presentation.window_pixels = @(1600, 900); $Value.presentation.output_image_pixels = @(1600, 900); $Value.render_target_pixels = @(1600, 900) }
    }
    if ($script:Scenario -eq 'malformed') { [System.IO.File]::WriteAllText($Path, '{not complete') }
    elseif ($script:Scenario -ne 'missing') { Write-OwnerJson $Path $Value }
    if ($script:Scenario -ne 'missing-log') { [System.IO.File]::WriteAllText($EngineLog, 'fixture engine log') }
    [System.IO.File]::WriteAllText($LogPrefix + '-stdout.log', 'fixture stdout')
    [System.IO.File]::WriteAllText($LogPrefix + '-stderr.log', 'fixture stderr')
    return [pscustomobject]@{ exit_code = $(if ($script:Scenario -eq 'nonzero') { 7 } else { 0 }); timeout = $script:Scenario -eq 'timeout'
        engine_error = $script:Scenario -eq 'engine-error'; process_exited = $script:Scenario -ne 'incomplete-process'; pipes_complete = $script:Scenario -ne 'open-pipe'
        elapsed_seconds = 0.1; stdout = 'fixture'; stderr = 'fixture' }
}

function Invoke-FixtureSuite {
    param([string]$Name, [string]$Scenario = 'valid', [switch]$DummyAudio)
    $script:ActiveSuite = $Name
    $script:Scenario = $Scenario
    $script:ProcessCalls = 0
    return Invoke-OwnerProfileSuite -PackageDirectory $Package -Suite $Name -TimeoutSeconds 2 -ProcessRunner $FixtureProcess -DummyAudio:$DummyAudio
}

# Original owner workloads remain literal: independent field-tier profiles are
# not relabeled as the isolated five-way frozen volume comparison.
$ExpectedCounts = @{ 'This-PC' = 1; Ecosystem = 1; Integrated = 1; Phenomena = 4; Volumes = 5 }
foreach ($Name in @('This-PC', 'Ecosystem', 'Integrated', 'Phenomena', 'Volumes')) {
    $Jobs = @(Get-OwnerProfileJobs $Name)
    Assert-OwnerContract ($Jobs.Count -eq $ExpectedCounts[$Name]) "$Name retains its workload count"
    $Result = Invoke-FixtureSuite $Name
    Assert-OwnerContract ($Result.status -eq 'PASS' -and $Result.jobs.Count -eq $ExpectedCounts[$Name]) "$Name accepts complete checked receipts for each job"
}
$VolumeJobs = @(Get-OwnerProfileJobs 'Volumes')
Assert-OwnerContract (($VolumeJobs.name -join ',') -eq 'disabled,fixed16,fixed28,fixed40,adaptive28') 'The five original volume variants retain their order and budgets'
Assert-OwnerContract (@($VolumeJobs | Where-Object { $_.arguments -notcontains '--warmup=120' -or $_.arguments -notcontains '--profile-frames=600' -or $_.arguments -notcontains '--phenomena-prewarm=120' -or $_.arguments -notcontains '--hold-phenomena' -or $_.arguments -notcontains '--tier=1' -or $_.arguments -notcontains '--clean' }).Count -eq 0) 'Frozen volume field tier, prewarm ticks, clean view and sample lengths are unchanged'
Assert-OwnerContract ((@(Get-OwnerProfileJobs 'Ecosystem')[0].arguments -join ',') -eq '--ecosystem=1,--eco-frames=600') 'Ecology retains its wall-clock preset and 600-frame request'

$First = Invoke-FixtureSuite 'This-PC'
$PriorPath = Join-Path $First.output_directory 'hybrid.json'
$PriorHash = (Get-FileHash $PriorPath -Algorithm SHA256).Hash
$Second = Invoke-FixtureSuite 'This-PC' 'missing'
Assert-OwnerContract ($Second.status -eq 'FAIL' -and $First.output_directory -ne $Second.output_directory) 'A new run cannot accept a valid receipt left by the preceding run'
Assert-OwnerContract ((Get-FileHash $PriorPath -Algorithm SHA256).Hash -eq $PriorHash) 'A failed rerun preserves the earlier receipt bytes'
Assert-OwnerContract ((Get-Content -Raw (Join-Path $Second.output_directory 'status.json') | ConvertFrom-Json).status -eq 'FAIL') 'Missing output leaves an explicit failed status receipt'

foreach ($Scenario in @('nonzero', 'timeout', 'engine-error', 'malformed', 'missing-log', 'wrong-build', 'short', 'headless', 'fallback', 'no-readback', 'mixed', 'late-change', 'incomplete-process', 'open-pipe')) {
    $Result = Invoke-FixtureSuite 'This-PC' $Scenario
    Assert-OwnerContract ($Result.status -eq 'FAIL' -and $Result.error -and $Result.jobs[0].status -eq 'FAIL') "Incomplete or invalid owner run fails honestly: $Scenario"
}
foreach ($Scenario in @('wrong-preset', 'wrong-tier', 'wrong-volume', 'state-drift', 'size-drift', 'scale-drift', 'vsync-drift')) {
    $Result = Invoke-FixtureSuite 'Volumes' $Scenario
    $ExpectedCalls = $(if ($Scenario -match 'drift$') { 2 } else { 1 })
    Assert-OwnerContract ($Result.status -eq 'FAIL' -and $script:ProcessCalls -eq $ExpectedCalls) "A mismatched volume job stops the comparison and retains partial evidence: $Scenario"
}
$Result = Invoke-FixtureSuite 'Ecosystem' 'wrong-eco'
Assert-OwnerContract ($Result.status -eq 'FAIL') 'Ecology validates its own receipt schema and selected preset'
$Result = Invoke-FixtureSuite 'Volumes' 'consistent-fallback'
Assert-OwnerContract ($Result.status -eq 'PASS' -and -not $Result.jobs[0].measurement.effective_vsync_disabled -and -not $Result.jobs[0].measurement.requested_window_size_matches) 'Consistent driver/display fallback is reported as observed, never mislabeled as requested settings'

$DefaultAudioRun = Invoke-FixtureSuite 'This-PC'
$DummyAudioRun = Invoke-FixtureSuite 'This-PC' -DummyAudio
$DefaultArguments = $DefaultAudioRun.jobs[0].arguments
$DummyArguments = $DummyAudioRun.jobs[0].arguments
$DefaultSeparator = [Array]::IndexOf($DefaultArguments, '--')
$DummySeparator = [Array]::IndexOf($DummyArguments, '--')
$ExpectedPrefix = @('--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan', '--disable-vsync', '--log-file', (Join-Path $DefaultAudioRun.output_directory 'hybrid-engine.log'))
Assert-OwnerContract (-not $DefaultAudioRun.dummy_audio_requested -and $null -eq $DefaultAudioRun.audio_driver_requested -and ($DefaultArguments[0..($DefaultSeparator - 1)] -join '|') -ceq ($ExpectedPrefix -join '|')) 'Owner defaults retain the original native arguments and host-selected audio driver'
Assert-OwnerContract ($DummyAudioRun.dummy_audio_requested -and $DummyAudioRun.audio_driver_requested -eq 'Dummy' -and $DummySeparator -eq ($DefaultSeparator + 2) -and $DummyArguments[$DummySeparator - 2] -eq '--audio-driver' -and $DummyArguments[$DummySeparator - 1] -eq 'Dummy') 'Explicit DummyAudio adds its native driver argument before the user argument separator'
Assert-OwnerContract (($DefaultArguments[($DefaultSeparator + 1)..($DefaultArguments.Count - 2)] -join '|') -ceq ($DummyArguments[($DummySeparator + 1)..($DummyArguments.Count - 2)] -join '|')) 'Explicit Dummy audio preserves the original preset, warmup and 600-frame workload'
$SavedDummy = Get-Content -Raw (Join-Path $DummyAudioRun.output_directory 'status.json') | ConvertFrom-Json
Assert-OwnerContract ($SavedDummy.dummy_audio_requested -and $SavedDummy.audio_driver_requested -eq 'Dummy' -and ($SavedDummy.jobs[0].arguments -join '|') -ceq ($DummyArguments -join '|')) 'The persisted status records the explicit audio request and exact process arguments'

# Real child processes test the production launcher boundary, output retention,
# argument quoting, zero-exit engine errors and timeouts independently of fixtures.
$Shell = (Get-Process -Id $PID).Path
$ChildPath = Join-Path $OutputDirectory 'child process.ps1'
$ChildOutput = Join-Path $OutputDirectory 'child arguments.json'
$ChildSource = @'
param([string]$Text, [string]$OutputPath, [string]$Mode)
if ($Mode -eq 'timeout') { Start-Sleep -Seconds 5; exit 0 }
if ($Mode -eq 'engine-error') { Write-Output 'SCRIPT ERROR: controlled test failure'; exit 0 }
[System.IO.File]::WriteAllText($OutputPath, (ConvertTo-Json -Compress -InputObject @{ text = $Text }))
[Console]::Error.WriteLine('retained child stderr')
Write-Output 'retained child stdout'
if ($Mode -eq 'exit7') { exit 7 }
exit 0
'@
[System.IO.File]::WriteAllText($ChildPath, $ChildSource)
$TextArgument = 'spaces & embedded "quote" and trailing\'
foreach ($Mode in @('valid', 'exit7', 'engine-error', 'timeout')) {
    $Prefix = Join-Path $OutputDirectory ('process-' + $Mode)
    $Deadline = $(if ($Mode -eq 'timeout') { 1 } else { 10 })
    $Result = Invoke-OwnerProcess -Executable $Shell -Arguments @('-NoProfile', '-NonInteractive', '-File', $ChildPath, '-Text', $TextArgument, '-OutputPath', $ChildOutput, '-Mode', $Mode) -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds $Deadline
    switch ($Mode) {
        'valid' {
            Assert-OwnerContract ($Result.exit_code -eq 0 -and -not $Result.timeout -and -not $Result.engine_error) 'A real successful child is observed as successful'
            Assert-OwnerContract ((Get-Content -Raw $ChildOutput | ConvertFrom-Json).text -eq $TextArgument) 'Process arguments preserve spaces, quotes, ampersands and a trailing backslash'
            Assert-OwnerContract ((Get-Content -Raw ($Prefix + '-stdout.log')).Contains('retained child stdout') -and (Get-Content -Raw ($Prefix + '-stderr.log')).Contains('retained child stderr')) 'Actual stdout and stderr are retained separately'
        }
        'exit7' { Assert-OwnerContract ($Result.exit_code -eq 7 -and -not $Result.timeout) 'A nonzero child exit survives the process wrapper' }
        'engine-error' { Assert-OwnerContract ($Result.exit_code -eq 0 -and $Result.engine_error) 'Engine errors fail even when the child exits zero' }
        'timeout' { Assert-OwnerContract ($Result.timeout -and $Result.elapsed_seconds -lt 4) 'A timed-out child is terminated and explicitly marked' }
    }
}
$Prefix = Join-Path $OutputDirectory 'process-engine-log'
[System.IO.File]::WriteAllText($Prefix + '-engine.log', 'ERROR: retained engine-log failure')
$Result = Invoke-OwnerProcess -Executable $Shell -Arguments @('-NoProfile', '-NonInteractive', '-Command', 'exit 0') -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 2
Assert-OwnerContract ($Result.exit_code -eq 0 -and $Result.engine_error) 'Separate engine logs participate in failure detection'

# These bounded children inherit real pipe handles across a zero-exit wrapper.
# Python is already required by the packaging/Windows qualification workflow;
# the packaged owner helper itself still needs only stock PowerShell 5.1.
$Python = (Get-Command python -ErrorAction Stop).Source
$PipeChild = Join-Path $OutputDirectory 'inherited pipe child.py'
$PipeSource = @'
import codecs, json, os, subprocess, sys, time
from pathlib import Path
mode = sys.argv[1]
if mode == 'capture-arguments':
    Path(sys.argv[2]).write_text(json.dumps(sys.argv[3:]))
    raise SystemExit(0)
if mode == 'leaf':
    time.sleep(float(sys.argv[2]))
    raise SystemExit(0)
if mode == 'large-output':
    sys.stdout.buffer.write(b'O' * 262144 + ' stdout tail \u03a9\n'.encode('utf-8'))
    sys.stdout.buffer.flush()
    sys.stderr.buffer.write(b'E' * 262144 + ' stderr tail \u03a9\n'.encode('utf-8'))
    sys.stderr.buffer.flush()
    raise SystemExit(0)
if mode == 'closed-pipes':
    os.close(1); os.close(2)
    time.sleep(5)
    raise SystemExit(0)
if mode.startswith('bom-'):
    encoding = mode[4:]
    preamble = {'utf-8': codecs.BOM_UTF8, 'utf-16-le': codecs.BOM_UTF16_LE,
                'utf-16-be': codecs.BOM_UTF16_BE, 'utf-32-le': codecs.BOM_UTF32_LE,
                'utf-32-be': codecs.BOM_UTF32_BE}[encoding]
    payload = preamble + 'SCRIPT ERROR: controlled BOM child failure\n'.encode(encoding)
    Path(sys.argv[2]).write_bytes(payload)
    target = sys.stderr.buffer if encoding.endswith('be') else sys.stdout.buffer
    target.write(payload); target.flush()
    raise SystemExit(0)
sys.stdout.write('available stdout without newline'); sys.stdout.flush()
sys.stderr.write('available stderr without newline'); sys.stderr.flush()
if mode == 'late-wrapper':
    time.sleep(.5)
child = subprocess.Popen([sys.executable, __file__, 'leaf', '.9' if mode == 'late-wrapper' else '5'],
                         stdout=subprocess.DEVNULL if mode == 'stderr-only' else None,
                         stderr=subprocess.DEVNULL if mode == 'stdout-only' else None,
                         close_fds=False)
raise SystemExit(0)
'@
[System.IO.File]::WriteAllText($PipeChild, $PipeSource)
foreach ($AudioRun in @($DefaultAudioRun, $DummyAudioRun)) {
    $Mode = $(if ($AudioRun.dummy_audio_requested) { 'dummy' } else { 'default' })
    $Prefix = Join-Path $OutputDirectory ('audio-arguments-' + $Mode)
    $CapturedPath = $Prefix + '.json'
    $Result = Invoke-OwnerProcess -Executable $Python -Arguments (@($PipeChild, 'capture-arguments', $CapturedPath) + $AudioRun.jobs[0].arguments) -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 3
    $ObservedArguments = Get-Content -Raw $CapturedPath | ConvertFrom-Json
    Assert-OwnerContract ($Result.exit_code -eq 0 -and -not $Result.timeout -and $Result.pipes_complete -and ($ObservedArguments -join '|') -ceq ($AudioRun.jobs[0].arguments -join '|')) "The actual child receives the status-recorded native arguments: $Mode audio"
}
$PipeObservations = [System.Collections.Generic.List[object]]::new()
foreach ($Mode in @('stdout-only', 'stderr-only', 'late-wrapper')) {
    $Prefix = Join-Path $OutputDirectory ('pipe-' + $Mode)
    $Elapsed = [System.Diagnostics.Stopwatch]::StartNew()
    $Result = Invoke-OwnerProcess -Executable $Python -Arguments @($PipeChild, $Mode) -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 1
    $ReturnedSeconds = $Elapsed.Elapsed.TotalSeconds
    $PipeObservations.Add([pscustomobject]@{ mode = $Mode; result = $Result; returned_seconds = $ReturnedSeconds })
    Assert-OwnerContract ($Result.timeout -and $Result.exit_code -eq 0 -and $Result.process_exited -and -not $Result.pipes_complete) "A zero-exit wrapper with inherited output misses the total deadline: $Mode"
    Assert-OwnerContract ($ReturnedSeconds -lt 3) "Incomplete pipe drain returns within the bounded cleanup interval: $Mode"
    Assert-OwnerContract ((Get-Content -Raw ($Prefix + '-stdout.log')) -eq 'available stdout without newline' -and (Get-Content -Raw ($Prefix + '-stderr.log')) -eq 'available stderr without newline') "Available unterminated output is retained on deadline failure: $Mode"
    Assert-OwnerContract (-not $Result.tree_termination_attempted -and -not $Result.descendant_cleanup_verified) "An exited wrapper triggers no PID-tree kill or unsupported cleanup claim: $Mode"
}
$Prefix = Join-Path $OutputDirectory 'pipe-large-output'
$Result = Invoke-OwnerProcess -Executable $Python -Arguments @($PipeChild, 'large-output') -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 10
$ExpectedOutput = ('O' * 262144) + ' stdout tail ' + [char]0x03A9 + "`n"
$ExpectedError = ('E' * 262144) + ' stderr tail ' + [char]0x03A9 + "`n"
Assert-OwnerContract ($Result.exit_code -eq 0 -and -not $Result.timeout -and $Result.pipes_complete -and $Result.stdout_complete -and $Result.stderr_complete) 'Concurrent incremental draining completes output larger than native pipe buffers'
Assert-OwnerContract ([System.Text.Encoding]::UTF8.GetString([System.IO.File]::ReadAllBytes($Prefix + '-stdout.log')) -ceq $ExpectedOutput -and [System.Text.Encoding]::UTF8.GetString([System.IO.File]::ReadAllBytes($Prefix + '-stderr.log')) -ceq $ExpectedError) 'Large stdout and stderr retain exact bytes and split Unicode tails'
$Prefix = Join-Path $OutputDirectory 'pipe-closed-process-alive'
$Result = Invoke-OwnerProcess -Executable $Python -Arguments @($PipeChild, 'closed-pipes') -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 1
Assert-OwnerContract ($Result.timeout -and $Result.process_exited -and $Result.pipes_complete) 'Closed pipes cannot make a still-running process count as complete'
foreach ($Encoding in @('utf-8', 'utf-16-le', 'utf-16-be', 'utf-32-le', 'utf-32-be')) {
    $Prefix = Join-Path $OutputDirectory ('pipe-bom-' + $Encoding)
    $ExpectedPath = $Prefix + '-expected.bin'
    $Result = Invoke-OwnerProcess -Executable $Python -Arguments @($PipeChild, ('bom-' + $Encoding), $ExpectedPath) -WorkingDirectory $OutputDirectory -LogPrefix $Prefix -EngineLog ($Prefix + '-engine.log') -TimeoutSeconds 3
    $LogPath = $Prefix + $(if ($Encoding.EndsWith('be')) { '-stderr.log' } else { '-stdout.log' })
    Assert-OwnerContract ($Result.exit_code -eq 0 -and -not $Result.timeout -and $Result.pipes_complete -and $Result.engine_error) "BOM-encoded child diagnostics retain their failure meaning: $Encoding"
    Assert-OwnerContract ((Get-FileHash -LiteralPath $LogPath -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $ExpectedPath -Algorithm SHA256).Hash) "BOM decoding preserves the exact retained output bytes: $Encoding"
}

$Receipt = [ordered]@{ schema = 'xenovection.owner-profile-contracts.v1'; checks = $script:Checks; failures = @($script:Failures.ToArray())
    powershell = $PSVersionTable.PSVersion.ToString(); platform = [Environment]::OSVersion.ToString()
    inherited_pipe_observations = @($PipeObservations.ToArray())
    scope = 'Runner failure/freshness/condition contracts with synthetic measurement fixtures and real child process I/O; no GPU throughput claim' }
Write-OwnerJson (Join-Path $OutputDirectory 'owner-profile-contracts.json') $Receipt
Write-Host ('OWNER_PROFILE_CONTRACTS ' + ($Receipt | ConvertTo-Json -Compress -Depth 5))
if ($script:Failures.Count -gt 0) { exit 1 }
exit 0
