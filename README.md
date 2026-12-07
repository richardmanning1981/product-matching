# Product matching & manual coding

Single-file tool (no install): open `product-matching.html` in Chrome or Edge.

1. Export the master list (read-only, Windows login):
   `powershell -ExecutionPolicy Bypass -File .\export-master.ps1`
   Defaults: server `ausyd3sqm08`, database `Beta`, category 75 (Cosmetics), hierarchy 1.
   Other category: `-CategoryId <id>`. Add `-IncludeSeed` to also export existing recode-to-product links (large).
   Output goes to `data\` (git-ignored).
2. In the page: load `data\master.csv` (plus optional `brands.csv`), load the raw Excel/CSV, map columns, Prepare, Run matching.
3. Spot-check the Matched tab, code the queue on Manual coding, export from Export.

The in-tool Instructions tab has the full workflow. Decisions are stored in the browser (IndexedDB); back them up from Export.

Master source: `dbo.tbl_Product` joined to `tbl_ProductCategory` and `tbl_Brand`. Price range = min/max of `AveragePrice` over recodes already linked to the product (`tbl_ProductRecodeDetail`).

## Coles consolidated feed (text files, not Excel)

`prep-coles-feed.ps1` converts `IRI_PRD_CAL` + `IRI_FCT_CAL` into a raw CSV the tool loads:
`powershell -ExecutionPolicy Bypass -File .\prep-coles-feed.ps1 -Department 'HEALTH & BEAUTY'`
- Recode ID = `tbl_ProductRecode.ProductRecodeId` where DataSourceId 2653 and Code = `<barcode> <PRD column 1>`; products with no recode yet get `NEW:<barcode> <col1>`.
- Sales, units and price (sales / units) come from the sales file for that one day.
- The master must cover the categories in the raw file. Export several: `& .\export-master.ps1 -CategoryId 14,15,16,17,32 -OutDir .\data\hair`
  (call it with `&` inside PowerShell; `-File` will not split a comma list). Keep one master to roughly 50-120k products.

Accuracy check on 1,666 Health & Beauty products with known links (hair care, deodorant, oral, razors, sun care):
about 40% auto-matched at 0.85, ~97% of those correct; the right product is in the top 5 for about half of the rest.
