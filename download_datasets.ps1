
$ErrorActionPreference = "Stop"

$root = $PSScriptRoot
$repo = "https://raw.githubusercontent.com/Marc071206/Sobel-Datasets/main"
$datasetURL = "https://huggingface.co/datasets/deepinv/DIV2K/resolve/main/DIV2K_valid_HR.zip"

$zip = Join-Path $root "DIV2K_valid_HR.zip"
$converter = Join-Path $root "convert_to_pgm.ps1"
$benchmark = Join-Path $root "run_public_benchmark.ps1"

Write-Host "Downloading scripts from GitHub..."

Invoke-WebRequest "$repo/convert_to_pgm.ps1" -OutFile $converter
Invoke-WebRequest "$repo/run_public_benchmark.ps1" -OutFile $benchmark

if (-not (Test-Path $zip)) {
    Write-Host "Downloading DIV2K dataset..."
    Invoke-WebRequest $datasetURL -OutFile $zip
}

$images = @(
    Get-ChildItem $root -Recurse -Filter "*.png" -File
)

if ($images.Count -ne 100) {
    Write-Host "Extracting DIV2K dataset..."
    Expand-Archive $zip -DestinationPath $root -Force
}

$pgms = @(
    Get-ChildItem (Join-Path $root "datasets") `
        -Filter "*.pgm" -File -ErrorAction SilentlyContinue
)

if ($pgms.Count -ne 100) {
    Write-Host "Converting PNG to PGM..."
    & powershell -NoProfile -ExecutionPolicy Bypass `
        -File $converter

    if ($LASTEXITCODE -ne 0) {
        throw "PGM conversion failed."
    }
}

Write-Host "Dataset download and preparation completed!"
