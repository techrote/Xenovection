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
        engine_error = $script:Scenario -eq 'engine-error'; elapsed_seconds = 0.1; stdout = 'fixture'; stderr = 'fixture' }
}

function Invoke-FixtureSuite {
    param([string]$Name, [string]$Scenario = 'valid')
    $script:ActiveSuite = $Name
    $script:Scenario = $Scenario
    $script:ProcessCalls = 0
    return Invoke-OwnerProfileSuite -PackageDirectory $Package -Suite $Name -TimeoutSeconds 2 -ProcessRunner $FixtureProcess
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

foreach ($Scenario in @('nonzero', 'timeout', 'engine-error', 'malformed', 'missing-log', 'wrong-build', 'short', 'headless', 'fallback', 'no-readback', 'mixed', 'late-change')) {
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

$Receipt = [ordered]@{ schema = 'xenovection.owner-profile-contracts.v1'; checks = $script:Checks; failures = @($script:Failures.ToArray())
    powershell = $PSVersionTable.PSVersion.ToString(); platform = [Environment]::OSVersion.ToString()
    scope = 'Runner failure/freshness/condition contracts with synthetic measurement fixtures and real child process I/O; no GPU throughput claim' }
Write-OwnerJson (Join-Path $OutputDirectory 'owner-profile-contracts.json') $Receipt
Write-Host ('OWNER_PROFILE_CONTRACTS ' + ($Receipt | ConvertTo-Json -Compress -Depth 5))
if ($script:Failures.Count -gt 0) { exit 1 }
exit 0
