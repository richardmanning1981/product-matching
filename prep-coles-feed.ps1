<#
 Turns a Coles consolidated feed (IRI_PRD_CAL + IRI_FCT_CAL text files) into the raw CSV that product-matching.html loads.

 - Reads the product file, keeps the chosen department(s)
 - Looks up the real ProductRecodeId (and any existing ProductId) in tbl_ProductRecode:
     DataSourceId = 2653 (Coles Scan Sunday), Code = '<barcode> <column 1>'
   Products not found get RecodeId 'NEW:<barcode> <col1>' (they have no recode yet) and ProductId 0.
 - Sums units and sales per product from the sales file (one file = one period), price = sales / units

 Usage:
   powershell -ExecutionPolicy Bypass -File .\prep-coles-feed.ps1 -Department 'HEALTH & BEAUTY'
   (defaults to the 20261206 folder; use -FeedDir for another week)
 Output: data\raw_coles_<department>.csv   (Description, ProductRecodeId, ProductId, Sales, Units, Price, Barcode, Category)
#>
param(
  [string]$FeedDir = 'R:\2026\Australia\Grocery\Coles\Coles Consolidated Feed\Sunday\20261206',
  [string[]]$Department = @('HEALTH & BEAUTY'),
  [string]$Server = 'ausyd3sqm08', [string]$Database = 'Beta', [int]$DataSourceId = 2653,
  [string]$OutDir = (Join-Path $PSScriptRoot 'data')
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$prdFile = Get-ChildItem $FeedDir -Filter 'IRI_PRD_CAL_*.txt' | Select-Object -First 1
$fctFile = Get-ChildItem $FeedDir -Filter 'IRI_FCT_CAL_*.txt' | Sort-Object Name -Descending | Select-Object -First 1
Write-Host "Product file: $($prdFile.Name)`nSales file:   $($fctFile.Name)"

# 1. products
$prod = @{}   # col1 -> object
foreach ($line in [IO.File]::ReadLines($prdFile.FullName)) {
  if ($line.StartsWith('H')) { continue }
  $f = $line.Split('|'); if ($f.Count -lt 12) { continue }
  if ($Department -notcontains $f[11]) { continue }
  $prod[$f[0]] = [pscustomobject]@{ Id = $f[0]; Barcode = $f[1]; Desc = $f[2]; Category = $f[9]; Dept = $f[11]; Recode = ''; ProductId = 0; Units = 0.0; Sales = 0.0 }
}
Write-Host ("{0} products in department(s) {1}" -f $prod.Count, ($Department -join ', '))

# 2. recode lookup
$conn = New-Object System.Data.Odbc.OdbcConnection("Driver={ODBC Driver 18 for SQL Server};Server=$Server;Database=$Database;Trusted_Connection=yes;TrustServerCertificate=yes;Connection Timeout=15"); $conn.Open()
$byCode = @{}; foreach ($p in $prod.Values) { $byCode[($p.Barcode + ' ' + $p.Id)] = $p }
$codes = @($byCode.Keys); $found = 0
for ($i = 0; $i -lt $codes.Count; $i += 400) {
  $chunk = $codes[$i..([Math]::Min($i + 399, $codes.Count - 1))]
  $in = ($chunk | ForEach-Object { "'" + $_.Replace("'", "''") + "'" }) -join ','
  $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 300
  $cmd.CommandText = "SELECT Code, ProductRecodeId, ISNULL(ProductId,0) FROM dbo.tbl_ProductRecode WHERE DataSourceId = $DataSourceId AND Code IN ($in)"
  $r = $cmd.ExecuteReader()
  while ($r.Read()) { $p = $byCode[[string]$r.GetValue(0)]; if ($p) { $p.Recode = [string]$r.GetValue(1); $p.ProductId = [int]$r.GetValue(2); $found++ } }
  $r.Close()
}
$conn.Close()
Write-Host "$found of $($prod.Count) found in tbl_ProductRecode (data source $DataSourceId)"

# 3. sales
$n = 0
foreach ($line in [IO.File]::ReadLines($fctFile.FullName)) {
  $k = $line.IndexOf('|'); if ($k -lt 1) { continue }
  $p = $prod[$line.Substring(0, $k)]; if (-not $p) { continue }
  $f = $line.Split('|'); if ($f.Count -lt 6) { continue }
  $p.Units += [double]$f[4]; $p.Sales += [double]$f[5]; $n++
}
Write-Host "$n sales rows used"

# 4. output
$name = 'raw_coles_' + (($Department -join '_') -replace '[^A-Za-z0-9]+', '_').Trim('_') + '.csv'
$out = Join-Path $OutDir $name
$q = { param($v) '"' + ([string]$v).Replace('"', '""') + '"' }
$sw = New-Object IO.StreamWriter($out, $false, (New-Object Text.UTF8Encoding($true)))
$sw.WriteLine('Description,ProductRecodeId,ProductId,Sales,Units,Price,Barcode,Category')
foreach ($p in ($prod.Values | Sort-Object { [int64]$_.Id })) {
  $rid = if ($p.Recode) { $p.Recode } else { 'NEW:' + $p.Barcode + ' ' + $p.Id }
  $price = if ($p.Units -gt 0) { [Math]::Round($p.Sales / $p.Units, 2) } else { '' }
  $sw.WriteLine(((& $q $p.Desc), (& $q $rid), $p.ProductId, [Math]::Round($p.Sales, 2), [Math]::Round($p.Units, 2), $price, (& $q $p.Barcode), (& $q $p.Category)) -join ',')
}
$sw.Close(); Write-Host "Wrote $out"
