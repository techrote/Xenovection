# Owner measurements use stock Windows PowerShell 5.1. No additional runtime is needed.
[CmdletBinding()]
param(
    [ValidateSet('This-PC', 'Ecosystem', 'Integrated', 'Phenomena', 'Volumes')]
    [string]$Suite = 'This-PC',
    [ValidateRange(1, 7200)][int]$TimeoutSeconds = 900,
    [switch]$DummyAudio,
    [switch]$FunctionsOnly
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

function Get-OwnerProfileJobs {
    param([string]$Name)
    $Common = @('--warmup=120', '--profile-frames=600')
    switch ($Name) {
        'This-PC' { return @([pscustomobject]@{ name = 'hybrid'; preset = 'hybrid'; tier = -1; volume_tier = -1; arguments = @('--preset=hybrid') + $Common }) }
        'Ecosystem' { return @([pscustomobject]@{ name = 'ecosystem'; preset = ''; tier = -1; volume_tier = -1; arguments = @('--ecosystem=1', '--eco-frames=600') }) }
        'Integrated' { return @([pscustomobject]@{ name = 'matter-orchestra'; preset = 'composition.matter_orchestra'; tier = -1; volume_tier = -1; arguments = @('--preset=composition.matter_orchestra') + $Common }) }
        'Phenomena' {
            foreach ($Pair in @(@('luminous_estuary', 1), @('fog_skeleton', 0), @('fog_skeleton', 1), @('fog_skeleton', 2))) {
                [pscustomobject]@{ name = "$($Pair[0])-tier$($Pair[1])"; preset = "phenomena.$($Pair[0])"; tier = [int]$Pair[1]; volume_tier = -1
                    arguments = @("--preset=phenomena.$($Pair[0])", "--tier=$($Pair[1])") + $Common }
            }
            return
        }
        'Volumes' {
            foreach ($Variant in @(@('disabled', 0, '--no-volume'), @('fixed16', 0, ''), @('fixed28', 1, ''), @('fixed40', 2, ''), @('adaptive28', 1, '--adaptive-volume'))) {
                $Arguments = @('--preset=phenomena.fog_skeleton', '--clean', '--tier=1', "--volume-tier=$($Variant[1])", '--phenomena-prewarm=120', '--hold-phenomena') + $Common
                if ($Variant[2]) { $Arguments += $Variant[2] }
                [pscustomobject]@{ name = $Variant[0]; preset = 'phenomena.fog_skeleton'; tier = 1; volume_tier = [int]$Variant[1]; arguments = $Arguments }
            }
            return
        }
        default { throw "Unknown owner profile suite: $Name" }
    }
}

function Write-OwnerJson {
    param([string]$Path, $Value)
    $Text = ($Value | ConvertTo-Json -Depth 32) + "`n"
    [System.IO.File]::WriteAllText($Path, $Text, [System.Text.UTF8Encoding]::new($false))
}

function New-OwnerRunDirectory {
    param([string]$Directory)
    [System.IO.Directory]::CreateDirectory($Directory) | Out-Null
    # Never reuse an earlier receipt destination, even when runs start together.
    $Name = 'run-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfffZ') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
    $Path = Join-Path $Directory $Name
    if (Test-Path -LiteralPath $Path) { throw "Refusing to reuse an existing measurement directory: $Path" }
    New-Item -ItemType Directory -Path $Path -ErrorAction Stop | Out-Null
    return $Path
}

function ConvertTo-OwnerProcessArgument {
    param([AllowEmptyString()][string]$Value)
    # Windows CommandLineToArgvW/CRT quoting, also understood by ProcessStartInfo
    # on the cross-platform test host. Arguments never pass through cmd.exe.
    $Escaped = [regex]::Replace($Value, '(\\*)"', '$1$1\"')
    $Escaped = [regex]::Replace($Escaped, '(\\+)$', '$1$1')
    return '"' + $Escaped + '"'
}

function Receive-OwnerAvailableOutput {
    param($Streams)
    $Progress = $false
    foreach ($Stream in $Streams) {
        if ($null -eq $Stream.task -or -not $Stream.task.IsCompleted) { continue }
        $Progress = $true
        try {
            $Count = $Stream.task.GetAwaiter().GetResult()
            if ($Count -eq 0) { $Stream.complete = $true; $Stream.task = $null }
            else {
                $Stream.capture.Write($Stream.buffer, 0, $Count)
                $Stream.task = $Stream.reader.BaseStream.ReadAsync($Stream.buffer, 0, $Stream.buffer.Length)
            }
        }
        catch { $Stream.error = $_.Exception.Message; $Stream.task = $null }
    }
    return $Progress
}

function ConvertFrom-OwnerOutputBytes {
    param([AllowEmptyCollection()][byte[]]$Bytes, [System.Text.Encoding]$DefaultEncoding)
    # Preserve StreamReader's original BOM detection without reading a live
    # pipe here. This finite byte array has already been collected by deadline.
    $Memory = [System.IO.MemoryStream]::new($Bytes, $false)
    $Reader = [System.IO.StreamReader]::new($Memory, $DefaultEncoding, $true)
    try { return $Reader.ReadToEnd() }
    finally { $Reader.Dispose(); $Memory.Dispose() }
}

function Invoke-OwnerProcess {
    param([string]$Executable, [string[]]$Arguments, [string]$WorkingDirectory,
        [string]$LogPrefix, [string]$EngineLog, [int]$TimeoutSeconds)
    $Start = [System.Diagnostics.ProcessStartInfo]::new()
    $Start.FileName = $Executable
    $Start.Arguments = (@($Arguments | ForEach-Object { ConvertTo-OwnerProcessArgument $_ }) -join ' ')
    $Start.WorkingDirectory = $WorkingDirectory
    $Start.UseShellExecute = $false
    $Start.RedirectStandardOutput = $true
    $Start.RedirectStandardError = $true
    $Process = [System.Diagnostics.Process]::new()
    $Process.StartInfo = $Start
    $Timer = [System.Diagnostics.Stopwatch]::StartNew()
    $Streams = @()
    $Result = $null
    try {
        if (-not $Process.Start()) { throw "Could not start $Executable" }
        foreach ($Reader in @($Process.StandardOutput, $Process.StandardError)) {
            $Stream = [pscustomobject]@{ reader = $Reader; buffer = [byte[]]::new(8192)
                capture = [System.IO.MemoryStream]::new(); task = $null; complete = $false; error = $null }
            $Stream.task = $Reader.BaseStream.ReadAsync($Stream.buffer, 0, $Stream.buffer.Length)
            $Streams += $Stream
        }
        # A wrapper may exit while a descendant still holds its output pipe.
        # Process completion and both EOFs share this one deadline. Byte reads
        # retain available partial output without waiting for a line or EOF.
        $TimedOut = $false
        while ($true) {
            if ($Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $TimedOut = $true; break }
            $Progress = Receive-OwnerAvailableOutput $Streams
            if (@($Streams | Where-Object { $_.error }).Count -gt 0) { break }
            if ($Process.HasExited -and $Streams[0].complete -and $Streams[1].complete) {
                if ($Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $TimedOut = $true }
                break
            }
            if ($Timer.Elapsed.TotalSeconds -ge $TimeoutSeconds) { $TimedOut = $true; break }
            if (-not $Progress) { [System.Threading.Thread]::Sleep(10) }
        }
        $TreeTerminationAttempted = $false
        $TerminationError = $null
        if (-not $Process.HasExited) {
            if ([Environment]::OSVersion.Platform -eq [PlatformID]::Win32NT) {
                # Target this still-live process only. Once a wrapper has exited
                # its PID cannot safely identify descendants; do not reuse it.
                $TreeTerminationAttempted = $true
                $KillStart = [System.Diagnostics.ProcessStartInfo]::new()
                $KillStart.FileName = 'taskkill.exe'
                $KillStart.Arguments = '/PID ' + $Process.Id + ' /T /F'
                $KillStart.UseShellExecute = $false
                $KillStart.CreateNoWindow = $true
                $Killer = [System.Diagnostics.Process]::new()
                $Killer.StartInfo = $KillStart
                try {
                    if (-not $Killer.Start()) { throw 'Could not start taskkill.exe' }
                    if (-not $Killer.WaitForExit(1000)) { $Killer.Kill(); [void]$Killer.WaitForExit(1000) }
                }
                catch { $TerminationError = $_.Exception.Message }
                finally { $Killer.Dispose() }
            }
            try {
                if (-not $Process.HasExited) { $Process.Kill() }
                [void]$Process.WaitForExit(1000)
            }
            catch { $TerminationError = $_.Exception.Message }
        }
        # Collect any bytes already completing during termination, with a short
        # cleanup bound. Never turn a missed main deadline back into success.
        $DrainUntil = $Timer.Elapsed.TotalSeconds + 0.1
        while ($Timer.Elapsed.TotalSeconds -lt $DrainUntil) {
            $Progress = Receive-OwnerAvailableOutput $Streams
            if ($Streams[0].complete -and $Streams[1].complete) { break }
            if (-not $Progress) { [System.Threading.Thread]::Sleep(5) }
        }
        $OutputBytes = $Streams[0].capture.ToArray()
        $ErrorBytes = $Streams[1].capture.ToArray()
        [System.IO.File]::WriteAllBytes($LogPrefix + '-stdout.log', $OutputBytes)
        [System.IO.File]::WriteAllBytes($LogPrefix + '-stderr.log', $ErrorBytes)
        $OutputText = ConvertFrom-OwnerOutputBytes $OutputBytes $Streams[0].reader.CurrentEncoding
        $ErrorText = ConvertFrom-OwnerOutputBytes $ErrorBytes $Streams[1].reader.CurrentEncoding
        $Inspect = $OutputText + "`n" + $ErrorText
        if (Test-Path -LiteralPath $EngineLog -PathType Leaf) { $Inspect += "`n" + [System.IO.File]::ReadAllText($EngineLog) }
        $EngineError = $Inspect -match '(?m)(SCRIPT ERROR:|Parse Error:|Shader compilation failed|^\s*ERROR:|ObjectDB instances leaked|resources still in use|RIDs of type|XENOVECTION_PROFILE_FAILED)'
        $StreamErrors = @($Streams | Where-Object { $_.error } | ForEach-Object { $_.error })
        $Result = [pscustomobject]@{ exit_code = $(if ($Process.HasExited) { $Process.ExitCode } else { $null })
            timeout = $TimedOut; engine_error = $EngineError -or $StreamErrors.Count -gt 0
            process_exited = $Process.HasExited; stdout_complete = $Streams[0].complete; stderr_complete = $Streams[1].complete
            pipes_complete = $Streams[0].complete -and $Streams[1].complete; stream_errors = $StreamErrors
            tree_termination_attempted = $TreeTerminationAttempted; descendant_cleanup_verified = $false; termination_error = $TerminationError
            elapsed_seconds = 0
            stdout = [System.IO.Path]::GetFileName($LogPrefix + '-stdout.log'); stderr = [System.IO.Path]::GetFileName($LogPrefix + '-stderr.log') }
    }
    finally {
        foreach ($Stream in $Streams) { $Stream.reader.Dispose(); $Stream.capture.Dispose() }
        $Process.Dispose()
    }
    $Result.elapsed_seconds = [Math]::Round($Timer.Elapsed.TotalSeconds, 3)
    return $Result
}

function Get-OwnerPresentationKey {
    param($Receipt)
    $P = $Receipt.presentation
    return ([ordered]@{
        device = $Receipt.platform.device; driver = $Receipt.platform.driver; rendering_method = $Receipt.platform.rendering_method
        software_device = $Receipt.platform.software_device; display = $Receipt.platform.display
        window_pixels = $P.window_pixels; output_image_pixels = $P.output_image_pixels; logical_canvas = $P.logical_canvas
        render_scale_3d = $P.render_scale_3d; scaling_mode_3d = $P.scaling_mode_3d; vsync_mode = $P.vsync_mode
        msaa_3d = $P.msaa_3d; screen_space_aa = $P.screen_space_aa; taa = $P.taa
    } | ConvertTo-Json -Compress -Depth 8)
}

function Test-OwnerProfileReceipt {
    param([string]$Path, $Build, $Job, [string]$Suite)
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw 'The process produced no receipt in this run directory' }
    $Receipt = [System.IO.File]::ReadAllText($Path) | ConvertFrom-Json
    if ($Receipt.schema -ne 'xenovection.performance.v1' -or $Receipt.samples -ne 600 -or $Receipt.total_frames -ne 600) {
        throw 'The receipt does not contain the expected 600 measured frames'
    }
    if ($Receipt.build.source_sha -ne $Build.source_sha -or $Receipt.build.tree_sha -ne $Build.tree_sha) { throw 'Receipt source/tree identity differs from BUILD.json' }
    if ($Receipt.platform.headless -or $Receipt.platform.driver -ne 'vulkan' -or $Receipt.platform.rendering_method -ne 'forward_plus' -or -not $Receipt.platform.device) {
        throw 'The receipt does not describe a native Vulkan Forward+ device'
    }
    if ($Receipt.wall_frame.mean_ms -le 0 -or $Receipt.duration_seconds -le 0) { throw 'The receipt contains no elapsed frame measurement' }
    $P = $Receipt.presentation
    if (-not $P.available -or -not $P.output_image_readback -or $P.render_scale_3d -le 0 -or $null -eq $P.vsync_mode -or $P.vsync_mode -notin @(0, 1, 2, 3)) {
        throw 'The receipt lacks directly observed output, render scale or effective VSync'
    }
    foreach ($Dimensions in @($P.window_pixels, $P.output_image_pixels, $P.logical_canvas)) {
        if ($Dimensions.Count -ne 2 -or $Dimensions[0] -le 0 -or $Dimensions[1] -le 0) { throw 'The receipt has invalid observed dimensions' }
    }
    if (($Receipt.render_target_pixels -join ',') -ne ($P.output_image_pixels -join ',')) { throw 'Receipt output dimensions disagree with image readback' }
    $Measured = $Receipt.measurement_presentation
    if (-not $Measured.consistent -or -not $Measured.current_matches_last_sample -or @($Measured.segments).Count -ne 1 -or $Measured.segments[0].first_sample -ne 0) {
        throw 'Presentation conditions changed within or after the measured frame window'
    }
    foreach ($Key in @('window_pixels', 'logical_canvas', 'render_scale_3d', 'scaling_mode_3d', 'vsync_mode', 'msaa_3d', 'screen_space_aa', 'taa')) {
        if (($Measured.segments[0].settings.$Key | ConvertTo-Json -Compress) -ne ($P.$Key | ConvertTo-Json -Compress)) { throw "Final presentation differs from the measured segment: $Key" }
    }
    $Frozen = $null
    if ($Suite -eq 'Ecosystem') {
        if ($Receipt.ecology_schema -ne 'xenovection.ecology.observations.v1' -or $Receipt.configuration.preset -ne 1 -or $Receipt.mode -ne 'wall_clock') {
            throw 'The ecology receipt describes a different workload'
        }
    }
    else {
        # The application accepts stable dotted CLI identities but deliberately
        # retains legacy underscored names in its `preset` receipt field.
        $Legacy = $Job.preset -replace '^phenomena\.', 'phenomena_' -replace '^composition\.', 'integrated_'
        $Stable = $(if ($Job.preset.Contains('.')) { $Job.preset } else { 'source.' + $Job.preset })
        if ($Receipt.preset -ne $Legacy -or $Receipt.composition_id -ne $Stable -or -not $Receipt.source_unchanged) { throw 'Preset or immutable source check differs from the requested workload' }
        if ($Job.tier -ge 0 -and $Receipt.phenomena.tier -ne $Job.tier) { throw 'The phenomena field tier differs from the requested workload' }
    }
    if ($Suite -eq 'Volumes') {
        $Optical = $Receipt.phenomena.optical
        if ($Receipt.phenomena.ticks -ne 120 -or $Optical.film -or $Optical.tier -ne $Job.volume_tier -or
            $Optical.raymarch_steps -ne @(16, 28, 40)[$Job.volume_tier] -or
            [bool]$Optical.volume -ne ($Job.name -ne 'disabled') -or [bool]$Optical.adaptive_sampling -ne ($Job.name -eq 'adaptive28') -or
            $Receipt.hud_visible -or $Receipt.control_panel_visible) { throw 'The frozen volume workload or active optical variant differs from the request' }
        $Frozen = ([ordered]@{ ticks = $Receipt.phenomena.ticks; field_digest = $Receipt.phenomena.field.state_digest
            optical_fixed_steps = $Optical.fixed_steps; history_mean = $Optical.history_mean; history_peak = $Optical.history_peak; camera = $Receipt.camera } | ConvertTo-Json -Compress -Depth 8)
        if (-not $Receipt.phenomena.field.state_digest) { throw 'The frozen field state has no digest' }
    }
    return [pscustomobject]@{ receipt = [System.IO.Path]::GetFileName($Path)
        sha256 = (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToLowerInvariant()
        platform = $Receipt.platform; presentation = $P; measurement_presentation = $Measured
        presentation_key = Get-OwnerPresentationKey $Receipt; frozen_state_key = $Frozen
        samples = $Receipt.samples; wall_frame = $Receipt.wall_frame; render_gpu = $Receipt.render_gpu
        requested_window_pixels = $(if ($Suite -eq 'Volumes') { @(1920, 1080) } else { $null })
        requested_window_size_matches = $(if ($Suite -eq 'Volumes') { ($P.window_pixels -join ',') -eq '1920,1080' } else { $null })
        requested_vsync_disabled = $true; effective_vsync_disabled = $P.vsync_mode -eq 0 }
}

function Invoke-OwnerProfileSuite {
    param([string]$PackageDirectory, [string]$Suite, [int]$TimeoutSeconds = 900,
        [switch]$DummyAudio,
        [scriptblock]$ProcessRunner = ${function:Invoke-OwnerProcess})
    $Folders = @{ 'This-PC' = 'owner-performance'; Ecosystem = 'owner-ecosystem'; Integrated = 'owner-integrated'; Phenomena = 'owner-phenomena'; Volumes = 'owner-volume-comparison' }
    if (-not $Folders.ContainsKey($Suite)) { throw "Unknown owner suite: $Suite" }
    $Directory = New-OwnerRunDirectory (Join-Path $PackageDirectory $Folders[$Suite])
    $StatusPath = Join-Path $Directory 'status.json'
    $Jobs = @(Get-OwnerProfileJobs $Suite)
    $Status = [ordered]@{ schema = 'xenovection.owner-profile.v1'; status = 'RUNNING'; suite = $Suite
        started_utc = [DateTime]::UtcNow.ToString('o'); output_directory = $Directory; expected_jobs = $Jobs.Count
        dummy_audio_requested = [bool]$DummyAudio; audio_driver_requested = $(if ($DummyAudio) { 'Dummy' } else { $null })
        scope = $(if ($Suite -eq 'Volumes') { 'Frozen shared field/optical state; volume enablement and ray budget variants. Effective settings must match.' } else { 'Independent evolving scene workloads; this suite does not isolate one rendering cost.' })
        physical_gpu_qualification = 'Inspect the recorded device; this runner cannot establish owner visual acceptance or physical GPU provenance'
        jobs = [System.Collections.Generic.List[object]]::new(); error = $null }
    Write-OwnerJson $StatusPath $Status
    $Reference = $null
    try {
        $Build = [System.IO.File]::ReadAllText((Join-Path $PackageDirectory 'BUILD.json')) | ConvertFrom-Json
        if ($Build.source_sha -notmatch '^[0-9a-f]{40}$' -or $Build.tree_sha -notmatch '^[0-9a-f]{40}$') { throw 'BUILD.json lacks a complete source and tree identity' }
        $Status.build = $Build
        $Executable = Join-Path $PackageDirectory 'Xenovection.console.exe'
        if (-not (Test-Path -LiteralPath $Executable -PathType Leaf)) { throw 'Xenovection.console.exe is missing; extract the complete evaluator package first' }
        foreach ($Job in $Jobs) {
            $ReceiptPath = Join-Path $Directory ($Job.name + '.json')
            $EngineLog = Join-Path $Directory ($Job.name + '-engine.log')
            if (Test-Path -LiteralPath $ReceiptPath) { throw 'Refusing to accept a pre-existing receipt in this run' }
            $Arguments = @('--rendering-method', 'forward_plus', '--rendering-driver', 'vulkan', '--disable-vsync', '--log-file', $EngineLog)
            if ($DummyAudio) { $Arguments += @('--audio-driver', 'Dummy') }
            if ($Suite -eq 'Volumes') { $Arguments += @('--resolution', '1920x1080') }
            $Arguments += @('--') + $Job.arguments
            $Arguments += $(if ($Suite -eq 'Ecosystem') { '--eco-profile=' + $ReceiptPath } else { '--profile=' + $ReceiptPath })
            $Entry = [ordered]@{ name = $Job.name; status = 'RUNNING'; arguments = $Arguments; engine_log = [System.IO.Path]::GetFileName($EngineLog) }
            $Status.jobs.Add($Entry)
            Write-OwnerJson $StatusPath $Status
            Write-Host "Profiling $($Job.name)"
            $Result = & $ProcessRunner -Executable $Executable -Arguments $Arguments -WorkingDirectory $PackageDirectory -LogPrefix (Join-Path $Directory $Job.name) -EngineLog $EngineLog -TimeoutSeconds $TimeoutSeconds
            $Entry.process = $Result
            if ($Result.timeout -or $Result.exit_code -ne 0 -or $Result.engine_error -or -not $Result.process_exited -or -not $Result.pipes_complete) {
                throw "Process failed (exit $($Result.exit_code), timeout=$($Result.timeout), engine_error=$($Result.engine_error), pipes_complete=$($Result.pipes_complete))"
            }
            if (-not (Test-Path -LiteralPath $EngineLog -PathType Leaf)) { throw 'The process produced no engine log in this run' }
            $Entry.measurement = Test-OwnerProfileReceipt -Path $ReceiptPath -Build $Build -Job $Job -Suite $Suite
            if ($null -ne $Reference) {
                if ($Entry.measurement.presentation_key -ne $Reference.presentation_key) { throw 'Actual device, output dimensions, VSync, render scale or antialiasing changed between jobs; receipts are not a matched comparison' }
                if ($Suite -eq 'Volumes' -and $Entry.measurement.frozen_state_key -ne $Reference.frozen_state_key) { throw 'Frozen field, optical history or camera state changed between volume variants' }
            }
            else { $Reference = $Entry.measurement }
            $Entry.status = 'PASS'
            Write-OwnerJson $StatusPath $Status
            $P = $Entry.measurement.presentation
            Write-Host ("Observed image {0}x{1} in window {2}x{3}; 3D scale {4}; VSync {5}; {6}" -f $P.output_image_pixels[0], $P.output_image_pixels[1], $P.window_pixels[0], $P.window_pixels[1], $P.render_scale_3d, $P.vsync_name, $Entry.measurement.platform.device)
        }
        $Status.status = 'PASS'
    }
    catch {
        $Status.status = 'FAIL'
        $Status.error = $_.Exception.Message
        if ($Status.jobs.Count -gt 0 -and $Status.jobs[$Status.jobs.Count - 1].status -eq 'RUNNING') { $Status.jobs[$Status.jobs.Count - 1].status = 'FAIL' }
        Write-Host ('Profiling failed: ' + $Status.error)
    }
    $Status.finished_utc = [DateTime]::UtcNow.ToString('o')
    Write-OwnerJson $StatusPath $Status
    Write-Host "Retain this run, including partial receipts and logs: $Directory"
    return [pscustomobject]$Status
}

if (-not $FunctionsOnly) {
    try {
        $Result = Invoke-OwnerProfileSuite -PackageDirectory $PSScriptRoot -Suite $Suite -TimeoutSeconds $TimeoutSeconds -DummyAudio:$DummyAudio
        if ($Result.status -ne 'PASS') { exit 1 }
        exit 0
    }
    catch { Write-Error $_; exit 1 }
}
