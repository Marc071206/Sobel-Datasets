
$ErrorActionPreference = "Stop"

# =============================================
# AMCS2103 Public Dataset Benchmark
# 100 DIV2K images x 11 configurations
# =============================================

$root = $PSScriptRoot
$pdc = Join-Path $HOME "OneDrive\Desktop\PDC"
$datasetFolder = Join-Path $root "datasets"
$workFolder = Join-Path $root "benchmark_run"
$resultFile = Join-Path $root "results_public.csv"

$executables = @{
    Sequential = Join-Path $pdc "Sequential_Sobel\x64\Release\Sequential_Sobel.exe"
    OpenMP = Join-Path $pdc "OpenMP_Sobel\x64\Release\OpenMP_Sobel.exe"
    MPI = Join-Path $pdc "MPI_Sobel\x64\Release\MPI_Sobel.exe"
}

foreach ($program in $executables.Values) {
    if (-not (Test-Path -LiteralPath $program)) {
        throw "Executable not found: $program"
    }
}

$mpiCommand = Get-Command mpiexec -ErrorAction SilentlyContinue

if (-not $mpiCommand) {
    throw "mpiexec not found. Open Developer PowerShell with MS-MPI."
}

$images = @(
    Get-ChildItem -LiteralPath $datasetFolder -Filter "*.pgm" -File |
    Sort-Object Name
)

if ($images.Count -ne 100) {
    throw "Expected 100 PGM images, found $($images.Count)."
}

New-Item -ItemType Directory -Force -Path $workFolder | Out-Null

foreach ($name in $executables.Keys) {
    Copy-Item -LiteralPath $executables[$name] `
        -Destination $workFolder -Force
}

$configurations = @(
    [PSCustomObject]@{ Program="Sequential"; Workers=1 }
)

foreach ($workers in @(1, 2, 4, 8, 16)) {
    $configurations += [PSCustomObject]@{
        Program = "OpenMP"
        Workers = $workers
    }
}

foreach ($workers in @(1, 2, 4, 8, 16)) {
    $configurations += [PSCustomObject]@{
        Program = "MPI"
        Workers = $workers
    }
}

# Resume previously completed tests
$completed = @{}

if (Test-Path $resultFile) {
    foreach ($row in (Import-Csv $resultFile)) {
        $key = "$($row.DatasetID)|$($row.Program)|$($row.Workers)"
        $completed[$key] = $true
    }
}

$timePattern = 'Execution Time:\s*([0-9]+(?:\.[0-9]*)?(?:[eE][+-]?[0-9]+)?)\s*seconds'

Push-Location $workFolder

try {
    foreach ($image in $images) {

        $datasetID = [int](
            [regex]::Match($image.BaseName, '\d+$').Value
        )

        foreach ($config in $configurations) {

            $program = $config.Program
            $workers = $config.Workers

            $key = "$datasetID|$program|$workers"

            if ($completed.ContainsKey($key)) {
                Write-Host "SKIP: $key"
                continue
            }

            Copy-Item -LiteralPath $image.FullName `
                -Destination ".\input.pgm" -Force

            Remove-Item ".\output_*.pgm" `
                -Force -ErrorAction SilentlyContinue

            Write-Host "RUN: Dataset $datasetID / 100 | $program | $workers"

            if ($program -eq "Sequential") {
                $output = & ".\Sequential_Sobel.exe" 2>&1
            }
            elseif ($program -eq "OpenMP") {
                $env:OMP_NUM_THREADS = "$workers"
                $output = & ".\OpenMP_Sobel.exe" 2>&1
            }
            else {
                $output = & mpiexec -n $workers ".\MPI_Sobel.exe" 2>&1
            }

            $exitCode = $LASTEXITCODE
            $outputText = ($output | Out-String)

            if ($exitCode -ne 0) {
                throw "FAILED: $key`n$outputText"
            }

            $match = [regex]::Match($outputText, $timePattern)

            if (-not $match.Success) {
                throw "Execution time not found: $key`n$outputText"
            }

            $time = [double]::Parse(
                $match.Groups[1].Value,
                [System.Globalization.CultureInfo]::InvariantCulture
            )

            if ($time -le 0) {
                throw "Invalid execution time: $key"
            }

            $outputName = switch ($program) {
                "Sequential" { "output_sequential.pgm" }
                "OpenMP" { "output_openmp.pgm" }
                "MPI" { "output_mpi.pgm" }
            }

            if (-not (Test-Path -LiteralPath $outputName)) {
                throw "Output image missing: $key"
            }

            $record = [PSCustomObject]@{
                DatasetID = $datasetID
                SourceFile = $image.Name
                InputBytes = $image.Length
                Program = $program
                Workers = $workers
                ExecutionTimeSeconds = $time.ToString(
                    "G17",
                    [System.Globalization.CultureInfo]::InvariantCulture
                )
            }

            if (Test-Path $resultFile) {
                $record | Export-Csv -LiteralPath $resultFile `
                    -Append -NoTypeInformation -Encoding UTF8
            }
            else {
                $record | Export-Csv -LiteralPath $resultFile `
                    -NoTypeInformation -Encoding UTF8
            }

            $completed[$key] = $true

            Remove-Item -LiteralPath $outputName -Force

            Write-Host "OK: $time seconds"
        }
    }
}
finally {
    Pop-Location
}

Write-Host ""
Write-Host "BENCHMARK COMPLETED!"

$total = @(Import-Csv $resultFile).Count
Write-Host "Total recorded tests: $total"

if ($total -ne 1100) {
    Write-Warning "Expected 1100 records. Check results_public.csv."
}
