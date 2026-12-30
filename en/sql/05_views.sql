/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 05 - Views for Power BI (phase 2 of the project)
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channel  : Internet (the reseller channel stays out of the model: see file 04)
   Purpose  : prepare the tables of the star schema. Power BI will read only these
              views, never the original tables.

   Star schema
     dbo.vw_Sales         fact table: one row per order line
     dbo.vw_Calendar      dimension: one row per day
     dbo.vw_Products      dimension: one row per product sold online
     dbo.vw_Customers     dimension: one row per customer
     dbo.vw_Territories   dimension: one row per sales territory

   Choices based on the exploration (files 01-04)
     - The views do not aggregate: the data stays row by row, and the calculations (shares,
       changes, gross margin %) are done with DAX measures.
     - The gross profit of each row is already calculated: GrossProfit = SalesAmount - TotalProductCost.
     - Column names without spaces; all the keys end with "Key".
     - No currency (the amounts are not converted), no discounts (always zero online),
       no sales reasons (many-to-many relationship, not very informative).
     - The customer view has no name, email, phone or address: they are not needed for the
       analysis.

   How to use it
     1. Run the whole file (F5): it creates or updates the five views.
     2. Look at the four results of section 6 and compare them with the expected values.
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. CALENDAR
--    Only the years with sales (2010-2014), complete: Power BI needs a calendar without gaps.
--    IsFullYear = 1 for 2011, 2012 and 2013: it is used to filter year-over-year comparisons.
-- =====================================================================
CREATE OR ALTER VIEW dbo.vw_Calendar
AS
SELECT
    d.DateKey                                               AS DateKey,         -- integer YYYYMMDD
    d.FullDateAlternateKey                                  AS Date,
    d.CalendarYear                                          AS Year,
    d.CalendarQuarter                                       AS Quarter,
    d.MonthNumberOfYear                                     AS MonthNumber,     -- used to sort the month names
    d.EnglishMonthName                                      AS MonthName,
    d.CalendarYear * 100 + d.MonthNumberOfYear              AS YearMonth,       -- e.g. 201306
    CASE WHEN d.CalendarYear BETWEEN 2011 AND 2013
         THEN 1 ELSE 0 END                                  AS IsFullYear
FROM dbo.DimDate AS d
WHERE d.CalendarYear BETWEEN 2010 AND 2014;
GO


-- =====================================================================
-- 2. PRODUCTS
--    The three product-subcategory-category tables become a single dimension.
--    Only products sold online. Use Model for grouping, not the key: the same model
--    has several keys (sizes, colors and price changes).
-- =====================================================================
CREATE OR ALTER VIEW dbo.vw_Products
AS
SELECT
    p.ProductKey                            AS ProductKey,
    p.EnglishProductName                    AS Product,
    p.ModelName                             AS Model,
    ps.EnglishProductSubcategoryName        AS Subcategory,
    pc.EnglishProductCategoryName           AS Category,
    p.Color                                 AS Color
FROM dbo.DimProduct             AS p
JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
WHERE EXISTS (                                              -- keeps only the products with at least one online sale
    SELECT 1
    FROM dbo.FactInternetSales AS f
    WHERE f.ProductKey = p.ProductKey
);
GO


-- =====================================================================
-- 3. CUSTOMERS
--    Customer data with city and state, occupation, income and two columns calculated from sales:
--    CustomerType (the main segmentation that emerged in files 01 and 03) and the date of the first order.
-- =====================================================================
CREATE OR ALTER VIEW dbo.vw_Customers
AS
-- Step 1: one row per customer with the first order and a flag showing whether they bought a bike
WITH CustomerSummary AS (
    SELECT
        f.CustomerKey,
        CAST(MIN(f.OrderDate) AS DATE)                          AS FirstOrderDate,
        MAX(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN 1 ELSE 0 END)                             AS BoughtBike
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY f.CustomerKey
)
-- Step 2: customer data with the calculated columns
SELECT
    c.CustomerKey                                               AS CustomerKey,
    g.City                                                      AS City,
    g.StateProvinceName                                         AS StateProvince,
    c.EnglishOccupation                                         AS Occupation,
    c.YearlyIncome                                              AS YearlyIncome,
    CASE
        WHEN c.YearlyIncome <  40000 THEN '1. under 40,000'
        WHEN c.YearlyIncome <  70000 THEN '2. 40,000 to 69,999'
        WHEN c.YearlyIncome < 100000 THEN '3. 70,000 to 99,999'
        ELSE                              '4. 100,000 and over'
    END                                                         AS IncomeBand,
    CASE WHEN r.BoughtBike = 1
         THEN 'Bike buyer' ELSE 'Accessories only' END          AS CustomerType,
    r.FirstOrderDate,
    YEAR(r.FirstOrderDate)                                      AS FirstOrderYear
FROM dbo.DimCustomer        AS c
JOIN dbo.DimGeography       AS g   ON c.GeographyKey = g.GeographyKey
JOIN CustomerSummary        AS r   ON c.CustomerKey  = r.CustomerKey;
GO


-- =====================================================================
-- 4. TERRITORIES
--    Three levels: TerritoryGroup > Country > Region. The placeholder row "NA", without sales, is excluded.
--    The country is read from here (file 02: the territory of the sale always matches
--    the customer's).
-- =====================================================================
CREATE OR ALTER VIEW dbo.vw_Territories
AS
SELECT
    t.SalesTerritoryKey         AS TerritoryKey,
    t.SalesTerritoryGroup       AS TerritoryGroup,
    t.SalesTerritoryCountry     AS Country,
    t.SalesTerritoryRegion      AS Region
FROM dbo.DimSalesTerritory AS t
WHERE t.SalesTerritoryCountry <> 'NA';
GO


-- =====================================================================
-- 5. SALES (fact table)
--    One row per order line, with the keys to the four dimensions
--    and the basic measures. No aggregation.
-- =====================================================================
CREATE OR ALTER VIEW dbo.vw_Sales
AS
SELECT
    f.SalesOrderNumber                      AS OrderNumber,
    f.SalesOrderLineNumber                  AS OrderLine,
    f.OrderDateKey                          AS DateKey,
    f.ProductKey                            AS ProductKey,
    f.CustomerKey                           AS CustomerKey,
    f.SalesTerritoryKey                     AS TerritoryKey,
    f.OrderQuantity                         AS Quantity,
    f.SalesAmount                           AS Revenue,
    f.TotalProductCost                      AS Cost,
    f.SalesAmount - f.TotalProductCost      AS GrossProfit
FROM dbo.FactInternetSales AS f;
GO


-- =====================================================================
-- 6. RECONCILIATION
--    The views must return the same numbers found during the exploration.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 6.1 How many rows does each view have, and are the dimension keys unique?
--     In Power BI a dimension must have one row per key: TotalRows = DistinctKeys.
--     Expected: Calendar 1,826, Products 158, Customers 18,484, Territories 10, Sales 60,398.
-- ---------------------------------------------------------------------
SELECT '1. vw_Calendar'    AS ViewName, COUNT(*) AS TotalRows, COUNT(DISTINCT DateKey)      AS DistinctKeys FROM dbo.vw_Calendar
UNION ALL
SELECT '2. vw_Products',                COUNT(*),              COUNT(DISTINCT ProductKey)                   FROM dbo.vw_Products
UNION ALL
SELECT '3. vw_Customers',               COUNT(*),              COUNT(DISTINCT CustomerKey)                  FROM dbo.vw_Customers
UNION ALL
SELECT '4. vw_Territories',             COUNT(*),              COUNT(DISTINCT TerritoryKey)                 FROM dbo.vw_Territories
UNION ALL
SELECT '5. vw_Sales',                   COUNT(*),              COUNT(DISTINCT OrderNumber)                  FROM dbo.vw_Sales
ORDER BY ViewName;

-- For vw_Sales the DistinctKeys column counts the orders: 27,659 expected.

/*
RESULT
- Calendar 1,826, Products 158, Customers 18,484, Territories 10: in every dimension
  rows and distinct keys match, so each key appears only once.
- Sales: 60,398 rows and 27,659 orders, as in file 01.
*/


-- ---------------------------------------------------------------------
-- 6.2 Does every sales row find its match in all four dimensions?
--     Expected: five numbers equal to 60,398.
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                        AS SalesRows,
    COUNT(c.DateKey)                AS RowsWithDate,
    COUNT(p.ProductKey)             AS RowsWithProduct,
    COUNT(k.CustomerKey)            AS RowsWithCustomer,
    COUNT(t.TerritoryKey)           AS RowsWithTerritory
FROM dbo.vw_Sales               AS v
LEFT JOIN dbo.vw_Calendar       AS c   ON v.DateKey      = c.DateKey
LEFT JOIN dbo.vw_Products       AS p   ON v.ProductKey   = p.ProductKey
LEFT JOIN dbo.vw_Customers      AS k   ON v.CustomerKey  = k.CustomerKey
LEFT JOIN dbo.vw_Territories    AS t   ON v.TerritoryKey = t.TerritoryKey;

/*
RESULT
- The five numbers are equal to 60,398: no sales row is left without a date, product,
  customer or territory. Excluding the "NA" row from the territories and the products not
  sold online does not lose any sales.
*/


-- ---------------------------------------------------------------------
-- 6.3 Do the totals by year match file 01 (query 2.1)?
--     Expected: 2011 = 2,216 orders and 7,075,525.93; 2012 = 3,269 and 5,842,485.20;
--               2013 = 21,289 and 16,351,550.34, with gross margin 40.20% - 41.56% - 41.37%.
-- ---------------------------------------------------------------------
SELECT
    c.Year,
    c.IsFullYear,
    COUNT(DISTINCT v.OrderNumber)                           AS OrderCount,
    SUM(v.Quantity)                                         AS UnitsSold,
    CAST(SUM(v.Revenue)     AS DECIMAL(12,2))               AS Revenue,
    CAST(SUM(v.GrossProfit) AS DECIMAL(12,2))               AS GrossProfit,
    CAST(100.0 * SUM(v.GrossProfit) / SUM(v.Revenue)
         AS DECIMAL(5,2))                                   AS GrossMarginPct
FROM dbo.vw_Sales           AS v
JOIN dbo.vw_Calendar        AS c   ON v.DateKey = c.DateKey
GROUP BY c.Year, c.IsFullYear
ORDER BY c.Year;

/*
RESULT
- The totals match file 01 in all five years: 2011 = 2,216 orders and
  7,075,525.93; 2012 = 3,269 and 5,842,485.20; 2013 = 21,289 and 16,351,550.34; gross margin
  40.20% - 41.56% - 41.37%.
- IsFullYear is 1 only for 2011, 2012 and 2013.
*/


-- ---------------------------------------------------------------------
-- 6.4 Does the customer segmentation match files 01 and 03?
--     Expected: 9,132 "Bike buyer" customers and 9,352 "Accessories only", total revenue 29,358,677.23.
-- ---------------------------------------------------------------------
SELECT
    k.CustomerType,
    COUNT(DISTINCT k.CustomerKey)                           AS CustomerCount,
    COUNT(DISTINCT v.OrderNumber)                           AS OrderCount,
    CAST(SUM(v.Revenue) AS DECIMAL(12,2))                   AS Revenue,
    CAST(100.0 * SUM(v.Revenue)
         / SUM(SUM(v.Revenue)) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct
FROM dbo.vw_Sales       AS v
JOIN dbo.vw_Customers   AS k   ON v.CustomerKey = k.CustomerKey
GROUP BY k.CustomerType
ORDER BY k.CustomerType;

/*
RESULT
- 9,132 "Bike buyer" customers and 9,352 "Accessories only", as in files 01 and 03. The orders
  add up to 27,659 and revenue to 29,358,677.22 (one cent of rounding).
- New finding: bike buyers make up 97.85% of revenue (28,726,182.08), accessories-only
  customers 2.15% (632,495.14). This confirms the reading of the Pareto in file 03.

All four checks match the expected values: the views are ready for Power BI.
*/
