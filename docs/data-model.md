# SCO data model facts (Task 1)

- Namespace: `SC` (recorded as `NS` in `scripts/*.sh`). Login `superuser` / `SYS`; SQL schema `SC_Data` (33 base tables, PK `uid`).
- Web: http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC (override host ports with `HR_WEB_PORT`, `HR_SUPERSERVER_PORT`).
- The image has no durable volume: code and the dataset are baked in at build time by `iris.script` -> `HolidayRush.Setup:Run()`.

## CSV load (`HolidayRush.Dataset`)

Strict Workbench convention: file name = table, header = column (case and separators ignored), `ID`/`uid` header = `uid`.
Nothing is mapped by guess. Rows loaded (CSV lines minus header = table count), idempotent on `uid`:

| Table | Rows | Table | Rows |
|---|---|---|---|
| Carrier | 3 | PurchaseOrder | 1510 |
| Location | 17 | PurchaseOrderLine | 2974 |
| Customer | 10 | SalesOrder | 3620 |
| Product | 24 | SalesOrderLine | 7161 |
| DemandPlan | 38 | SalesShipment | 4204 |
| Supplier | 6 | SalesShipmentLine | 6625 |
| SupplyShipment | 1777 | SupplyShipmentLine | 2786 |

Not loaded: `BOM.csv` (key header is `bomid`, no ID/uid), `inventoryThresholds.csv` and `productInventory.csv` (SCO requires `siteLocationId`; the CSV header is `LocationId`).

Headers that match no column (their values are NOT in SC_Data yet), per file:

- locations: State, Zip. customers/suppliers: PrimaryLocation. products: Brand, Category, Family, ImageUrl.
- demandPlan: Product, Location, PeriodLength. inventoryThresholds: LocationId, UpperThreshold, LowerThreshold. productInventory: LocationId, UoM.
- purchaseOrders: Status, PlacedDate, ShipTo, ValueCurrency, RequestShipDate. salesOrders: Status, Type, PlacedDate, ShipTo, ValueCurrency, RequestShipDate.
- purchaseOrderLines/salesOrderLines: OrderId, UoM, Currency.
- supplyShipments/salesShipments: OriginId, DestinationId, ShipDate, ETA, DeliveryDate, RequestedDeliveryDate, CommittedDeliveryDate.
- supplyShipmentLines/salesShipmentLines: ShipmentId, OrderLineId, OrderId, OrderLineNumber, Quantity, UoM.

An explicit header-to-column alias map is a design decision for a later task; see the Task 1 report.
