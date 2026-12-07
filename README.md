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
