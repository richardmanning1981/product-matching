<#
 Exports the master product list for ONE category from SQL Server (read-only, Windows auth)
 into CSV files that product-matching.html loads.

 Usage:  powershell -ExecutionPolicy Bypass -File .\export-master.ps1
         powershell -ExecutionPolicy Bypass -File .\export-master.ps1 -CategoryId 65 -Top 1000   (quick test)

 Output (in .\data):
   master.csv      ProductId, Brand, Description, SizeDescription, Size, Multiple, MinPrice, MaxPrice, AvgPrice, RecodeCount
   brands.csv      Brand names (reference list for brand extraction)
   sizepatterns.csv  Size unit patterns / conversion factors from the database
   decisions-seed.csv  (only with -IncludeSeed) every ProductRecodeId already linked to a product in this category: ~1.5M rows for Cosmetics, optional
#>
param(
  [string]$Server = 'ausyd3sqm08',
  [string]$Database = 'Beta',
  [int[]]$CategoryId = @(75),
  [int]$HierarchyId = 1,
  [int]$Top = 0,                 # 0 = all
  [switch]$IncludeSeed,           # also export existing recode->product links (large: one row per recode)
  [string]$OutDir = (Join-Path $PSScriptRoot 'data')
)
$ErrorActionPreference = 'Stop'
New-Item -ItemType Directory -Force $OutDir | Out-Null
$cs = "Driver={ODBC Driver 18 for SQL Server};Server=$Server;Database=$Database;Trusted_Connection=yes;TrustServerCertificate=yes;Connection Timeout=15"
$conn = New-Object System.Data.Odbc.OdbcConnection($cs); $conn.Open()

function Export-Query($sql, $file) {
  $cmd = $conn.CreateCommand(); $cmd.CommandTimeout = 1800; $cmd.CommandText = $sql
  $r = $cmd.ExecuteReader()
  $sw = New-Object System.IO.StreamWriter($file, $false, (New-Object System.Text.UTF8Encoding($true)))
  $cols = 0..($r.FieldCount-1) | ForEach-Object { $r.GetName($_) }
  $sw.WriteLine(($cols | ForEach-Object { '"' + $_ + '"' }) -join ',')
  $n = 0
  while ($r.Read()) {
    $vals = for ($i=0; $i -lt $r.FieldCount; $i++) {
      $v = $r.GetValue($i)
      if ($v -is [DBNull]) { '' }
      elseif ($v -is [double] -or $v -is [single] -or $v -is [decimal]) { ([double]$v).ToString('0.####',[Globalization.CultureInfo]::InvariantCulture) }
      else { '"' + ([string]$v).Replace('"','""') + '"' }
    }
    $sw.WriteLine($vals -join ','); $n++
  }
  $sw.Close(); $r.Close()
  Write-Host ("{0,8} rows -> {1}" -f $n, $file)
}

$catList = $CategoryId -join ','
$topClause = if ($Top -gt 0) { "TOP $Top" } else { '' }
Write-Host "Server $Server / $Database / categories $catList (hierarchy $HierarchyId)"

# Price range per master product = min/max/avg of AveragePrice across recodes already linked to it.
Export-Query @"
SELECT $topClause p.ProductId, b.Description AS Brand, p.Description, p.SizeDescription, p.Size, p.Multiple,
       px.MinPrice, px.MaxPrice, px.AvgPrice, px.RecodeCount
FROM dbo.tbl_Product p
JOIN dbo.tbl_ProductCategory pc ON pc.ProductId = p.ProductId AND pc.CategoryId IN ($catList) AND pc.CategoryHierarchyId = $HierarchyId
LEFT JOIN dbo.tbl_Brand b ON b.BrandId = p.BrandId
OUTER APPLY (
   SELECT MIN(d.AveragePrice) MinPrice, MAX(d.AveragePrice) MaxPrice, AVG(CAST(d.AveragePrice AS float)) AvgPrice, COUNT(*) RecodeCount
   FROM dbo.tbl_ProductRecode r
   JOIN dbo.tbl_ProductRecodeDetail d ON d.ProductRecodeId = r.ProductRecodeId AND d.AveragePrice > 0
   WHERE r.ProductId = p.ProductId) px
WHERE p.StatusId = 1
ORDER BY p.ProductId
"@ (Join-Path $OutDir 'master.csv')

Export-Query @"
SELECT DISTINCT b.BrandId, b.Description AS Brand FROM dbo.tbl_Brand b
WHERE b.Description IS NOT NULL AND b.BrandId IN (
  SELECT p.BrandId FROM dbo.tbl_Product p JOIN dbo.tbl_ProductCategory pc ON pc.ProductId=p.ProductId
  AND pc.CategoryId IN ($catList) AND pc.CategoryHierarchyId=$HierarchyId)
ORDER BY b.Description
"@ (Join-Path $OutDir 'brands.csv')

Export-Query "SELECT c.MetricsPattern, c.MetricsFactor FROM dbo.tbl_ProductSizeConverter c" (Join-Path $OutDir 'sizepatterns.csv')

if ($IncludeSeed) {
Export-Query @"
SELECT r.ProductRecodeId, r.ProductId
FROM dbo.tbl_ProductRecode r
WHERE r.ProductId IN (SELECT ProductId FROM dbo.tbl_ProductCategory WHERE CategoryId IN ($catList) AND CategoryHierarchyId=$HierarchyId)
"@ (Join-Path $OutDir 'decisions-seed.csv')
}

$conn.Close()
Write-Host 'Done.'
