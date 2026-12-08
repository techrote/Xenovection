# Native Windows execution of the exact packaged evaluator. No physical GPU claim.
[CmdletBinding()]
param()

$RepoRoot = Split-Path -Parent $PSScriptRoot
# Reuse the owner helper's finite byte collector and BOM decoder. Loading
# functions starts no owner workload; restore the harness's stricter scope.
. (Join-Path $RepoRoot 'packaging/Profile-Owner.ps1') -FunctionsOnly
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
$Evidence = Join-Path $RepoRoot 'build/windows-evidence'
$Runtime = Join-Path $RepoRoot '.runtime'
New-Item -ItemType Directory -Force -Path $Evidence | Out-Null
$Steps = [System.Collections.Generic.List[object]]::new()
$DriverRegistryKey = $null
$DriverRegistryName = ''
$DriverRegistryHadValue = $false
$DriverRegistryPriorValue = $null
$DriverRegistryPriorKind = $null
$Qualification = [ordered]@{
    schema = 'xenovection.windows-qualification.v1'
    status = 'RUNNING'
    platform = [System.Runtime.InteropServices.RuntimeInformation]::OSDescription
    physical_gpu_qualified = $false
    scope = 'Native Windows executable, Vulkan Forward+ with pinned Mesa software rendering'
    vsync_requested = 'Disabled; any driver fallback is recorded per scene from the engine log'
    profile_scope = 'Retained per-suite workloads plus 90 measured frames for integrated views after 60 warm-up frames; screenshots precede measurement; full 36000-frame structural soak is separate'
    owner_titan_rtx_qualification = 'Pending owner hardware execution and visual acceptance'
    steps = $Steps
    scenes = @()
}

function Invoke-Checked {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$Executable,
        [string[]]$Arguments = @(),
        [ValidateRange(1, 7200)][int]$TimeoutSeconds = 300,
        [string]$EngineLog = ''
    )
    $Log = Join-Path $Evidence ($Name + '.log')
    $Start = [System.Diagnostics.ProcessStartInfo]::new()
    $Start.FileName = $Executable
    $Start.WorkingDirectory = $RepoRoot
    $Start.UseShellExecute = $false
    $Start.RedirectStandardOutput = $true
    $Start.RedirectStandardError = $true
    if ([System.IO.Path]::GetFileName($Executable) -ieq 'powershell.exe') {
        # ProcessStartInfo bypasses pwsh's native-command PSModulePath rewrite.
        # Let stock Windows PowerShell rebuild its own compatible module path.
        [void]$Start.Environment.Remove('PSModulePath')
    }
    foreach ($Argument in $Arguments) { $Start.ArgumentList.Add($Argument) }
    $Process = [System.Diagnostics.Process]::new()
    $Process.StartInfo = $Start
    $Timer = [System.Diagnostics.Stopwatch]::StartNew()
    $Streams = @()
    Write-Host "Running $Name"
    try {
        if (-not $Process.Start()) { throw "Could not start $Name" }
        foreach ($Reader in @($Process.StandardOutput, $Process.StandardError)) {
            $Stream = [pscustomobject]@{ reader = $Reader; buffer = [byte[]]::new(8192)
                capture = [System.IO.MemoryStream]::new(); task = $null; complete = $false; error = $null }
            $Stream.task = $Reader.BaseStream.ReadAsync($Stream.buffer, 0, $Stream.buffer.Length)
            $Streams += $Stream
        }
        # A completed wrapper does not close a descendant's inherited pipes.
        # Direct process completion and both EOFs share this one deadline.
        $TimedOut = $false
        while ($true) {
            if ($Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $TimedOut = $true; break }
            $Progress = Receive-OwnerAvailableOutput $Streams
            if (@($Streams | Where-Object { $_.error }).Count -gt 0) { break }
            if ($Process.HasExited -and $Streams[0].complete -and $Streams[1].complete) {
                if ($Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $TimedOut = $true }
                break
            }
            if (-not $Progress) { [System.Threading.Thread]::Sleep(10) }
        }
        $TreeTerminationAttempted = $false
        $TerminationError = $null
        if (-not $Process.HasExited) {
            # This harness already requires PowerShell 7. Never tree-kill an
            # exited wrapper's PID, which may no longer identify its children.
            try {
                if (-not $Process.HasExited) {
                    $TreeTerminationAttempted = $true
                    $Process.Kill($true)
                }
                if (-not $Process.WaitForExit(1000)) { $TerminationError = 'Direct child did not exit within bounded cleanup' }
            }
            catch { $TerminationError = $_.Exception.Message }
        }
        # Preserve bytes becoming available during cleanup, without restarting
        # the main deadline or converting a late EOF into a successful stage.
        $DrainUntil = $Timer.Elapsed.TotalSeconds + 0.1
        while ($Timer.Elapsed.TotalSeconds -lt $DrainUntil) {
            $Progress = Receive-OwnerAvailableOutput $Streams
            if ($Streams[0].complete -and $Streams[1].complete) { break }
            if (-not $Progress) { [System.Threading.Thread]::Sleep(5) }
        }
        $OutputBytes = $Streams[0].capture.ToArray()
        $ErrorBytes = $Streams[1].capture.ToArray()
        $StdoutLog = Join-Path $Evidence ($Name + '-stdout.log')
        $StderrLog = Join-Path $Evidence ($Name + '-stderr.log')
        [System.IO.File]::WriteAllBytes($StdoutLog, $OutputBytes)
        [System.IO.File]::WriteAllBytes($StderrLog, $ErrorBytes)
        $OutputText = (ConvertFrom-OwnerOutputBytes $OutputBytes $Streams[0].reader.CurrentEncoding) + "`n" +
            (ConvertFrom-OwnerOutputBytes $ErrorBytes $Streams[1].reader.CurrentEncoding)
        # Keep the established combined log for existing receipt readers while
        # retaining exact, possibly unterminated bytes separately above.
        [System.IO.File]::WriteAllText($Log, $OutputText, [System.Text.UTF8Encoding]::new($false))
        $InspectText = $OutputText
        if ($EngineLog -and (Test-Path -LiteralPath $EngineLog)) {
            $InspectText += "`n" + [System.IO.File]::ReadAllText($EngineLog)
        }
        $Finished = $Process.HasExited
        $ExitCode = $(if ($Finished) { $Process.ExitCode } else { $null })
        $PipesComplete = $Streams[0].complete -and $Streams[1].complete
        $StreamErrors = @($Streams | Where-Object { $_.error } | ForEach-Object { $_.error })
        $HasEngineError = $InspectText -match '(?m)(SCRIPT ERROR:|Parse Error:|Shader compilation failed|^ERROR:|ObjectDB instances leaked|resources still in use|RIDs of type)'
        $Passed = -not $TimedOut -and $Finished -and $PipesComplete -and $ExitCode -eq 0 -and
            -not $HasEngineError -and $StreamErrors.Count -eq 0 -and -not $TerminationError
        $Steps.Add([ordered]@{
            name = $Name; status = $(if ($Passed) { 'PASS' } else { 'FAIL' })
            executable = $Executable; arguments = $Arguments; exit_code = $ExitCode
            elapsed_seconds = [Math]::Round($Timer.Elapsed.TotalSeconds, 3)
            timeout = $TimedOut; engine_error_detected = $HasEngineError
            process_exited = $Finished; stdout_complete = $Streams[0].complete; stderr_complete = $Streams[1].complete
            pipes_complete = $PipesComplete; stream_errors = $StreamErrors
            tree_termination_attempted = $TreeTerminationAttempted; descendant_cleanup_verified = $false
            termination_error = $TerminationError
            log = (Split-Path -Leaf $Log); stdout = (Split-Path -Leaf $StdoutLog); stderr = (Split-Path -Leaf $StderrLog)
        })
        Write-Host $OutputText
        if (-not $Passed) { throw "$Name failed (exit $ExitCode; timeout=$TimedOut; complete=$Finished/$PipesComplete; engine_error=$HasEngineError). See $Log" }
    }
    finally {
        foreach ($Stream in $Streams) { $Stream.reader.Dispose(); $Stream.capture.Dispose() }
        $Process.Dispose()
    }
}

function Invoke-ExtractedScript {
    param(
        [Parameter(Mandatory)][string]$Name,
        [Parameter(Mandatory)][string]$ScriptName,
        [string[]]$EngineArguments = @('--headless'),
        [string[]]$UserArguments = @(),
        [int]$TimeoutSeconds = 600,
        [string]$EngineLog = ''
    )
    # Official release templates disable the editor-only --script path override.
    # The application bootstrap runs the exact embedded script on its SceneTree.
    Invoke-Checked -Name $Name -Executable $Application -Arguments (
        $EngineArguments + @('--', ('--qualification-script=' + $ScriptName)) + $UserArguments
    ) -TimeoutSeconds $TimeoutSeconds -EngineLog $EngineLog
    $DispatchLog = Get-Content -Raw (Join-Path $Evidence ($Name + '.log'))
    if ($DispatchLog -notmatch [regex]::Escape('XENOVECTION_QUALIFICATION_SCRIPT_STARTED ' + $ScriptName)) {
        throw "Extracted executable did not dispatch the requested qualification script: $ScriptName"
    }
}

function Assert-FileHash {
    param([string]$Path, [string]$Expected)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing file: $Path" }
    $Actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $Path).Hash.ToLowerInvariant()
    if ($Actual -ne $Expected.ToLowerInvariant()) { throw "SHA-256 mismatch: $Path" }
}

function Read-PngDimensions {
    param([string]$Path)
    $Bytes = [System.IO.File]::ReadAllBytes($Path)
    if ($Bytes.Length -lt 10000 -or [Convert]::ToHexString([byte[]]$Bytes[0..7]) -ne '89504E470D0A1A0A') {
        throw "Missing or invalid rendered PNG: $Path"
    }
    $WidthBytes = [byte[]]$Bytes[16..19]
    $HeightBytes = [byte[]]$Bytes[20..23]
    [Array]::Reverse($WidthBytes); [Array]::Reverse($HeightBytes)
    $Width = [BitConverter]::ToUInt32($WidthBytes, 0)
    $Height = [BitConverter]::ToUInt32($HeightBytes, 0)
    if ($Width -lt 640 -or $Height -lt 360) { throw "Unexpected screenshot dimensions: $Width x $Height" }
    return @($Width, $Height)
}

function Write-TreeEvidence {
    param([string]$Stage)
    $StatusText = (& git -C $RepoRoot status --porcelain --untracked-files=no | Out-String)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect source working tree' }
    $DiffText = (& git -C $RepoRoot diff --no-ext-diff --binary | Out-String)
    if ($LASTEXITCODE -ne 0) { throw 'Cannot inspect source diff' }
    $StatusText | Set-Content -Encoding utf8 (Join-Path $Evidence ($Stage + '-git-status.log'))
    $DiffText | Set-Content -Encoding utf8 (Join-Path $Evidence ($Stage + '-git-diff.log'))
    if ($StatusText.Trim()) {
        Write-Host "Tracked source changes at ${Stage}:"
        Write-Host $StatusText
        Write-Host $DiffText.Substring(0, [Math]::Min(6000, $DiffText.Length))
        throw "Tracked source changed during qualification at $Stage"
    }
}

try {
    if (-not $IsWindows) { throw 'This harness must run on native Windows.' }
    $SourceSha = (& git -C $RepoRoot rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $SourceSha -notmatch '^[0-9a-f]{40}$') { throw 'Cannot identify source revision' }
    $Qualification.source_sha = $SourceSha
    Write-TreeEvidence -Stage 'initial'
    Invoke-Checked -Name 'qualification-wiring-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tools/check_qualification_wiring.py'),
        '--output', (Join-Path $Evidence 'qualification-wiring.json')
    )
    Invoke-Checked -Name 'qualification-wiring-regressions' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_qualification_wiring.py')
    )
    Invoke-Checked -Name 'prepare-runtime' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tools/prepare_runtime.py'), '--runtime', $Runtime, '--evidence', $Evidence
    ) -TimeoutSeconds 1200
    $Tools = Get-Content -Raw (Join-Path $Runtime 'runtime.json') | ConvertFrom-Json
    $Editor = [string]$Tools.paths.godot_console
    $env:VK_ICD_FILENAMES = [string]$Tools.paths.icd
    $env:VK_DRIVER_FILES = [string]$Tools.paths.icd
    $env:PATH = [string]$Tools.paths.mesa + ';' + $env:PATH
    $env:LP_NUM_THREADS = '4'
    $ProcessContracts = Join-Path $Evidence 'campaign-process-contracts'
    Invoke-Checked -Name 'campaign-process-contracts' -Executable (Join-Path $PSHOME 'pwsh.exe') -Arguments @(
        '-NoProfile', '-File', (Join-Path $RepoRoot 'tests/test_windows_evaluator_process.ps1'),
        '-OutputDirectory', $ProcessContracts
    )
    $ProcessContractReceipt = Get-Content -Raw (Join-Path $ProcessContracts 'campaign-process-contracts.json') | ConvertFrom-Json
    if ($ProcessContractReceipt.checks -lt 56 -or $ProcessContractReceipt.failures.Count -ne 0 -or
        -not $ProcessContractReceipt.native_windows) { throw 'Native Windows campaign process contracts incomplete' }
    $Qualification.campaign_process_contracts = $ProcessContractReceipt
    Invoke-Checked -Name 'owner-profile-launcher-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_owner_profile_packaging.py')
    )
    $OwnerEnvironment = Join-Path $Evidence 'owner-powershell-environment'
    Invoke-Checked -Name 'owner-powershell-environment-contracts' -Executable (Join-Path $PSHOME 'pwsh.exe') -Arguments @(
        '-NoProfile', '-File', (Join-Path $RepoRoot 'tests/test_windows_powershell_environment.ps1'),
        '-OutputDirectory', $OwnerEnvironment
    )
    $OwnerEnvironmentReceipt = Get-Content -Raw (Join-Path $OwnerEnvironment 'powershell-environment-contracts.json') | ConvertFrom-Json
    if ($OwnerEnvironmentReceipt.checks -lt 11 -or $OwnerEnvironmentReceipt.failures.Count -ne 0 -or
        -not $OwnerEnvironmentReceipt.native_windows_powershell -or
        -not $OwnerEnvironmentReceipt.stock_shell.powershell.StartsWith('5.1.')) {
        throw 'Native stock PowerShell environment contracts incomplete'
    }
    $Qualification.owner_powershell_environment = $OwnerEnvironmentReceipt
    $OwnerContracts = Join-Path $Evidence 'owner-profile-contracts'
    Invoke-Checked -Name 'owner-profile-stock-powershell-contracts' -Executable 'powershell.exe' -Arguments @(
        '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $RepoRoot 'tests/test_owner_profiles.ps1'),
        '-OutputDirectory', $OwnerContracts
    )
    $OwnerContractReceipt = Get-Content -Raw (Join-Path $OwnerContracts 'owner-profile-contracts.json') | ConvertFrom-Json
    if ($OwnerContractReceipt.checks -lt 77 -or $OwnerContractReceipt.failures.Count -ne 0 -or
        -not $OwnerContractReceipt.powershell.StartsWith('5.1.')) { throw 'Stock Windows PowerShell owner contracts incomplete' }
    $Qualification.owner_profile_contracts = $OwnerContractReceipt
    # The recovered historical verifier is kept unchanged, including NumPy use.
    Invoke-Checked -Name 'numerical-dependency' -Executable 'python' -Arguments @('-m', 'pip', 'install', '--disable-pip-version-check', 'numpy==2.2.6')
    Invoke-Checked -Name 'historical-numerical' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'experiments/found-001/source/tests/verify_specimen.py')
    )
    # Godot import is allowed to generate metadata only in a disposable extraction.
    # The recovered archive and preserved source tree remain untouched.
    $HistoricalArchive = Join-Path $RepoRoot 'experiments/found-001/FRANKENFIELD-FOUND-001-Godot47-FIXED.zip'
    Assert-FileHash -Path $HistoricalArchive -Expected 'ebb3df3a271cdd2e3294d812392e4e5d03d666761d1f5ee8d5b5c90f3954d362'
    $HistoricalCopy = Join-Path $RepoRoot 'build/historical-startup'
    if (Test-Path $HistoricalCopy) { Remove-Item -Recurse -Force $HistoricalCopy }
    Expand-Archive -LiteralPath $HistoricalArchive -DestinationPath $HistoricalCopy
    $HistoricalProject = Join-Path $HistoricalCopy 'frankenfield_fieldstudy_001'
    Assert-FileHash -Path (Join-Path $HistoricalProject 'data/synthetic_foundry.json') -Expected '745d47fa3ebd6a91ce1c9bd11181688ce4237199bbbce11e2e330dc76d78947c'
    Invoke-Checked -Name 'historical-godot-import' -Executable $Editor -Arguments @('--headless', '--path', $HistoricalProject, '--editor', '--import')
    Invoke-Checked -Name 'historical-godot-startup' -Executable $Editor -Arguments @('--headless', '--path', $HistoricalProject, '--quit-after', '10')
    Write-TreeEvidence -Stage 'after-historical-import'
    Invoke-Checked -Name 'editor-import' -Executable $Editor -Arguments @('--headless', '--path', (Join-Path $RepoRoot 'app'), '--editor', '--import')
    Write-TreeEvidence -Stage 'after-app-import'
    Invoke-Checked -Name 'ecology-world-parse' -Executable $Editor -Arguments @('--headless', '--path', (Join-Path $RepoRoot 'app'), '--check-only', '--script', 'res://ecology/world.gd')
    Invoke-Checked -Name 'ecology-workspace-parse' -Executable $Editor -Arguments @('--headless', '--path', (Join-Path $RepoRoot 'app'), '--check-only', '--script', 'res://ecology/workspace.gd')
    Invoke-Checked -Name 'ecology-gui-probe-parse' -Executable $Editor -Arguments @('--headless', '--path', (Join-Path $RepoRoot 'app'), '--check-only', '--script', (Join-Path $RepoRoot 'tests/gui_ecology_probe.gd'))

    $Tests = [ordered]@{
        'matter-contracts' = (Join-Path $RepoRoot 'tests/test_matter.gd')
        'core-contracts' = (Join-Path $RepoRoot 'tests/test_core.gd')
        'integrated-contracts' = (Join-Path $RepoRoot 'tests/test_integration.gd')
        'synth-contracts' = (Join-Path $RepoRoot 'tests/test_synth.gd')
        'ecology-contracts' = (Join-Path $RepoRoot 'tests/test_ecology.gd')
        'composition-contracts' = (Join-Path $RepoRoot 'tests/test_compositions.gd')
        'matter-optics-contracts' = (Join-Path $RepoRoot 'tests/test_matter_optics.gd')
        'spatial-ecology-contracts' = (Join-Path $RepoRoot 'tests/test_convergence_ecology.gd')
        'convergence-contracts' = (Join-Path $RepoRoot 'tests/test_convergence.gd')
        'phenomena-fields-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_fields.gd')
        'phenomena-life-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_life.gd')
        'phenomena-optics-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_optics.gd')
        'phenomena-application-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena.gd')
        'phenomena-strokes-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_strokes.gd')
        'field-sampling-parity' = (Join-Path $RepoRoot 'tests/test_field_sampling.gd')
        'conservative-flux-parity' = (Join-Path $RepoRoot 'tests/test_conservative_flux.gd')
        'cached-world-parity' = (Join-Path $RepoRoot 'tests/test_cached_world.gd')
        'living-recycling-accounting' = (Join-Path $RepoRoot 'tests/test_living_recycling.gd')
        'living-hidden-publication' = (Join-Path $RepoRoot 'tests/test_living_publication.gd')
        'field-compositing-contracts' = (Join-Path $RepoRoot 'tests/test_field_compositing.gd')
        'replay-control-locks' = (Join-Path $RepoRoot 'tests/test_replay_controls.gd')
        'timeline-bounded-setup' = (Join-Path $RepoRoot 'tests/test_phenomena_timeline_setup.gd')
        'phenomena-hidden-publication' = (Join-Path $RepoRoot 'tests/test_phenomena_visibility.gd')
        'portable-timeline-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_timeline.gd')
        'living-habitat-contracts' = (Join-Path $RepoRoot 'tests/test_living_habitat.gd')
        'scene-library-contracts' = (Join-Path $RepoRoot 'tests/test_scene_library.gd')
        'scene-clock-boundary-contracts' = (Join-Path $RepoRoot 'tests/test_scene_clock_bounds.gd')
        'particle-time-accounting' = (Join-Path $RepoRoot 'tests/test_particle_time_accounting.gd')
        'exact-source-byte-validation' = (Join-Path $RepoRoot 'tests/test_source_exact_encoding.gd')
        'timeline-background-import' = (Join-Path $RepoRoot 'tests/test_timeline_import.gd')
        'performance-receipt-contracts' = (Join-Path $RepoRoot 'tests/test_frame_recorder.gd')
        'timeline-import-world-hold' = (Join-Path $RepoRoot 'tests/test_import_world_hold.gd')
        'timeline-verification-status' = (Join-Path $RepoRoot 'tests/test_timeline_verification.gd')
        'verified-export-contracts' = (Join-Path $RepoRoot 'tests/test_verified_exports.gd')
        'screenshot-write-contracts' = (Join-Path $RepoRoot 'tests/test_screenshot_write.gd')
        'timeline-replay-preparation' = (Join-Path $RepoRoot 'tests/test_timeline_replay_check.gd')
        'timeline-life-control-ownership' = (Join-Path $RepoRoot 'tests/test_timeline_life_controls.gd')
        'authored-restore-publication' = (Join-Path $RepoRoot 'tests/test_authored_restore_publication.gd')
        'phenomena-edit-feedback' = (Join-Path $RepoRoot 'tests/test_phenomena_edit_feedback.gd')
        'capture-audit-contracts' = (Join-Path $RepoRoot 'tests/test_capture_audit.gd')
        'phenomena-compositing-contracts' = (Join-Path $RepoRoot 'tests/test_phenomena_compositing.gd')
        'filament-contracts' = 'res://rendering/filaments/verify_filaments.gd'
        'optical-contracts' = 'res://rendering/optical/verify_optical.gd'
    }
    foreach ($Test in $Tests.GetEnumerator()) {
        Invoke-Checked -Name $Test.Key -Executable $Editor -Arguments @('--headless', '--path', (Join-Path $RepoRoot 'app'), '--script', $Test.Value)
    }
    $SourcePlatformPrefix = Join-Path $Evidence 'source-timeline-platform'
    Invoke-Checked -Name 'source-timeline-platform-witness' -Executable $Editor -Arguments @(
        '--headless', '--path', (Join-Path $RepoRoot 'app'), '--script',
        (Join-Path $RepoRoot 'tests/test_timeline_cross_platform.gd'), '--', "--output-prefix=$SourcePlatformPrefix"
    )
    $Qualification.timeline_platform_source = Get-Content -Raw ($SourcePlatformPrefix + '.json') | ConvertFrom-Json
    if ($Qualification.timeline_platform_source.compatibility_status -ne 'PASS') { throw 'Source timeline platform compatibility failed' }
    Invoke-Checked -Name 'source-binary64-exactness' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/verify_source_exact.py'), '--godot', $Editor,
        '--receipt', (Join-Path $Evidence 'source-binary64-exactness.json')
    )
    Invoke-Checked -Name 'source-profile-command-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_profile_cli.py'), '--engine', $Editor,
        '--output', (Join-Path $Evidence 'source-profile-command-contracts')
    )
    Invoke-Checked -Name 'source-authored-save-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_authored_save_limits.py'), '--normal-only', '--engine', $Editor,
        '--output', (Join-Path $Evidence 'source-authored-save-contracts')
    ) -TimeoutSeconds 300
    Invoke-Checked -Name 'capture-audit-write-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_capture_audit_write.py'), '--godot', $Editor,
        '--receipt', (Join-Path $Evidence 'capture-audit-write-contracts.json')
    )
    Write-TreeEvidence -Stage 'after-tests'
    Invoke-Checked -Name 'package' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tools/package_evaluator.py'), '--godot', $Editor,
        '--templates', [string]$Tools.paths.templates, '--source-sha', $SourceSha,
        '--output', (Join-Path $RepoRoot 'build'), '--skip-tests'
    ) -TimeoutSeconds 600

    $PackageReceipt = Get-Content -Raw (Join-Path $RepoRoot 'build/package-receipt.json') | ConvertFrom-Json
    $SourceTree = (git -C $RepoRoot rev-parse 'HEAD^{tree}').Trim()
    if ($PackageReceipt.build.source_sha -ne $SourceSha -or $PackageReceipt.build.tree_sha -ne $SourceTree) { throw 'Package source/tree identity mismatch' }
    $Archive = Join-Path $RepoRoot ('build/' + $PackageReceipt.archive)
    Assert-FileHash -Path $Archive -Expected $PackageReceipt.sha256
    Invoke-Checked -Name 'independent-package-inspection' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tools/verify_phenomena_package.py'), $Archive,
        '--source-sha', $SourceSha, '--tree-sha', $SourceTree,
        '--output', (Join-Path $Evidence 'independent-package-inspection.json')
    )
    $TestRoot = Join-Path $RepoRoot 'build/windows-test-copy'
    if (Test-Path $TestRoot) { Remove-Item -Recurse -Force $TestRoot }
    Expand-Archive -LiteralPath $Archive -DestinationPath $TestRoot
    $Payload = Join-Path $TestRoot 'Xenovection'
    $EmbeddedBuild = Get-Content -Raw (Join-Path $Payload 'BUILD.json') | ConvertFrom-Json
    if ($EmbeddedBuild.source_sha -ne $SourceSha -or $EmbeddedBuild.tree_sha -ne $SourceTree -or
        $EmbeddedBuild.mission -ne 'LIVING-WORLDS-RENAISSANCE-004') { throw 'Extracted BUILD identity mismatch' }
    $Qualification.embedded_build = $EmbeddedBuild
    $Qualification.source_tree = $SourceTree
    $PayloadHashes = Get-Content -Raw (Join-Path $Payload 'SHA256SUMS.json') | ConvertFrom-Json -AsHashtable
    foreach ($Relative in $PayloadHashes.Keys) {
        if ($Relative -match '(^|/)\.\.(/|$)' -or [System.IO.Path]::IsPathRooted($Relative)) { throw 'Invalid payload hash path' }
        Assert-FileHash -Path (Join-Path $Payload $Relative) -Expected $PayloadHashes[$Relative]
    }
    foreach ($Forbidden in @('vulkan-1.dll', 'vulkan_lvp.dll', 'opengl32.dll')) {
        if (Test-Path (Join-Path $Payload $Forbidden)) { throw "CI graphics shim leaked into owner package: $Forbidden" }
    }
    $Qualification.package = $PackageReceipt
    $Qualification.verified_payload_files = $PayloadHashes.Count
    # Only the disposable extracted test copy receives the CI software loader.
    Copy-Item -LiteralPath ([string]$Tools.paths.loader) -Destination (Join-Path $Payload 'vulkan-1.dll')
    # The Khronos loader intentionally ignores ICD environment overrides at high
    # Windows integrity. Hosted runneradmin uses that token. Use documented
    # software-driver discovery instead, restoring only our own registry value.
    # This is restricted to the disposable hosted CI machine, never owner setup.
    $Principal = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
    $Elevated = $Principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    $Qualification.runner_elevated = $Elevated
    $Qualification.icd_discovery = 'Explicit process environment'
    if ($Elevated) {
        if ($env:GITHUB_ACTIONS -ne 'true') { throw 'Elevated local execution is unsupported; run this harness without elevation.' }
        $DriverRegistryKey = [Microsoft.Win32.Registry]::LocalMachine.CreateSubKey('SOFTWARE\Khronos\Vulkan\Drivers', $true)
        $DriverRegistryName = [string]$Tools.paths.icd
        $DriverRegistryHadValue = $DriverRegistryKey.GetValueNames() -contains $DriverRegistryName
        if ($DriverRegistryHadValue) {
            $DriverRegistryPriorValue = $DriverRegistryKey.GetValue($DriverRegistryName)
            $DriverRegistryPriorKind = $DriverRegistryKey.GetValueKind($DriverRegistryName)
        }
        $DriverRegistryKey.SetValue($DriverRegistryName, 0, [Microsoft.Win32.RegistryValueKind]::DWord)
        $Qualification.icd_discovery = 'Temporary hosted-CI HKLM software-driver registration; restored in finally'
    }
    $env:VK_LOADER_DEBUG = 'error,warn,driver'
    Invoke-Checked -Name 'vulkan-preflight' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tools/prepare_runtime.py'), '--runtime', $Runtime,
        '--evidence', $Evidence, '--probe-vulkan'
    )
    $Application = Join-Path $Payload 'Xenovection.exe'
    $Graphics = @('--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan', '--audio-driver', 'Dummy', '--disable-vsync', '--windowed', '--resolution', '1000x650')
    Invoke-Checked -Name 'extracted-profile-command-contracts' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/test_profile_cli.py'), '--application', $Application,
        '--source-sha', $SourceSha, '--output', (Join-Path $Evidence 'extracted-profile-command-contracts')
    )
    Invoke-Checked -Name 'extracted-authored-save-contracts' -Executable 'python' -Arguments @(
        (Join-Path $Payload 'qualification/test_authored_save_limits.py'), '--normal-only', '--application', $Application,
        '--source-sha', $SourceSha, '--output', (Join-Path $Evidence 'extracted-authored-save-contracts')
    ) -TimeoutSeconds 300
    $Qualification.authored_save_contracts = Get-Content -Raw (Join-Path $Evidence 'extracted-authored-save-contracts/authored-save-limits.json') | ConvertFrom-Json
    if ($Qualification.authored_save_contracts.status -ne 'PASS' -or $Qualification.authored_save_contracts.checks -lt 189) { throw 'Extracted authored-save contract receipt is incomplete' }
    $Qualification.script_custody = Get-Content -Raw (Join-Path $Payload 'qualification/SOURCE.json') | ConvertFrom-Json -AsHashtable
    foreach ($Entry in $Qualification.script_custody.Values) {
        Assert-FileHash -Path (Join-Path $RepoRoot $Entry.source_path) -Expected $Entry.sha256
    }
    $Qualification.fixture_custody = Get-Content -Raw (Join-Path $Payload 'qualification/FIXTURES.json') | ConvertFrom-Json -AsHashtable
    foreach ($Entry in $Qualification.fixture_custody.Values) {
        Assert-FileHash -Path (Join-Path $RepoRoot $Entry.source_path) -Expected $Entry.sha256
    }
    # Every core contract also runs from the independently extracted executable.
    # These are exact copied scripts from the committed source, not substitutes.
    foreach ($Script in @('test_core.gd', 'test_integration.gd', 'test_matter.gd', 'test_synth.gd',
        'test_ecology.gd', 'test_compositions.gd', 'test_matter_optics.gd', 'test_convergence_ecology.gd',
        'test_convergence.gd', 'test_phenomena_fields.gd', 'test_phenomena_life.gd', 'test_phenomena_optics.gd',
        'test_phenomena.gd', 'test_phenomena_strokes.gd', 'test_field_sampling.gd', 'test_conservative_flux.gd',
        'test_cached_world.gd', 'test_living_recycling.gd', 'test_living_publication.gd', 'test_field_compositing.gd', 'test_replay_controls.gd', 'test_phenomena_timeline_setup.gd', 'test_phenomena_visibility.gd', 'test_phenomena_timeline.gd', 'test_living_habitat.gd',
        'test_scene_library.gd', 'test_scene_clock_bounds.gd', 'test_phenomena_compositing.gd',
        'test_particle_time_accounting.gd', 'test_source_exact_encoding.gd', 'test_timeline_import.gd', 'test_frame_recorder.gd', 'test_import_world_hold.gd',
        'test_timeline_verification.gd', 'test_verified_exports.gd', 'test_screenshot_write.gd',
        'test_timeline_replay_check.gd', 'test_timeline_life_controls.gd', 'test_authored_restore_publication.gd', 'test_phenomena_edit_feedback.gd', 'test_capture_audit.gd',
        'verify_filaments.gd', 'verify_optical.gd')) {
        $ScriptTimeout = $(if ($Script -eq 'test_core.gd') { 60 } else { 600 })
        Invoke-ExtractedScript -Name ('extracted-' + $Script.Replace('.gd', '')) -ScriptName $Script -TimeoutSeconds $ScriptTimeout
    }
    $ExtractedPlatformPrefix = Join-Path $Evidence 'extracted-timeline-platform'
    Invoke-ExtractedScript -Name 'extracted-timeline-platform-witness' -ScriptName 'test_timeline_cross_platform.gd' -UserArguments @(
        "--output-prefix=$ExtractedPlatformPrefix"
    )
    $Qualification.timeline_platform_extracted = Get-Content -Raw ($ExtractedPlatformPrefix + '.json') | ConvertFrom-Json
    if ($Qualification.timeline_platform_extracted.compatibility_status -ne 'PASS') { throw 'Extracted timeline platform compatibility failed' }
    Invoke-ExtractedScript -Name 'extracted-full-resource-soak' -ScriptName 'test_soak.gd' -UserArguments @(
        "--receipt=$(Join-Path $Evidence 'extracted-soak.json')"
    ) -TimeoutSeconds 900
    Invoke-ExtractedScript -Name 'extracted-phenomena-ten-minute-soak' -ScriptName 'soak_phenomena.gd' -UserArguments @(
        "--receipt=$(Join-Path $Evidence 'phenomena-soak.json')"
    ) -TimeoutSeconds 1200
    $Qualification.phenomena_soak = Get-Content -Raw (Join-Path $Evidence 'phenomena-soak.json') | ConvertFrom-Json
    if ($Qualification.phenomena_soak.status -ne 'PASS') { throw 'Renaissance persistence soak failed' }
    Invoke-ExtractedScript -Name 'extracted-living-world-unassisted-soak' -ScriptName 'soak_phenomena.gd' -UserArguments @(
        '--living-world-unassisted', "--receipt=$(Join-Path $Evidence 'living-world-unassisted-soak.json')"
    ) -TimeoutSeconds 1200
    $Qualification.living_world_unassisted_soak = Get-Content -Raw (Join-Path $Evidence 'living-world-unassisted-soak.json') | ConvertFrom-Json
    if ($Qualification.living_world_unassisted_soak.status -ne 'PASS' -or -not $Qualification.living_world_unassisted_soak.unassisted) { throw 'Unassisted living-world persistence soak failed' }
    $ExtractedBits = Join-Path $Evidence 'extracted-source-f64.bin'
    Invoke-ExtractedScript -Name 'extracted-source-export' -ScriptName 'export_source_bits.gd' -UserArguments @(
        "--output=$ExtractedBits"
    )
    Invoke-Checked -Name 'extracted-source-binary64-exactness' -Executable 'python' -Arguments @(
        (Join-Path $RepoRoot 'tests/verify_source_exact.py'), '--bits', $ExtractedBits,
        '--receipt', (Join-Path $Evidence 'extracted-source-binary64-exactness.json')
    )
    Assert-FileHash -Path (Join-Path $Payload 'data/synthetic_foundry.json') -Expected $EmbeddedBuild.specimen_sha256
    # New material/interaction gates run first so a meaningful new shader or
    # authoring failure is diagnosed before the expensive scene populations.
    $ProbeMinimumChecks = @{ timeline_status = 12; timeline_record_reset = 11; help_screenshot = 17; pointer_cancel = 47 }
    foreach ($Probe in @('scene_browser', 'scene_browser_keyboard', 'help_screenshot', 'pointer_cancel', 'timeline', 'timeline_import', 'timeline_replay_check', 'timeline_status', 'timeline_record_reset', 'phenomena', 'material', 'spatial_ecology', 'convergence')) {
        $ProbePrefix = Join-Path $Evidence ('gui-' + $Probe)
        $ProbeLog = $ProbePrefix + '-engine.log'
        Invoke-ExtractedScript -Name ('extracted-graphical-' + $Probe) -ScriptName ('gui_' + $Probe + '_probe.gd') -EngineArguments (
            $Graphics + @('--log-file', $ProbeLog)
        ) -UserArguments @("--output-prefix=$ProbePrefix") -TimeoutSeconds 600 -EngineLog $ProbeLog
        $ProbeReceipt = Get-Content -Raw ($ProbePrefix + '.json') | ConvertFrom-Json
        $MinimumChecks = $(if ($ProbeMinimumChecks.ContainsKey($Probe)) { $ProbeMinimumChecks[$Probe] } else { 15 })
        if ($ProbeReceipt.status -ne 'PASS' -or $ProbeReceipt.checks -lt $MinimumChecks) {
            throw "Incomplete graphical interoperability receipt: $Probe"
        }
    }
    $HabitatWitness = Join-Path $Evidence 'living-habitat-witness'
    $HabitatLog = Join-Path $Evidence 'living-habitat-witness-engine.log'
    Invoke-ExtractedScript -Name 'extracted-living-habitat-graphics' -ScriptName 'test_living_habitat.gd' -EngineArguments (
        $Graphics + @('--log-file', $HabitatLog)
    ) -UserArguments @('--habitat-graphics', "--habitat-capture-dir=$HabitatWitness") -TimeoutSeconds 600 -EngineLog $HabitatLog
    $HabitatReceipt = Get-Content -Raw (Join-Path $HabitatWitness 'habitat-graphics.json') | ConvertFrom-Json
    if ($HabitatReceipt.driver -ne 'vulkan' -or $HabitatReceipt.resource_responses.Count -ne 4 -or
        $HabitatReceipt.scar_response.changed -le 250 -or $HabitatReceipt.scar_outside_mean_error -ge 0.0001) {
        throw 'Living habitat graphical witness incomplete'
    }
    $Qualification.living_habitat_witness = $HabitatReceipt
    $CompositingWitness = Join-Path $Evidence 'field-compositing-witness'
    $CompositingLog = Join-Path $Evidence 'field-compositing-witness-engine.log'
    Invoke-ExtractedScript -Name 'extracted-field-compositing-graphics' -ScriptName 'test_field_compositing.gd' -EngineArguments (
        $Graphics + @('--log-file', $CompositingLog)
    ) -UserArguments @('--field-compositing-graphics', "--field-compositing-output=$CompositingWitness") -TimeoutSeconds 600 -EngineLog $CompositingLog
    $CompositingReceipt = Get-Content -Raw (Join-Path $CompositingWitness 'field-compositing.json') | ConvertFrom-Json
    if ($CompositingReceipt.renderer -ne 'forward_plus' -or $CompositingReceipt.round_trips.Count -ne 3 -or
        $CompositingReceipt.adverse_order_response.changed -le 1000) {
        throw 'Pressure surface compositing witness incomplete'
    }
    $Qualification.field_compositing_witness = $CompositingReceipt
    $LayerWitness = Join-Path $Evidence 'phenomena-compositing-witness'
    $LayerLog = Join-Path $Evidence 'phenomena-compositing-witness-engine.log'
    Invoke-ExtractedScript -Name 'extracted-phenomena-compositing-graphics' -ScriptName 'test_phenomena_compositing.gd' -EngineArguments (
        $Graphics + @('--log-file', $LayerLog)
    ) -UserArguments @('--compositing-graphics', "--compositing-output=$LayerWitness") -TimeoutSeconds 600 -EngineLog $LayerLog
    $LayerReceipt = Get-Content -Raw (Join-Path $LayerWitness 'phenomena-compositing.json') | ConvertFrom-Json
    if (-not $LayerReceipt.graphical_qualification -or $LayerReceipt.renderer -ne 'forward_plus' -or
        $LayerReceipt.scenes.Count -ne 2 -or $LayerReceipt.checks -lt 84 -or $LayerReceipt.failures.Count -ne 0) {
        throw 'Full phenomenon compositing witness incomplete'
    }
    $Qualification.phenomena_compositing_witness = $LayerReceipt
    $OpticalWitness = Join-Path $Evidence 'phenomena-optical-witness'
    $OpticalWitnessLog = Join-Path $Evidence 'phenomena-optical-witness-engine.log'
    Invoke-ExtractedScript -Name 'extracted-phenomena-optical-coupling' -ScriptName 'test_phenomena_optics.gd' -EngineArguments (
        $Graphics + @('--log-file', $OpticalWitnessLog)
    ) -UserArguments @('--optical-graphics', "--optical-capture-dir=$OpticalWitness") -TimeoutSeconds 600 -EngineLog $OpticalWitnessLog
    $OpticalReceipt = Get-Content -Raw (Join-Path $OpticalWitness 'optical-graphics.json') | ConvertFrom-Json
    if ($OpticalReceipt.driver -ne 'vulkan' -or $OpticalReceipt.captures -ne 12 -or
        $OpticalReceipt.changed_pixels[0] -lt 1000 -or $OpticalReceipt.changed_pixels[1] -ne 0 -or
        $OpticalReceipt.opaque_foreground_difference -ge 0.01 -or
        $OpticalReceipt.adaptive_foreground_difference -ge 0.01 -or
        $OpticalReceipt.adaptive_mean_channel_difference -ge 0.035 -or
        $OpticalReceipt.adaptive_return_mean_channel_difference -ge 0.005) {
        throw 'Extracted optical field-coupling/depth witness failed'
    }
    $Qualification.phenomena_optical_witness = $OpticalReceipt
    $RecorderWitness = Join-Path $Evidence 'frame-recorder-witness'
    $RecorderLog = Join-Path $Evidence 'frame-recorder-witness-engine.log'
    Invoke-ExtractedScript -Name 'extracted-performance-presentation-graphics' -ScriptName 'test_frame_recorder.gd' -EngineArguments (
        $Graphics + @('--log-file', $RecorderLog)
    ) -UserArguments @('--recorder-graphics', "--recorder-output=$RecorderWitness") -TimeoutSeconds 300 -EngineLog $RecorderLog
    $RecorderReceipt = Get-Content -Raw (Join-Path $RecorderWitness 'frame-recorder-contracts.json') | ConvertFrom-Json
    if (-not $RecorderReceipt.graphical_qualification -or $RecorderReceipt.checks -lt 21 -or
        $RecorderReceipt.failures.Count -ne 0 -or $RecorderReceipt.observations.Count -ne 2) {
        throw 'Performance presentation witness incomplete'
    }
    $Qualification.performance_presentation_witness = $RecorderReceipt
    # Exercise the actual new owner console/PowerShell path with its original
    # 600-frame workload. Hosted Windows has no usable audio endpoint, so this
    # invocation explicitly selects Dummy; normal owner launch defaults remain.
    # The source archive remains unchanged; these files are
    # created only inside the disposable extracted test copy and retained below.
    $OwnerNativeRoot = Join-Path $Payload 'owner-performance'
    try {
        Invoke-Checked -Name 'extracted-owner-this-pc-profile' -Executable 'powershell.exe' -Arguments @(
            '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $Payload 'Profile-Owner.ps1'),
            '-Suite', 'This-PC', '-TimeoutSeconds', '900', '-DummyAudio'
        ) -TimeoutSeconds 960
    }
    finally {
        if (Test-Path -LiteralPath $OwnerNativeRoot) {
            Copy-Item -LiteralPath $OwnerNativeRoot -Destination (Join-Path $Evidence 'owner-native-this-pc') -Recurse -Force
        }
    }
    $OwnerNativeRuns = @(Get-ChildItem -LiteralPath $OwnerNativeRoot -Directory -Filter 'run-*')
    if ($OwnerNativeRuns.Count -ne 1) { throw 'Owner native qualification did not create exactly one fresh run' }
    $OwnerNativeReceipt = Get-Content -Raw (Join-Path $OwnerNativeRuns[0].FullName 'status.json') | ConvertFrom-Json
    if ($OwnerNativeReceipt.status -ne 'PASS' -or $OwnerNativeReceipt.jobs.Count -ne 1 -or
        $OwnerNativeReceipt.jobs[0].measurement.samples -ne 600 -or
        -not $OwnerNativeReceipt.dummy_audio_requested -or $OwnerNativeReceipt.audio_driver_requested -ne 'Dummy' -or
        $OwnerNativeReceipt.build.source_sha -ne $SourceSha) { throw 'Owner native production profile incomplete' }
    $Qualification.owner_native_profile = $OwnerNativeReceipt
    $FieldPrefix = Join-Path $Evidence 'phenomena-field-response'
    $FieldLog = Join-Path $Evidence 'phenomena-field-response-engine.log'
    Invoke-ExtractedScript -Name 'extracted-phenomena-field-response' -ScriptName 'test_phenomena_fields.gd' -EngineArguments (
        $Graphics + @('--log-file', $FieldLog)
    ) -UserArguments @('--field-visual', "--output-prefix=$FieldPrefix") -TimeoutSeconds 600 -EngineLog $FieldLog
    $FieldReceipt = Get-Content -Raw ($FieldPrefix + '.json') | ConvertFrom-Json
    if ($FieldReceipt.failures.Count -ne 0 -or $FieldReceipt.scenes.Count -ne 4 -or $FieldReceipt.renderer -ne 'forward_plus') {
        throw 'Extracted field disturbance/evolution/CHAOS witness failed'
    }
    $Qualification.phenomena_field_witness = $FieldReceipt
    Invoke-Checked -Name 'filament-vulkan-buffer-roundtrip' -Executable ([string]$Tools.paths.godot) -Arguments (
        $Graphics + @('--path', (Join-Path $RepoRoot 'app'), '--script', 'res://rendering/filaments/verify_filaments.gd', '--log-file', (Join-Path $Evidence 'filament-vulkan-engine.log'))
    ) -EngineLog (Join-Path $Evidence 'filament-vulkan-engine.log')

    foreach ($Preset in @('scientific', 'filaments', 'optical', 'hybrid', 'membrane', 'stress', 'flow', 'optical_dichroic', 'optical_weather', 'optical_lens', 'optical_garden', 'optical_microfibres', 'optical_ecosystem')) {
        $ProfilePath = Join-Path $Evidence ($Preset + '.json')
        $CapturePath = Join-Path $Evidence ($Preset + '.png')
        $EngineLog = Join-Path $Evidence ($Preset + '-engine.log')
        $SceneTimeout = $(if ($Preset -eq 'stress') { 480 } else { 240 })
        Invoke-Checked -Name ($Preset + '-playable-vulkan') -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--preset=$Preset", '--hide-panel',
                '--warmup=60', '--profile-frames=60', "--profile=$ProfilePath",
                '--capture-frame=45', "--capture=$CapturePath")
        ) -TimeoutSeconds $SceneTimeout -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        $Dimensions = Read-PngDimensions -Path $CapturePath
        $VSyncFallback = (Get-Content -Raw -LiteralPath $EngineLog) -match 'Falling back to V-Sync mode Enabled'
        if ($Profile.render_target_pixels[0] -ne $Dimensions[0] -or $Profile.render_target_pixels[1] -ne $Dimensions[1]) {
            throw "Rendered pixel dimensions disagree with the profile: $Preset"
        }
        if ($Profile.platform.os -ne 'Windows' -or $Profile.platform.headless -or
            $Profile.platform.driver -ne 'vulkan' -or $Profile.platform.rendering_method -ne 'forward_plus' -or
            -not $Profile.platform.software_device) { throw "Unexpected graphics platform in $Preset" }
        if ($Profile.samples -lt 60 -or $Profile.draw_calls_3d -lt 1 -or $Profile.wall_frame.p50_ms -le 0 -or
            -not $Profile.source_unchanged -or $Profile.build.source_sha -ne $SourceSha -or $Profile.preset -ne $Preset) {
            throw "Incomplete or inconsistent packaged execution: $Preset"
        }
        if ($Preset -eq 'flow') {
            if ($Profile.source.source_id -ne 'xenovection-spatial-flow-v1' -or $Profile.source.node_count -ne 4608 -or $Profile.source.edge_count -ne 6144) {
                throw 'Packaged spatial-flow source identity or topology is incorrect'
            }
        } elseif ($Preset -eq 'stress') {
            if ($Profile.source.source_id -ne 'found-002-synthetic-96' -or $Profile.source.node_count -ne 576 -or
                $Profile.source.edge_count -ne 46080 -or $Profile.source.historical_custody_verified -or
                $Profile.filaments.primary_edges -ne 46080 -or $Profile.filaments.segments_per_strand -ne 16) {
                throw 'Packaged dense-interference source or authored stress workload is incorrect'
            }
        } elseif ($Profile.source.revision -ne ('sha256:' + $PackageReceipt.build.specimen_sha256) -or
            -not $Profile.source.historical_custody_verified -or $Profile.source.node_count -ne 288 -or $Profile.source.edge_count -ne 11520) {
            throw "Packaged historical source identity or topology is incorrect: $Preset"
        }
        if ($Preset -eq 'scientific' -and (-not $Profile.scientific -or $Profile.filaments.secondary_fibres -ne 0 -or
            $Profile.filaments.primary_edges -ne 11520 -or $Profile.filaments.segments_per_strand -ne 1 -or
            $Profile.optical.optical_visible -or $Profile.optical.sky_visible)) {
            throw 'Scientific profile did not expose exact primary topology with decorative passes disabled'
        }
        if ((@('filaments', 'flow') -contains $Preset) -and $Profile.filaments.secondary_fibres -lt 1) {
            throw "Kinetic preset has no decorative fibre pass: $Preset"
        }
        if ((@('optical', 'hybrid', 'membrane') -contains $Preset) -and (-not $Profile.optical.optical_visible -or
            $Profile.optical.proxy_source_edges -ne $Profile.selection.edge_ids.Count)) {
            throw "Materialised proxy lost selected source membership: $Preset"
        }
        if ($Preset -eq 'membrane' -and -not $Profile.optical.surface_translucent) {
            throw 'Membrane qualification did not exercise the alpha material variant'
        }
        if ($Preset.StartsWith('optical_') -and (-not $Profile.optical.optical_visible -or
            $Profile.optical.optical_matter_mix -lt 0.99 -or $Profile.optical.proxy_source_edges -ne $Profile.selection.edge_ids.Count)) {
            throw "Optical demonstrator did not exercise its authored material and source selection: $Preset"
        }
        if ($Preset -eq 'optical_lens' -and -not $Profile.optical.refraction_screen_copy_active) {
            throw 'Liquid Lens did not exercise screen-copy refraction'
        }
        if ((@('optical_dichroic', 'optical_garden', 'optical_ecosystem') -contains $Preset) -and $Profile.optical.secondary_film_draws -ne 1) {
            throw "Layered optical scene did not render its second film: $Preset"
        }
        $Qualification.scenes += [ordered]@{
            preset = $Preset; status = 'EXECUTED'; capture = (Split-Path -Leaf $CapturePath)
            capture_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
            capture_dimensions = $Dimensions; profile = (Split-Path -Leaf $ProfilePath)
            samples = $Profile.samples; device = $Profile.platform.device
            presentation = $(if ($VSyncFallback) { 'VSync Enabled: driver fallback despite Disabled request' } else { 'Disabled requested; no driver fallback reported' })
            wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            draw_calls_3d = $Profile.draw_calls_3d; visible_strands = $Profile.filaments.visible_strands
            source_unchanged = $Profile.source_unchanged
        }
    }
    # SYNTH-002 source GUI input probe and exact extracted-package patch profiles.
    $GuiPrefix = Join-Path $Evidence 'synth-gui'
    Invoke-ExtractedScript -Name 'synth-graphical-input' -ScriptName 'gui_synth_probe.gd' -EngineArguments (
        $Graphics + @('--log-file', (Join-Path $Evidence 'synth-gui-engine.log'))
    ) -UserArguments @("--output-prefix=$GuiPrefix") -TimeoutSeconds 300 -EngineLog (Join-Path $Evidence 'synth-gui-engine.log')
    $null = Read-PngDimensions -Path ($GuiPrefix + '.png')
    $Qualification.synth_patches = @()
    $PatchNames = @('Vortex Conductor', 'Weather Instrument', 'Filament Sequencer', 'Spectral Layers', 'Autonomous Organism', 'XY Morphosis')
    $PatchPresets = @('flow', 'membrane', 'filaments', 'optical', 'hybrid', 'membrane')
    for ($Index = 1; $Index -le 6; $Index++) {
        $ProfilePath = Join-Path $Evidence ("synth-$Index.json")
        $CapturePath = Join-Path $Evidence ("synth-$Index.png")
        $EngineLog = Join-Path $Evidence ("synth-$Index-engine.log")
        $Frames = $(if ($Index -eq 6) { 600 } else { 90 })
        $Clock = [System.Diagnostics.Stopwatch]::StartNew()
        Invoke-Checked -Name ("synth-$Index-packaged") -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--patch-example=$Index", '--hide-panel',
                '--warmup=60', "--profile-frames=$Frames", "--profile=$ProfilePath", '--capture-frame=45', "--capture=$CapturePath")
        ) -TimeoutSeconds 480 -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        $Dimensions = Read-PngDimensions -Path $CapturePath
        if ($Profile.build.source_sha -ne $SourceSha -or $Profile.preset -ne $PatchPresets[$Index - 1] -or
            -not $Profile.source_unchanged -or -not $Profile.synthesis.active -or $Profile.synthesis.fixed_ticks -lt 1 -or
            $Profile.synthesis.route_count -lt 1 -or $Profile.synthesis.samples -lt 1 -or $Profile.samples -lt $Frames -or
            $Profile.platform.headless -or $Profile.platform.driver -ne 'vulkan' -or -not $Profile.platform.software_device) {
            throw "Incomplete packaged synthesis profile: $Index"
        }
        $Qualification.synth_patches += [ordered]@{
            name = $PatchNames[$Index - 1]; preset = $Profile.preset; source_sha = $Profile.build.source_sha
            capture = (Split-Path -Leaf $CapturePath); capture_dimensions = $Dimensions
            capture_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
            profile = (Split-Path -Leaf $ProfilePath); samples = $Profile.samples
            execution_wall_seconds = [Math]::Round($Clock.Elapsed.TotalSeconds, 3)
            wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            graph = $Profile.synthesis; device = $Profile.platform.device
        }
    }
    # A real input route test on the same source and pinned graphics stack.
    $GuiLog = Join-Path $Evidence 'gui-input-engine.log'
    $GuiPrefix = Join-Path $Evidence 'gui-input'
    Invoke-ExtractedScript -Name 'graphical-input' -ScriptName 'gui_input_probe.gd' -EngineArguments (
        $Graphics + @('--log-file', $GuiLog)
    ) -UserArguments @("--output-prefix=$GuiPrefix") -TimeoutSeconds 480 -EngineLog $GuiLog
    foreach ($Preset in @('nursery','garden','living','films','condensation','ecosystem')) {
        $ProfilePath = Join-Path $Evidence ($Preset + '.json')
        $CapturePath = Join-Path $Evidence ($Preset + '.png')
        $EngineLog = Join-Path $Evidence ($Preset + '-engine.log')
        Invoke-Checked -Name ($Preset + '-procedural-vulkan') -Executable $Application -Arguments (
            $Graphics + @('--log-file',$EngineLog,'--',"--preset=$Preset",'--hide-panel',
                '--warmup=45','--profile-frames=60',"--profile=$ProfilePath",
                '--capture-frame=30',"--capture=$CapturePath")
        ) -TimeoutSeconds 300 -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        $Dimensions = Read-PngDimensions -Path $CapturePath
        if ($Profile.preset -ne $Preset -or $Profile.build.source_sha -ne $SourceSha -or
            -not $Profile.source_unchanged -or -not $Profile.matter.active -or -not $Profile.matter.visible -or
            $Profile.matter.regions.Count -ne 3 -or $Profile.draw_calls_3d -lt 1 -or $Profile.samples -lt 60 -or
            $Profile.platform.os -ne 'Windows' -or $Profile.platform.headless -or
            $Profile.platform.driver -ne 'vulkan' -or $Profile.platform.rendering_method -ne 'forward_plus' -or
            -not $Profile.platform.software_device -or
            $Profile.render_target_pixels[0] -ne $Dimensions[0] -or $Profile.render_target_pixels[1] -ne $Dimensions[1]) {
            throw "Incomplete procedural packaged execution: $Preset"
        }
        $Qualification.scenes += [ordered]@{
            preset=$Preset; status='EXECUTED'; capture=(Split-Path -Leaf $CapturePath)
            capture_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
            capture_dimensions=$Dimensions; profile=(Split-Path -Leaf $ProfilePath)
            samples=$Profile.samples; device=$Profile.platform.device
            wall_p50_ms=$Profile.wall_frame.p50_ms; wall_p95_ms=$Profile.wall_frame.p95_ms
            draw_calls_3d=$Profile.draw_calls_3d; generated_regions=$Profile.matter.regions
        }
    }
    # Isolate the cost of the generated layer on the identical dense scene.
    $DisabledProfile = Join-Path $Evidence 'ecosystem-disabled.json'
    $DisabledLog = Join-Path $Evidence 'ecosystem-disabled-engine.log'
    Invoke-Checked -Name 'ecosystem-disabled' -Executable $Application -Arguments (
        $Graphics + @('--log-file',$DisabledLog,'--','--preset=ecosystem','--hide-panel','--no-matter',
            '--warmup=45','--profile-frames=60',"--profile=$DisabledProfile")
    ) -TimeoutSeconds 240 -EngineLog $DisabledLog
    $Disabled = Get-Content -Raw $DisabledProfile | ConvertFrom-Json
    if ($Disabled.matter.visible -or $Disabled.samples -lt 60 -or $Disabled.build.source_sha -ne $SourceSha) {
        throw 'Effect-disabled comparison did not suppress the procedural layer'
    }
    $Qualification.effect_disabled = 'ecosystem-disabled.json'
    # Additional views and effect-disabled comparison from the extracted executable.
    $Qualification.comparisons = @()
    foreach ($Preset in @('optical_dichroic','optical_weather','optical_lens','optical_garden','optical_microfibres','optical_ecosystem')) {
        $CapturePath = Join-Path $Evidence ($Preset + '-close.png')
        $ProfilePath = Join-Path $Evidence ($Preset + '-close.json')
        $EngineLog = Join-Path $Evidence ($Preset + '-close-engine.log')
        Invoke-Checked -Name ($Preset + '-close') -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--preset=$Preset", '--hide-panel', '--close-optics',
                '--warmup=45', '--profile-frames=15', "--profile=$ProfilePath", '--capture-frame=30', "--capture=$CapturePath")
        ) -TimeoutSeconds 240 -EngineLog $EngineLog
        $Dimensions = Read-PngDimensions -Path $CapturePath
        $CloseProfile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        if ($CloseProfile.build.source_sha -ne $SourceSha -or $CloseProfile.build.tree_sha -ne $SourceTree -or
            $CloseProfile.preset -ne $Preset -or $CloseProfile.samples -lt 15 -or -not $CloseProfile.source_unchanged -or
            $CloseProfile.platform.driver -ne 'vulkan' -or $CloseProfile.platform.rendering_method -ne 'forward_plus') {
            throw "Incomplete or misidentified optical close view: $Preset"
        }
        $Qualification.comparisons += [ordered]@{preset=$Preset; mode='close'; capture=(Split-Path -Leaf $CapturePath);
            capture_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant(); dimensions=$Dimensions;
            profile=(Split-Path -Leaf $ProfilePath)}
    }
    foreach ($Preset in @('optical_weather','optical_lens','optical_garden','optical_ecosystem')) {
        $CapturePath = Join-Path $Evidence ($Preset + '-legacy.png')
        $ProfilePath = Join-Path $Evidence ($Preset + '-legacy.json')
        $EngineLog = Join-Path $Evidence ($Preset + '-legacy-engine.log')
        Invoke-Checked -Name ($Preset + '-legacy') -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--preset=$Preset", '--hide-panel', '--legacy-optics',
                '--warmup=60', '--profile-frames=60', "--profile=$ProfilePath", '--capture-frame=45', "--capture=$CapturePath")
        ) -TimeoutSeconds 240 -EngineLog $EngineLog
        $Dimensions = Read-PngDimensions -Path $CapturePath
        $Disabled = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        if ($Disabled.optical.optical_matter_mix -ne 0 -or $Disabled.optical.secondary_film_draws -ne 0 -or $Disabled.optical.refraction_screen_copy_active -or
            $Disabled.build.source_sha -ne $SourceSha -or $Disabled.build.tree_sha -ne $SourceTree -or
            $Disabled.preset -ne $Preset -or $Disabled.samples -lt 60 -or -not $Disabled.source_unchanged) {
            throw "Legacy comparison retained experimental optical passes: $Preset"
        }
        $Qualification.comparisons += [ordered]@{preset=$Preset; mode='legacy-optics'; profile=(Split-Path -Leaf $ProfilePath);
            capture=(Split-Path -Leaf $CapturePath); capture_dimensions=$Dimensions;
            capture_sha256=(Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant();
            wall_p50_ms=$Disabled.wall_frame.p50_ms; wall_p95_ms=$Disabled.wall_frame.p95_ms; draw_calls_3d=$Disabled.draw_calls_3d}
    }
    Invoke-ExtractedScript -Name 'ecology-graphical-input' -ScriptName 'gui_ecology_probe.gd' -EngineArguments (
        $Graphics + @('--log-file', (Join-Path $Evidence 'ecology-gui-engine.log'))
    ) -UserArguments @("--output-prefix=$(Join-Path $Evidence 'ecology-gui')") -EngineLog (Join-Path $Evidence 'ecology-gui-engine.log') -TimeoutSeconds 240
    $GuiReceipt = Get-Content -Raw (Join-Path $Evidence 'ecology-gui.json') | ConvertFrom-Json
    if ($GuiReceipt.status -ne 'PASS' -or $GuiReceipt.checks -lt 18) { throw 'Ecology graphical input receipt incomplete' }
    $Qualification.ecology_gui = $GuiReceipt
    $Qualification.ecology = @()
    for ($PresetIndex = 0; $PresetIndex -lt 6; $PresetIndex++) {
        $Name = "ecosystem-$PresetIndex"
        $ProfilePath = Join-Path $Evidence ($Name + '.json')
        $CapturePath = Join-Path $Evidence ($Name + '.png')
        $EngineLog = Join-Path $Evidence ($Name + '-engine.log')
        Invoke-Checked -Name ($Name + '-extracted-vulkan') -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--ecosystem=$PresetIndex", '--eco-steps=360',
                '--eco-clean', "--eco-profile=$ProfilePath", "--eco-capture=$CapturePath")
        ) -TimeoutSeconds 240 -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        $Dimensions = Read-PngDimensions -Path $CapturePath
        if ($Profile.build.source_sha -ne $SourceSha -or $Profile.ecology_schema -ne 'xenovection.ecology.observations.v1' -or
            $Profile.configuration.preset -ne $PresetIndex -or $Profile.simulation.tick -ne 360 -or
            $Profile.simulation.population -gt 192 -or $Profile.samples -lt 59 -or $Profile.wall_frame.p50_ms -le 0 -or
            $Profile.platform.os -ne 'Windows' -or $Profile.platform.headless -or
            $Profile.platform.driver -ne 'vulkan' -or $Profile.platform.rendering_method -ne 'forward_plus' -or
            -not $Profile.platform.software_device -or $Profile.digest -notmatch '^[0-9a-f]{64}$') {
            throw "Invalid extracted ecology profile: $Name"
        }
        if ($PresetIndex -eq 0 -and $Profile.simulation.segments -lt 1) { throw 'Mycelial topology missing' }
        if ($Profile.simulation.signal_mean -le 0) { throw "No shared signal in $Name" }
        $Qualification.ecology += [ordered]@{
            preset = $PresetIndex; status = 'EXECUTED'; capture = (Split-Path -Leaf $CapturePath)
            capture_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
            capture_dimensions = $Dimensions; profile = (Split-Path -Leaf $ProfilePath)
            ticks = $Profile.simulation.tick; population = $Profile.simulation.population
            segments = $Profile.simulation.segments; digest = $Profile.digest
            wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            mode = '360 fixed steps in batches of four; software rendering; not wall-clock ecology throughput'
        }
    }
    # Independent extracted control: disable the complete inter-organism interaction path.
    $Control = Join-Path $Evidence 'ecosystem-vortex-control.json'
    $ControlLog = Join-Path $Evidence 'ecosystem-vortex-control-engine.log'
    Invoke-Checked -Name 'ecosystem-vortex-interaction-disabled' -Executable $Application -Arguments (
        $Graphics + @('--log-file', $ControlLog, '--', '--ecosystem=1', '--eco-steps=360', '--eco-no-interactions', '--eco-clean', "--eco-profile=$Control")
    ) -TimeoutSeconds 240 -EngineLog $ControlLog
    $Off = Get-Content -Raw $Control | ConvertFrom-Json
    $On = Get-Content -Raw (Join-Path $Evidence 'ecosystem-1.json') | ConvertFrom-Json
    if ($Off.build.source_sha -ne $SourceSha -or $Off.simulation.tick -ne 360 -or $Off.configuration.interactions -or
        $Off.simulation.signal_mean -ne 0 -or $Off.simulation.queries -ne 0 -or
        $Off.spatial_digest -eq $On.spatial_digest) { throw 'Extracted vortex interaction control failed' }
    $Qualification.compositions = @()
    $Compositions = @('spectral_vortex', 'living_membrane', 'excitable_garden', 'condensation_instrument', 'light_terrarium', 'matter_orchestra')
    foreach ($Composition in $Compositions) {
        foreach ($View in @('overview', 'close')) {
            $Name = 'composition-' + $Composition + '-' + $View
            $ProfilePath = Join-Path $Evidence ($Name + '.json')
            $CapturePath = Join-Path $Evidence ($Name + '.png')
            $EngineLog = Join-Path $Evidence ($Name + '-engine.log')
            $Extra = @()
            if ($View -eq 'close') { $Extra += '--close-optics' }
            Invoke-Checked -Name $Name -Executable $Application -Arguments (
                $Graphics + @('--log-file', $EngineLog, '--', "--preset=composition.$Composition", '--hide-panel',
                    '--warmup=60', '--profile-frames=90', "--profile=$ProfilePath", '--capture-frame=45', "--capture=$CapturePath") + $Extra
            ) -TimeoutSeconds 480 -EngineLog $EngineLog
            $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
            $Dimensions = Read-PngDimensions -Path $CapturePath
            if ($Profile.build.source_sha -ne $SourceSha -or $Profile.build.tree_sha -ne $SourceTree -or
                $Profile.composition_id -ne "composition.$Composition" -or -not $Profile.source_unchanged -or
                -not $Profile.synthesis.active -or $Profile.synthesis.fixed_ticks -lt 1 -or
                $Profile.synthesis.missing_targets.Count -ne 0 -or -not $Profile.matter.active -or
                $Profile.samples -lt 90 -or $Profile.platform.headless -or
                $Profile.platform.driver -ne 'vulkan' -or $Profile.platform.rendering_method -ne 'forward_plus') {
                throw "Incomplete integrated composition execution: $Name"
            }
            $HasEcology = $Composition -in @('living_membrane', 'excitable_garden', 'light_terrarium', 'matter_orchestra')
            if ($HasEcology -and (-not $Profile.ecology.shared_bus -or $Profile.ecology.world_tick -lt 1 -or
                $Profile.spatial_ecology.organism_resources -lt 1 -or $Profile.ecology_digest -notmatch '^[0-9a-f]{64}$')) {
                throw "Integrated ecology representation did not execute: $Name"
            }
            $Qualification.compositions += [ordered]@{
                composition = $Profile.composition_id; view = $View; source_sha = $SourceSha; tree_sha = $SourceTree
                capture = (Split-Path -Leaf $CapturePath); capture_dimensions = $Dimensions
                capture_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
                profile = (Split-Path -Leaf $ProfilePath); graph = $Profile.synthesis
                ecology = $Profile.ecology; spatial = $Profile.spatial_ecology
                startup_usec = $Profile.startup_usec; scene_prepare_usec = $Profile.scene_prepare_usec
                wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            }
        }
    }
    # Generated matter and spatial ecology share the explicit global mix-zero contract.
    $NoOpticsPath = Join-Path $Evidence 'composition-orchestra-legacy-optics.json'
    $NoOpticsLog = Join-Path $Evidence 'composition-orchestra-legacy-optics-engine.log'
    Invoke-Checked -Name 'composition-orchestra-legacy-optics' -Executable $Application -Arguments (
        $Graphics + @('--log-file', $NoOpticsLog, '--', '--preset=composition.matter_orchestra', '--hide-panel', '--legacy-optics',
            '--warmup=60', '--profile-frames=90', "--profile=$NoOpticsPath",
            '--capture-frame=45', "--capture=$(Join-Path $Evidence 'composition-orchestra-legacy-optics.png')")
    ) -TimeoutSeconds 480 -EngineLog $NoOpticsLog
    $NoOptics = Get-Content -Raw $NoOpticsPath | ConvertFrom-Json
    if ($NoOptics.optical.optical_matter_mix -ne 0 -or $NoOptics.optical.refraction_screen_copy_active -or
        $NoOptics.build.source_sha -ne $SourceSha -or $NoOptics.samples -lt 90) {
        throw 'Integrated effect-disabled optical comparison failed'
    }
    # Renaissance scenes run from the extracted release application, with the
    # existing shared profiler. Captures precede measured frames.
    $Qualification.phenomena = @()
    $Phenomena = @('vortex_lattice','atmospheric_river','pressure_garden','dendritic_tide',
        'glass_mycelium','signal_prairie','colony_front','spectral_reef',
        'optical_bloom','fog_skeleton','defect_loom','luminous_estuary',
        'estuary_succession', 'membrane_cathedral', 'spectral_reefs', 'dormant_basin', 'vortex_orchard', 'breathing_expanse', 'lantern_marsh', 'scar_archipelago')
    foreach ($Phenomenon in $Phenomena) {
        $Name = 'phenomena-' + $Phenomenon
        $ProfilePath = Join-Path $Evidence ($Name + '.json')
        $CapturePath = Join-Path $Evidence ($Name + '.png')
        $EngineLog = Join-Path $Evidence ($Name + '-engine.log')
        Invoke-Checked -Name $Name -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', "--preset=phenomena.$Phenomenon", '--clean',
                '--warmup=60', '--profile-frames=90', "--profile=$ProfilePath", '--capture-frame=45', "--capture=$CapturePath")
        ) -TimeoutSeconds 480 -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        $Dimensions = Read-PngDimensions -Path $CapturePath
        if ($Profile.build.source_sha -ne $SourceSha -or $Profile.build.tree_sha -ne $SourceTree -or
            $Profile.composition_id -ne "phenomena.$Phenomenon" -or -not $Profile.source_unchanged -or
            -not $Profile.phenomena.active -or $Profile.phenomena.ticks -lt 1 -or
            $Profile.synthesis.missing_targets.Count -ne 0 -or $Profile.samples -lt 90 -or
            $Profile.platform.headless -or $Profile.platform.driver -ne 'vulkan' -or
            $Profile.platform.rendering_method -ne 'forward_plus') {
            throw "Incomplete renaissance execution: $Name"
        }
        $Qualification.phenomena += [ordered]@{
            id = $Profile.composition_id; source_sha = $SourceSha; tree_sha = $SourceTree
            capture = (Split-Path -Leaf $CapturePath); capture_dimensions = $Dimensions
            capture_sha256 = (Get-FileHash -Algorithm SHA256 -LiteralPath $CapturePath).Hash.ToLowerInvariant()
            profile = (Split-Path -Leaf $ProfilePath); state = $Profile.phenomena
            wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            draw_calls = $Profile.draw_calls_3d; application_update = $Profile.application_update
        }
    }
    # Keep field geometry and seeded simulation time identical. Only the optical
    # ray budget changes; Fog Skeleton has no film layers to confound this test.
    $Qualification.volume_tiers = @()
    foreach ($Tier in @(-1, 0, 1, 2)) {
        $Name = 'phenomena-volume-tier-' + $Tier
        $ProfilePath = Join-Path $Evidence ($Name + '.json')
        $EngineLog = Join-Path $Evidence ($Name + '-engine.log')
        $Extra = @()
        if ($Tier -eq -1) { $Extra += '--no-volume' }
        Invoke-Checked -Name $Name -Executable $Application -Arguments (
            $Graphics + @('--log-file', $EngineLog, '--', '--preset=phenomena.fog_skeleton', '--clean',
                '--tier=1', "--volume-tier=$([Math]::Max(0, $Tier))", '--phenomena-prewarm=120', '--hold-phenomena',
                '--warmup=30', '--profile-frames=90', "--profile=$ProfilePath") + $Extra
        ) -TimeoutSeconds 480 -EngineLog $EngineLog
        $Profile = Get-Content -Raw $ProfilePath | ConvertFrom-Json
        if ($Profile.samples -lt 90 -or $Profile.build.source_sha -ne $SourceSha -or
            $Profile.build.tree_sha -ne $SourceTree -or -not $Profile.source_unchanged -or
            $Profile.phenomena.ticks -ne 120 -or $Profile.phenomena.tier -ne 1 -or
            $Profile.platform.driver -ne 'vulkan' -or $Profile.platform.headless -or
            $Profile.phenomena.optical.film -or
            $Profile.phenomena.optical.tier -ne [Math]::Max(0, $Tier) -or
            ($Tier -eq -1 -and $Profile.phenomena.optical.volume)) {
            throw "Volume tier comparison failed: $Tier"
        }
        $Qualification.volume_tiers += [ordered]@{
            tier = $Tier; profile = (Split-Path -Leaf $ProfilePath)
            comparison_scope = 'Fixed full field topology and 120 shared ticks; only volume enabled/sample budget changes'
            wall_p50_ms = $Profile.wall_frame.p50_ms; wall_p95_ms = $Profile.wall_frame.p95_ms
            render_gpu = $Profile.render_gpu; state = $Profile.phenomena.optical
        }
    }
    # Compare the new adaptive path to the fixed 28-step reference in the
    # same workload, runner and exact application. Do not infer physical GPU speed.
    $AdaptivePath = Join-Path $Evidence 'phenomena-volume-adaptive.json'
    $AdaptiveLog = Join-Path $Evidence 'phenomena-volume-adaptive-engine.log'
    Invoke-Checked -Name 'phenomena-volume-adaptive' -Executable $Application -Arguments (
        $Graphics + @('--log-file', $AdaptiveLog, '--', '--preset=phenomena.fog_skeleton', '--clean',
            '--tier=1', '--volume-tier=1', '--phenomena-prewarm=120', '--hold-phenomena', '--adaptive-volume',
            '--warmup=30', '--profile-frames=90', "--profile=$AdaptivePath")
    ) -TimeoutSeconds 480 -EngineLog $AdaptiveLog
    $AdaptiveProfile = Get-Content -Raw $AdaptivePath | ConvertFrom-Json
    $FixedProfile = Get-Content -Raw (Join-Path $Evidence 'phenomena-volume-tier-1.json') | ConvertFrom-Json
    if ($AdaptiveProfile.samples -lt 90 -or $AdaptiveProfile.build.source_sha -ne $SourceSha -or
        $AdaptiveProfile.build.tree_sha -ne $SourceTree -or -not $AdaptiveProfile.source_unchanged -or
        $AdaptiveProfile.platform.driver -ne 'vulkan' -or $AdaptiveProfile.platform.headless -or
        -not $AdaptiveProfile.phenomena.optical.adaptive_sampling -or $FixedProfile.phenomena.optical.adaptive_sampling -or
        $AdaptiveProfile.phenomena.ticks -ne $FixedProfile.phenomena.ticks -or
        $AdaptiveProfile.phenomena.field.state_digest -ne $FixedProfile.phenomena.field.state_digest -or
        $AdaptiveProfile.phenomena.optical.raymarch_steps -ne $FixedProfile.phenomena.optical.raymarch_steps -or
        $AdaptiveProfile.phenomena.optical.fixed_steps -ne $FixedProfile.phenomena.optical.fixed_steps -or
        $AdaptiveProfile.phenomena.optical.history_mean -ne $FixedProfile.phenomena.optical.history_mean -or
        $AdaptiveProfile.phenomena.optical.history_peak -ne $FixedProfile.phenomena.optical.history_peak) {
        throw 'Adaptive comparison source, state or reference-budget mismatch'
    }
    $Qualification.adaptive_comparison = [ordered]@{
        fixed_profile = 'phenomena-volume-tier-1.json'
        adaptive_profile = 'phenomena-volume-adaptive.json'
        fixed_wall_p50_ms = $FixedProfile.wall_frame.p50_ms
        adaptive_wall_p50_ms = $AdaptiveProfile.wall_frame.p50_ms
        fixed_wall_p95_ms = $FixedProfile.wall_frame.p95_ms
        adaptive_wall_p95_ms = $AdaptiveProfile.wall_frame.p95_ms
        fixed_render_gpu = $FixedProfile.render_gpu
        adaptive_render_gpu = $AdaptiveProfile.render_gpu
        scope = 'Equal frozen state and ceiling on the same hosted software device; quality witness separate'
    }
    Invoke-ExtractedScript -Name 'graphical-capture-health' -ScriptName 'verify_captures.gd' -UserArguments @(
        '--opaque-compositing-controls', "--capture-directory=$Evidence",
        "--output=$(Join-Path $Evidence 'capture-health.json')"
    ) -TimeoutSeconds 180
    $Qualification.capture_health = Get-Content -Raw (Join-Path $Evidence 'capture-health.json') | ConvertFrom-Json
    Write-TreeEvidence -Stage 'after-complete-qualification'
    # The release archive must still be the same bytes after qualification.
    Assert-FileHash -Path $Archive -Expected $PackageReceipt.sha256
    $Qualification.status = 'PASS'
    $Qualification.visual_evidence = 'All inherited feature scenes, six integrated compositions at overview/close, twelve renaissance scenes, optical negative controls, volume comparisons and actual extracted authoring; retain PNGs for human review'
}
catch {
    $Qualification.status = 'FAIL'
    $Qualification.failure = $_.ToString()
    throw
}
finally {
    $CleanupFailure = $null
    if ($null -ne $DriverRegistryKey) {
        try {
            if ($DriverRegistryHadValue) {
                $DriverRegistryKey.SetValue($DriverRegistryName, $DriverRegistryPriorValue, $DriverRegistryPriorKind)
            } else {
                $DriverRegistryKey.DeleteValue($DriverRegistryName, $false)
            }
            $Qualification.icd_registration_restored = $true
        } catch {
            $Qualification.icd_registration_restored = $false
            $Qualification.status = 'FAIL'
            $CleanupFailure = $_
        } finally {
            $DriverRegistryKey.Dispose()
        }
    }
    $Qualification | ConvertTo-Json -Depth 20 | Set-Content -Encoding utf8 (Join-Path $Evidence 'qualification.json')
    if ($null -ne $CleanupFailure) { throw $CleanupFailure }
}
