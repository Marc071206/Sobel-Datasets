
$ErrorActionPreference = "Stop"

$root = $PSScriptRoot
$outputFolder = Join-Path $root "datasets"

New-Item -ItemType Directory -Force -Path $outputFolder | Out-Null

# Convert PNG images to binary grayscale PGM (P5)
Add-Type -ReferencedAssemblies "System.Drawing" -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Imaging;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class PgmConverter
{
    public static void Convert(string source, string destination)
    {
        using (Bitmap original = new Bitmap(source))
        using (Bitmap bitmap = new Bitmap(
            original.Width,
            original.Height,
            PixelFormat.Format24bppRgb))
        {
            using (Graphics graphics = Graphics.FromImage(bitmap))
            {
                graphics.DrawImage(
                    original, 0, 0,
                    original.Width, original.Height);
            }

            Rectangle rect = new Rectangle(
                0, 0, bitmap.Width, bitmap.Height);

            BitmapData data = bitmap.LockBits(
                rect, ImageLockMode.ReadOnly,
                PixelFormat.Format24bppRgb);

            try
            {
                int stride = data.Stride;
                int rowBytes = Math.Abs(stride);
                byte[] pixels = new byte[rowBytes * bitmap.Height];

                Marshal.Copy(data.Scan0, pixels, 0, pixels.Length);

                using (FileStream file = File.Create(destination))
                {
                    string header = "P5\n" +
                        bitmap.Width + " " +
                        bitmap.Height + "\n255\n";

                    byte[] headerBytes =
                        Encoding.ASCII.GetBytes(header);

                    file.Write(
                        headerBytes, 0, headerBytes.Length);

                    byte[] gray = new byte[bitmap.Width];

                    for (int y = 0; y < bitmap.Height; y++)
                    {
                        int offset = stride >= 0
                            ? y * stride
                            : (bitmap.Height - 1 - y) * rowBytes;

                        for (int x = 0; x < bitmap.Width; x++)
                        {
                            int i = offset + x * 3;

                            int b = pixels[i];
                            int g = pixels[i + 1];
                            int r = pixels[i + 2];

                            gray[x] = (byte)(
                                (299 * r + 587 * g +
                                 114 * b + 500) / 1000);
                        }

                        file.Write(gray, 0, gray.Length);
                    }
                }
            }
            finally
            {
                bitmap.UnlockBits(data);
            }
        }
    }
}
'@

$images = @(
    Get-ChildItem -LiteralPath $root -Recurse -Filter "*.png" -File |
    Where-Object {
        $_.FullName -notlike "$outputFolder\*"
    } |
    Sort-Object FullName
)

if ($images.Count -ne 100) {
    throw "Expected 100 PNG images, found $($images.Count)."
}

$count = 0
$manifest = @()

foreach ($image in $images) {
    $count++

    $name = "input_{0:D3}.pgm" -f $count
    $destination = Join-Path $outputFolder $name

    [PgmConverter]::Convert(
        $image.FullName, $destination)

    $manifest += [PSCustomObject]@{
        DatasetID = $count
        SourcePNG = $image.Name
        PGMFile = $name
        PGMBytes = (Get-Item $destination).Length
        SHA256 = (Get-FileHash $destination -Algorithm SHA256).Hash
    }

    Write-Host "Converted $count / 100 : $name"
}

$manifest | Export-Csv `
    (Join-Path $root "dataset_manifest.csv") `
    -NoTypeInformation -Encoding UTF8

Write-Host "DONE! Converted 100 images."
