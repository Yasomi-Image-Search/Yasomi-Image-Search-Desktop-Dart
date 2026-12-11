param([string]$Executable = 'build/windows/x64/runner/Release/yasomi_desktop.exe', [string]$Output = 'docs/benchmarks/windows-flutter.json')
$ErrorActionPreference = 'Stop'
$binary = (Resolve-Path -LiteralPath $Executable).Path
$destination = [IO.Path]::GetFullPath((Join-Path (Get-Location) $Output))
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
$metrics = [IO.Path]::ChangeExtension($destination, '.application.json')
$watch = [Diagnostics.Stopwatch]::StartNew()
$process = Start-Process -FilePath $binary -ArgumentList ('--benchmark-output="{0}"' -f $metrics) -PassThru -WindowStyle Hidden
$windowMs = $null
$workingSet = 0L
$cpuMs = 0.0
while (-not $process.HasExited) {
    $process.Refresh()
    if ($null -eq $windowMs -and $process.MainWindowHandle -ne 0) { $windowMs = $watch.ElapsedMilliseconds }
    $workingSet = [Math]::Max($workingSet, $process.WorkingSet64)
    $cpuMs = $process.TotalProcessorTime.TotalMilliseconds
    Start-Sleep -Milliseconds 20
    if ($watch.Elapsed.TotalSeconds -gt 90) {
        Stop-Process -Id $process.Id
        throw 'The benchmark-owned process exceeded its hosted watchdog.'
    }
}
$process.WaitForExit()
$watch.Stop()
if (-not (Test-Path -LiteralPath $metrics)) { throw 'Application did not write workflow measurements' }
[ordered]@{
    renderer = 'Flutter Windows default renderer'
    configuration = 'release'
    metric_schema_version = 2
    workload_id = 'yasomi-openverse-moon-full-v1'
    metric_definitions = [ordered]@{
        os_window_handle_ready_ms = 'first observed nonzero OS window handle, relative to process launch requested; not first paint'
        total_workload_ms = 'process launch requested through complete workflow process exit, including network and three screenshot-settle waits'
        sampled_peak_working_set_bytes = 'maximum process working set observed at approximately 20ms intervals; excludes GPU memory'
        sampled_cpu_ms = 'last observed process total CPU time at approximately 20ms intervals; may miss work after the final sample'
        application = 'application.metric_definitions defines normalized response and encoded thumbnail byte boundaries; legacy thumbnail timing is not a cross-edition comparison'
    }
    source = (git rev-parse HEAD)
    os_window_handle_ready_ms = $windowMs
    total_workload_ms = $watch.ElapsedMilliseconds
    sampled_peak_working_set_bytes = $workingSet
    sampled_cpu_ms = $cpuMs
    application = (Get-Content -LiteralPath $metrics -Raw | ConvertFrom-Json)
    caveats = 'One hosted run; CPU/working set sampled every 20ms, GPU memory unavailable. Network varies. Window readiness is not first paint. Workflow invokes production controllers/widgets, with real isolated preferences and three 350ms screenshot-settle waits.'
} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $destination -Encoding utf8
if ($process.ExitCode -ne 0) { throw "Workflow exited with code $($process.ExitCode); inspect recorded application results" }
