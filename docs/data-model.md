# SCO data model facts (Task 1)

- Namespace: `SC` (recorded as `NS` in `scripts/*.sh`). Login `superuser` / `SYS`; SQL schema `SC_Data` (33 base tables, PK `uid`).
- Web: http://localhost:52773/csp/sys/%25CSP.Portal.Home.zen?$NAMESPACE=SC (override host ports with `HR_WEB_PORT`, `HR_SUPERSERVER_PORT`).
- The image has no durable volume: code and the dataset are baked in at build time by `iris.script` -> `HolidayRush.Setup:Run()`.

## CSV load (`HolidayRush.Dataset`)

A header becomes a column by an entry in the `Map` XData of `src/cls/HolidayRush/Dataset.cls` (the single source of truth), or
by having the same name as a column (case and separators ignored). `ID`/`uid` is the primary key `uid`. A header that is neither,
a row SCO rejects, or a blank/duplicate uid makes `Setup.Run()` return an error: no silent partial dataset. Idempotent on `uid`.

All 17 CSVs load completely; table rows = CSV lines minus header: Carrier 3, Location 17, Customer 10, Product 24, BOM 39,
DemandPlan 38, InventoryThreshold 24, ProductInventory 120, SalesOrder 3620, SalesOrderLine 7161, SalesShipment 4204,
SalesShipmentLine 6625, Supplier 6, PurchaseOrder 1510, PurchaseOrderLine 2974, SupplyShipment 1777, SupplyShipmentLine 2786.

Header to column, where the names differ (every other header equals its column):

- BOM: bomid -> uid. customers, suppliers: PrimaryLocation -> primaryLocationId.
- demandPlan: Product -> productId, Location -> locationId, PeriodLength -> timeFrameDays.
- inventoryThresholds: LocationId -> siteLocationId, UpperThreshold -> quantityUpperThreshold, LowerThreshold -> quantityLowerThreshold.
- locations: State -> stateProvince, Zip -> postalCode. Also derived: Coordinates "lat, lon" fills latitude and longitude (coordinates kept as given).
- productInventory: LocationId -> siteLocationId, UoM -> quantityUom.
- products: Brand -> productBrand, Category -> productCategory, Family -> productFamily.
- purchaseOrders: Status -> orderStatus, PlacedDate -> orderPlacedDate, ShipTo -> shipToLocationId, ValueCurrency -> orderCurrency, RequestShipDate -> requestedShipDate.
- salesOrders: the same five as purchaseOrders.
- purchaseOrderLines: OrderId -> purchaseOrderId, UoM -> unitOfMeasure, Currency -> valueCurrency. salesOrderLines: OrderId -> salesOrderId, UoM, Currency likewise.
- supplyShipments and salesShipments: OriginId -> originLocationId, DestinationId -> destinationLocationId, ShipDate -> actualShipDate, ETA -> estimatedTimeOfArrival, DeliveryDate -> actualTimeOfArrival, RequestedDeliveryDate -> requestedTimeOfArrival, CommittedDeliveryDate -> committedTimeOfArrival.
- supplyShipmentLines: ShipmentId -> supplyShipmentId, OrderLineId -> purchaseOrderLineId, OrderId -> purchaseOrderId, OrderLineNumber -> purchaseOrderLineNumber, Quantity -> quantityShipped, UoM -> unitOfMeasure.
- salesShipmentLines: ShipmentId -> salesShipmentId, OrderLineId -> salesOrderLineId, OrderId -> salesOrderId, OrderLineNumber -> salesOrderLineNumber, Quantity -> quantityShipped, UoM -> unitOfMeasure.

Dropped on purpose (2): products.ImageUrl (SC_Data.Product has no image column; the CSV values are currency codes) and salesOrders.Type (SC_Data.SalesOrder has no type column).
Note: SupplyShipment.DeliveryDate is `actualTimeOfArrival` (per ruling), 1667 of 1777 rows are filled; `deliveredDateTime` stays empty.
