/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 01 - Exploration of online sales (phase 1 of the project)
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channel  : Internet (FactInternetSales = online sales to individual customers)
   Purpose  : get to know the data before building the views and the reports.

   Contents
     1. Database overview and basic checks
     2. Annual performance
     3. Product categories
     4. A closer look at bikes
     5. Cross-selling between bikes and accessories
     6. Monthly seasonality
     7. Summary of findings

   Definitions used throughout the file
     Revenue        = SalesAmount
     Gross profit   = SalesAmount - TotalProductCost
                      (excludes taxes, freight and operating costs)
     Gross margin % = Gross profit / Revenue
     Full years     = 2011, 2012 and 2013. 2010 (3 days) and 2014 (January only)
                      are incomplete and are left out of year-over-year comparisons.

   The comments on the results separate FACTS (what the result shows)
   from HYPOTHESES (interpretations still to be verified).
   The figures quoted in the comments are the results of the queries in this file.
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. DATABASE OVERVIEW AND BASIC CHECKS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 Which tables does the database contain, and how many rows do they have?
-- ---------------------------------------------------------------------
SELECT
    t.name      AS TableName,
    SUM(p.rows) AS TotalRows
FROM sys.tables     AS t
JOIN sys.partitions AS p
    ON  t.object_id = p.object_id
    AND p.index_id IN (0, 1)        -- 0 = heap, 1 = clustered index: each row is counted only once
GROUP BY t.name
ORDER BY t.name;

/*
The database contains 31 tables. Those used in the project:

FACT TABLES
- FactInternetSales        60,398 rows    online sales to individual customers, one row per order line:
                                          quantity, price, discount, cost and revenue. This is the central table.
- FactResellerSales        60,855 rows    sales to resellers, with the same structure.
- FactInternetSalesReason  64,515 rows    bridge table between online order lines and sales reasons.
- FactSalesQuota              163 rows    sales targets assigned to salespeople by period.

DIMENSIONS
- DimDate                   3,652 rows    calendar, one row per day.
- DimProduct                  606 rows    products, linked to DimProductSubcategory (37 rows) and to
                                          DimProductCategory (4: Bikes, Accessories, Clothing, Components).
- DimCustomer              18,484 rows    individual customers of the online channel, linked to DimGeography (655).
- DimSalesTerritory            11 rows    sales territories on three levels: region, country, group.
- DimPromotion (16), DimReseller (701), DimSalesReason (10)
                                          promotions, resellers, sales reasons.

HOW THE TABLES ARE LINKED

DimSalesReason (contains 10 sales reasons) ->
FactInternetSalesReason (contains the reasons and the sales orders) ->
FactInternetSales (contains the sales orders)

FactInternetSalesReason is a bridge table that links DimSalesReason to FactInternetSales.
One order can have many reasons, and one reason can apply to many orders.

One row of FactInternetSales can match several rows of FactInternetSalesReason, only one row,
or none at all.

If, for example, an order line has two sales reasons, one might think of writing it twice in the
sales table. In that case, however, the revenue, cost and units of that line would be counted
twice and the totals would be wrong; all the sales columns would also be repeated, taking up
more memory.
This is why the reasons are handled with two separate tables: DimSalesReason contains the list of
reasons, each written only once, while FactInternetSalesReason contains only the keys that link
each order line to its reasons. This way the sales table keeps one row per order line.

There are two sales fact tables: FactInternetSales, with the online sales, which generate 96.4% of
gross profit in 2011-2013 (file 04), and FactResellerSales, with the sales to resellers. After an
initial exploration we will focus on online sales only, since they generate most of the gross
profit.

DimProduct -> DimProductSubcategory -> DimProductCategory
The product sits at the bottom of the chain and the category at the top, with the subcategory in between.
The product is split into three chained tables: this shape is called a snowflake.
DimProduct is linked to both sales tables (FactInternetSales, FactResellerSales).

The calendar table DimDate is linked to both sales tables
(FactInternetSales, FactResellerSales).

DimSalesTerritory is less detailed than DimGeography.
DimSalesTerritory has 11 rows: 10 sales territories and one placeholder row, "NA" (file 02).
DimGeography has 655 rows, one for each location.

DimGeography, which has more geographic detail, is linked to DimCustomer (the customer table).
DimSalesTerritory, which has less geographic detail, is linked to both sales tables
(FactInternetSales, FactResellerSales).

Besides customers, DimGeography is also linked to the reseller table (DimReseller).
DimReseller, in turn, is linked to FactResellerSales.

DimCurrency is a table with 105 rows and contains the list of world currencies.
DimCurrency is linked to both sales tables (FactInternetSales, FactResellerSales).

DimPromotion is a table with 16 rows that contains the list of promotions (discounts).
DimPromotion is linked to both sales tables (FactInternetSales, FactResellerSales).
*/


-- ---------------------------------------------------------------------
-- 1.2 What does a sales row look like? (preview: 10 rows are enough)
-- ---------------------------------------------------------------------
SELECT TOP (10) *
FROM dbo.FactInternetSales
ORDER BY OrderDateKey, SalesOrderNumber, SalesOrderLineNumber;

/*
Columns I will use: OrderQuantity (units), SalesAmount (revenue), TotalProductCost (cost),
ExtendedAmount (list amount), DiscountAmount (discount) and SalesOrderNumber (order number:
one order can span several rows). TaxAmt (taxes) and Freight (shipping) are separate columns
and are not part of gross profit.
*/


-- ---------------------------------------------------------------------
-- 1.3 How large is the table, and which period does it cover?
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                            AS SalesRows,
    COUNT(DISTINCT SalesOrderNumber)    AS OrderCount,
    COUNT(DISTINCT CustomerKey)         AS CustomerCount,
    COUNT(DISTINCT ProductKey)          AS ProductCount,
    CAST(MIN(OrderDate) AS DATE)        AS FirstOrder,
    CAST(MAX(OrderDate) AS DATE)        AS LastOrder
FROM dbo.FactInternetSales;

/*
FACTS
- 60,398 sales rows, 27,659 orders, 18,484 customers and 158 products sold.
  On average, 2.2 rows per order (60,398 / 27,659) and 1.5 orders per customer (27,659 / 18,484).
- First order on December 29, 2010, last order on January 28, 2014: 2010 covers only 3 days
  and 2014 only January. The totals of these two years cannot be compared with the others.
*/


-- ---------------------------------------------------------------------
-- 1.4 Does the calendar cover the whole sales period?
-- ---------------------------------------------------------------------

-- Let's look at the first 10 rows of the calendar
SELECT TOP (10) * FROM DimDate;


SELECT
    MIN(FullDateAlternateKey)   AS FirstDay,
    MAX(FullDateAlternateKey)   AS LastDay,
    COUNT(*)                    AS DayCount
FROM dbo.DimDate;

/*
FACT
- The calendar runs from January 1, 2005 to December 31, 2014: 3,652 days, that is ten years
  without gaps. It contains all the sales dates.
*/


-- ---------------------------------------------------------------------
-- 1.5 Quality check: do I lose sales rows when I join the dimensions?
--     With LEFT JOIN the sales row always stays; if the date, the subcategory or the category
--     is missing, the dimension column is NULL and COUNT(column) does not count it.
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                        AS SalesRows,
    COUNT(d.DateKey)                AS RowsWithDate,
    COUNT(ps.ProductSubcategoryKey) AS RowsWithSubcategory,
    COUNT(pc.ProductCategoryKey)    AS RowsWithCategory
FROM dbo.FactInternetSales          AS f
LEFT JOIN dbo.DimDate               AS d   ON f.OrderDateKey          = d.DateKey
LEFT JOIN dbo.DimProduct            AS p   ON f.ProductKey            = p.ProductKey
LEFT JOIN dbo.DimProductSubcategory AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
LEFT JOIN dbo.DimProductCategory    AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey;

/*
FACT
The four numbers match (60,398): every sales row has its date, its subcategory and its
category. In the following queries I can use regular JOINs without losing sales.

EXPLANATION
In the product table, a product may have ProductSubcategoryKey = NULL.
In that case its row finds no match in the subcategory table and, as a consequence,
none in the category table either.
The same happens when ProductSubcategoryKey contains a value that does not exist
in the subcategory table (an "orphan" key).

What happens to the sales row depends on the type of JOIN:
- with a regular JOIN (INNER) the row is dropped without any warning
  and the totals are understated;
- with a LEFT JOIN the row stays, but the subcategory and category columns are NULL.

The check with LEFT JOIN and COUNT(dimension column) is meant to count exactly
these rows: if the counts match COUNT(*), regular JOINs do not lose any sales.

Suppose we join the sales table with the product table
(ON FactInternetSales.ProductKey = DimProduct.ProductKey) and that, for a certain product,
the subcategory in DimProduct is NULL.

The resulting table will still contain the sales row, with the amount and the name
of the product, but with a NULL subcategory.

If we compare COUNT(*) with COUNT(ProductSubcategoryKey), the second will be lower
by one: the rows are the same, but COUNT(column) does not count NULL values.
This difference shows how many sales have no subcategory.

Let's add one more step: a regular JOIN with DimProductSubcategory
(ON DimProduct.ProductSubcategoryKey = DimProductSubcategory.ProductSubcategoryKey).
Where ProductSubcategoryKey is NULL, the condition NULL = value is never true: the sales
row is dropped without any warning and the totals are understated.
The same applies if we then add the DimProductCategory table.

There are several ways to handle this:
- use LEFT JOIN towards subcategory and category, so that the row stays, and replace
  the NULLs with a label, for example ISNULL(..., 'Missing subcategory');
- fix the master data at the source, assigning the right subcategory to the product;
- exclude the rows, but only as a deliberate and documented choice.

In our database the four counts match (60,398).
The check is needed because in DimProduct the subcategory can be NULL: a product
without a subcategory would disappear from every query that uses a regular JOIN.
That would lose sales rows and understate revenue.
The numbers match, so in the following queries I can use JOIN without losing sales.
*/


-- =====================================================================
-- 2. ANNUAL PERFORMANCE
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2.1 How did orders, revenue and gross profit perform year by year?
-- ---------------------------------------------------------------------
SELECT
    d.CalendarYear                                          AS Year,
    COUNT(DISTINCT d.MonthNumberOfYear)                     AS MonthsWithSales,
    COUNT(DISTINCT f.SalesOrderNumber)                      AS OrderCount,        -- one order can have several rows
    SUM(f.OrderQuantity)                                    AS UnitsSold,
    CAST(SUM(f.SalesAmount)      AS DECIMAL(12,2))          AS Revenue,           -- two decimals: the original MONEY column has four
    CAST(SUM(f.TotalProductCost) AS DECIMAL(12,2))          AS Cost,
    CAST(SUM(f.SalesAmount - f.TotalProductCost)
         AS DECIMAL(12,2))                                  AS GrossProfit,       -- revenue - cost
    CAST(100.0 * SUM(f.SalesAmount - f.TotalProductCost)
         / SUM(f.SalesAmount) AS DECIMAL(5,2))              AS GrossMarginPct,    -- gross profit / revenue
    CAST(SUM(f.SalesAmount)
         / COUNT(DISTINCT f.SalesOrderNumber)
         AS DECIMAL(10,2))                                  AS AvgOrderValue
FROM dbo.FactInternetSales  AS f
JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
GROUP BY d.CalendarYear
ORDER BY Year;

/*
FACTS
- 2010 and 2014 have sales in a single month: they are incomplete years. Year-over-year
  comparisons use only 2011, 2012 and 2013.
- Check: the sum of orders by year (14 + 2,216 + 3,269 + 21,289 + 871 = 27,659)
  matches the total of query 1.3.
- 2011 -> 2012: orders go up (2,216 -> 3,269, +48%) but revenue goes down
  (7.08 -> 5.84 million, -17%). The average order value drops from 3,192.93 to 1,787.24.
- 2012 -> 2013: orders go from 3,269 to 21,289 (6.5 times) and revenue almost
  triples (16.35 million). The average order value drops again, to 768.08.
- In 2011 units and orders are the same (2,216): every order contains a single unit.
  In 2013 there are 52,801 units over 21,289 orders, about 2.5 per order.
- The gross margin % is stable in the three full years: 40.20% - 41.56% - 41.37%.
- In 2014 the gross margin % rises to 55.92% and the average order value collapses to 52.46.

OPEN QUESTIONS (answered in the following sections)
- Why are there more orders but less revenue in 2012?                       -> section 4
- Why do orders surge and the average order value collapse in 2013?         -> sections 3 and 5
- Why is the 2014 gross margin % so high?                                   -> section 3
*/


-- =====================================================================
-- 3. PRODUCT CATEGORIES
-- =====================================================================

-- ---------------------------------------------------------------------
-- 3.1 What share of the year's units, revenue and gross profit does each category represent?
-- ---------------------------------------------------------------------

-- Every row of FactInternetSales has a quantity of one.
SELECT DISTINCT(OrderQuantity) FROM  dbo.FactInternetSales;


-- Step 1: totals by year and category
WITH ByCategory AS (
    SELECT
        d.CalendarYear                              AS Year,
        pc.EnglishProductCategoryName               AS Category,
        COUNT(DISTINCT f.SalesOrderNumber)          AS OrderCount,
        SUM(f.OrderQuantity)                        AS UnitsSold,
        SUM(f.SalesAmount)                          AS Revenue,
        SUM(f.SalesAmount - f.TotalProductCost)     AS GrossProfit
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY d.CalendarYear, pc.EnglishProductCategoryName
)

-- Step 2: gross margin % and shares of the year's total
--         SUM(...) OVER (PARTITION BY Year) = total of all categories in the same year
SELECT
    Year,
    Category,
    OrderCount,
    UnitsSold,
    CAST(Revenue     AS DECIMAL(12,2))                      AS Revenue,
    CAST(GrossProfit AS DECIMAL(12,2))                      AS GrossProfit,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))     AS GrossMarginPct,
    CAST(100.0 * UnitsSold
         / SUM(UnitsSold) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS UnitsSharePct,
    CAST(100.0 * Revenue
         / SUM(Revenue) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(100.0 * GrossProfit
         / SUM(GrossProfit) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS GrossProfitSharePct
FROM ByCategory
ORDER BY Year, Revenue DESC;

/*
FACTS
- Until 2011 only bikes are sold. Accessories and Clothing appear in 2012 with minimal
  numbers (56 and 20 orders) and take off in 2013 (17,378 and 7,125 orders).
- One thing would be unusual for a real store: for the Bikes category OrderCount equals
  UnitsSold. Every order that contains a bike contains exactly one.
- 2013: bikes are 18.38% of units but 93.93% of revenue and 91.90% of gross profit.
  Accessories are 65.17% of units, 4.09% of revenue and 6.18% of gross profit.
  Clothing is the smallest category: 16.45% of units and 1.98% of revenue.
- Gross margin %: Accessories 62.60% (identical every year), Bikes 40.20% - 41.55% - 40.48% in
  the three full years, Clothing between 32.55% and 42.68%.
  How to read it: 41% means that out of 100 of revenue, 41 is left after the cost of the product.
- 2014: no bikes sold (see 3.2).
- In 2013 the sum of orders by category (9,706 + 17,378 + 7,125 = 34,209) exceeds the total
  number of orders (21,289): an order with a bike and a helmet is counted both in Bikes and in
  Accessories. Distinct counts cannot be added up across groups.

HYPOTHESES
- The business depends almost entirely on bikes (concentration risk).
- Accessories look like a complementary product: many orders, little revenue.
  I check this in section 5.
- An accessories margin that is identical every year suggests a fixed markup on all the
  products in the category: normal in a sample dataset, worth flagging in a real company.
*/


-- ---------------------------------------------------------------------
-- 3.2 From when to when is each category sold?
-- ---------------------------------------------------------------------
SELECT
    pc.EnglishProductCategoryName       AS Category,
    CAST(MIN(f.OrderDate) AS DATE)      AS FirstSale,
    CAST(MAX(f.OrderDate) AS DATE)      AS LastSale
FROM dbo.FactInternetSales      AS f
JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
GROUP BY pc.EnglishProductCategoryName
ORDER BY FirstSale;

/*
FACTS
- Bikes: first sale on December 29, 2010, last sale on December 28, 2013. In the last month of
  data (up to January 28, 2014) not a single bike is sold.
- Accessories and Clothing start on the same day, December 28, 2012, and continue until the
  last day of data. Their 2012 figures therefore cover only 4 days.
- This explains the 2014 gross margin % (55.92%): in January 2014 only accessories (62.60%)
  and clothing (42.68%) are sold. It is a mix effect, not an increase in profitability.

HYPOTHESES
- The bike series seems to be cut off one month before the other categories: after three years
  of continuous sales, this is almost certainly a limitation of the sample dataset. In a real
  company, a month without bikes would be an anomaly to report immediately.
- The last 3 days of December are missing for bikes in 2013: the effect on the annual totals
  should be small.
*/


-- =====================================================================
-- 4. A CLOSER LOOK AT BIKES
--    Bikes are 94% of revenue: here I look for the cause of the 2012 decline
-- =====================================================================

-- ---------------------------------------------------------------------
-- 4.1 How do volumes, average price, gross margin and share change for the three bike lines?
-- ---------------------------------------------------------------------

-- Step 1: totals by year and subcategory (bikes only, full years only)
WITH Totals AS (
    SELECT
        d.CalendarYear                              AS Year,
        ps.EnglishProductSubcategoryName            AS Subcategory,
        SUM(f.OrderQuantity)                        AS UnitsSold,
        SUM(f.SalesAmount)                          AS Revenue,
        SUM(f.SalesAmount - f.TotalProductCost)     AS GrossProfit
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE pc.EnglishProductCategoryName = 'Bikes'
      AND d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, ps.EnglishProductSubcategoryName
),

-- Step 2: metrics calculated on the totals
Metrics AS (
    SELECT
        Year,
        Subcategory,
        UnitsSold,
        Revenue,
        Revenue / UnitsSold                                             AS AvgPrice,
        100.0 * GrossProfit / Revenue                                   AS GrossMarginPct,
        100.0 * Revenue / SUM(Revenue) OVER (PARTITION BY Year)         AS SharePct     -- share of the year's bike revenue
    FROM Totals
),

-- Step 3: next to each row, the previous year's values for the same subcategory
Comparison AS (
    SELECT
        *,
        LAG(Revenue)        OVER (PARTITION BY Subcategory ORDER BY Year)   AS PrevRevenue,
        LAG(GrossMarginPct) OVER (PARTITION BY Subcategory ORDER BY Year)   AS PrevGrossMarginPct,
        LAG(SharePct)       OVER (PARTITION BY Subcategory ORDER BY Year)   AS PrevSharePct
    FROM Metrics
)

-- Step 4: result with the changes (NULL in the first year of each subcategory)
SELECT
    Subcategory,
    Year,
    UnitsSold,
    CAST(Revenue AS DECIMAL(12,2))                            AS Revenue,
    CAST(100.0 * (Revenue - PrevRevenue)  -- if PrevRevenue is NULL, RevenueYoYPct is NULL
         / NULLIF(PrevRevenue, 0) AS DECIMAL(9,2))            AS RevenueYoYPct,     -- % change; if PrevRevenue is 0, NULLIF returns NULL and avoids a division by zero
    CAST(AvgPrice       AS DECIMAL(10,2))                     AS AvgPrice,
    CAST(GrossMarginPct AS DECIMAL(5,2))                      AS GrossMarginPct,
    CAST(GrossMarginPct - PrevGrossMarginPct AS DECIMAL(5,2)) AS GrossMarginYoYPP,  -- change in percentage points
    CAST(SharePct AS DECIMAL(5,2))                            AS SharePct,
    CAST(SharePct - PrevSharePct AS DECIMAL(5,2))             AS ShareYoYPP         -- change in percentage points
FROM Comparison
ORDER BY Subcategory, Year;

/*
FACTS

- The first thing to notice is that the average price of the products sold falls markedly over
  the years for the Mountain Bikes and Road Bikes lines, while for Touring Bikes it rises
  slightly (but only 13 units are sold in 2012). For Mountain and Road there are two possible
  explanations: cheaper models or discounts. I check them in 4.2 and 4.3.
- Total bikes sold: 2,216 (in 2011) -> 3,269 (in 2012) -> 9,706 (in 2013).
  In 2011 there are only Road and Mountain;
  Touring appears in 2012 with 13 units.
- Share of bike revenue:  Road      81.17% (in 2011) -> 60.87% (in 2012) -> 33.83% (in 2013)
                          Mountain  18.83% (in 2011) -> 38.76% (in 2012) -> 41.28% (in 2013)
                          Touring     -    (in 2011) ->  0.37% (in 2012) -> 24.89% (in 2013)
  In 2013 revenue is spread over three lines: the concentration on Road has decreased.
- Mountain: the highest gross margin % every year (43.77% -> 46.02% -> 45.45%). In 2013 it is the
  top line by revenue (6.34 million against 5.20 for Road) even though it sells fewer units than
  Road (3,472 against 4,080).
- Road: revenue falls by 38.10% in 2012 and recovers by 46.17% in 2013. The average price drops
  (3,153.85 -> 1,647.30 -> 1,273.55) and the gross margin % goes from 39.37% to 36.36%
  (-2.37 points in 2013 alone).
- The average price of Mountain bikes also falls (3,373.08 -> 2,061.40 -> 1,826.04), but their
  gross margin % holds.
- The overall gross margin % of bikes is stable (40.20% - 41.55% - 40.48%), but it hides two
  opposite trends: Road loses profitability, while Mountain (more profitable) gains share.

CAUTION
- The 2013 change for Touring (+17,774%) is not meaningful: only 13 Touring bikes were sold
  in 2012.

QUESTION
- Does the average price fall because of discounts or because cheaper models are sold?
  The subcategory does not tell: I need to go down to the single model (4.2 and 4.3).
*/


-- ---------------------------------------------------------------------
-- 4.2 Does the average bike price fall because of discounts?
-- ---------------------------------------------------------------------
SELECT
    d.CalendarYear                                      AS Year,
    CAST(SUM(f.ExtendedAmount) AS DECIMAL(12,2))        AS ListAmount,          -- price x quantity, before discounts
    CAST(SUM(f.DiscountAmount) AS DECIMAL(12,2))        AS Discounts,
    CAST(SUM(f.SalesAmount)    AS DECIMAL(12,2))        AS Revenue,
    MAX(f.UnitPriceDiscountPct)                         AS MaxDiscountPct
FROM dbo.FactInternetSales      AS f
JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
WHERE pc.EnglishProductCategoryName = 'Bikes'
  AND d.CalendarYear BETWEEN 2011 AND 2013
GROUP BY d.CalendarYear
ORDER BY Year;

/*
FACT
- Zero discounts in all three years (Discounts = 0.00 and MaxDiscountPct = 0): list amount and
  revenue are the same. On the Internet channel, bikes are sold at full price.
  So the average bike price falls because cheaper models are sold.
*/


-- ---------------------------------------------------------------------
-- 4.3 Did the prices of the single models go down, or did the models sold change?
-- ---------------------------------------------------------------------
SELECT
    ps.EnglishProductSubcategoryName                        AS Subcategory,
    p.ModelName                                             AS Model,
    d.CalendarYear                                          AS Year,
    SUM(f.OrderQuantity)                                    AS UnitsSold,
    CAST(SUM(f.SalesAmount) AS DECIMAL(12,2))               AS Revenue,
    CAST(SUM(f.SalesAmount) / SUM(f.OrderQuantity)
         AS DECIMAL(10,2))                                  AS AvgPrice,
    CAST(MIN(f.UnitPrice) AS DECIMAL(10,2))                 AS MinPrice,
    CAST(MAX(f.UnitPrice) AS DECIMAL(10,2))                 AS MaxPrice,
    CAST(100.0 * SUM(f.SalesAmount - f.TotalProductCost)
         / SUM(f.SalesAmount) AS DECIMAL(5,2))              AS GrossMarginPct
FROM dbo.FactInternetSales      AS f
JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
WHERE pc.EnglishProductCategoryName = 'Bikes'
  AND d.CalendarYear BETWEEN 2011 AND 2013
GROUP BY ps.EnglishProductSubcategoryName, p.ModelName, d.CalendarYear
ORDER BY Subcategory, Model, Year;

/*
FACTS
- The average prices by bike line did not fall because the prices of existing models were cut,
  but because two expensive models were removed from the price list: Road-150 and Mountain-100.
  These models were on sale in 2011 and were dropped in the following years.
  The prices of the remaining models stayed the same or increased.
- In 2011 revenue depends on two premium models: Road-150 (1,544 units at 3,578.27, that is
  5.52 million) and Mountain-100 (391 units at about 3,387, that is 1.32 million). Together
  they make up 96.8% of 2011 revenue. Among the full years, they are sold only in 2011.
- In 2012 less expensive models are sold in their place: Mountain-200 (about 2,065),
  Road-250 (about 2,279), Road-550-W (about 1,002) and Road-650 (782.99).
- The price of a single model never goes down: MinPrice and MaxPrice stay the same or
  go up. Where they change, the increase is 12%:
      Mountain-200   2,049.10 -> 2,294.99        Road-550-W   1,000.44 -> 1,120.49
      Road-250       2,181.56 -> 2,443.35        Road-650       699.10 ->   782.99
- Seven models have very few units in 2012 (from 1 to 11) and full volumes in 2013:
  Mountain-400-W, Mountain-500, Road-350-W, Road-750 and the three Touring models. They are the
  new range, with prices from 539.99 to 2,384.07: in 2013 it accounts for 5,529 units out of
  9,706 (57%). Road-650, on the other hand, is no longer sold in 2013.
- In 2013 the gross margin % is the same for all the models of a line
  (Road 36.36%, Mountain 45.45%, Touring 37.84%).
- For the Road models sold in both 2012 and 2013, the gross margin % falls even though the price
  does not (Road-250 from 38.80% to 36.36%, Road-550-W from 39.42% to 36.36%): the average cost
  per unit grew more than the average price.

CONCLUSION
- The fall in the average price does not come from discounts (4.2) or from price cuts: it is a
  mix effect. The most expensive models leave and cheaper models come in. This answers the
  question of section 2: in 2012, 48% more bikes are sold, but at an average price of 1,786
  against 3,193 the year before.

HYPOTHESES
- The catalog seems to change every year at the end of December: the new models appear with few
  units in their launch year (in 2011: Mountain-200 4 units, Road-250 15, Road-550-W 2),
  like the accessories launched on December 28, 2012.
- Identical margins within a line suggest a "cost + fixed markup" rule, typical of a sample
  dataset.
*/


-- =====================================================================
-- 5. CROSS-SELLING BETWEEN BIKES AND ACCESSORIES
--    Are accessories sold together with bikes? How much value do they add?
-- =====================================================================

-- ---------------------------------------------------------------------
-- 5.1 What types of order are there in 2013, and how much are they worth?
--     (2013 is the only full year with all the categories on sale)
-- ---------------------------------------------------------------------

-- Step 1: one row per order, with revenue split between bikes and everything else
WITH Orders AS (
    SELECT
        f.SalesOrderNumber                                      AS OrderNumber,
        f.CustomerKey                                           AS Customer,
        SUM(CASE WHEN pc.EnglishProductCategoryName =  'Bikes'   -- adds up only the bike rows
                 THEN f.SalesAmount ELSE 0 END)                 AS BikeRevenue,
        SUM(CASE WHEN pc.EnglishProductCategoryName <> 'Bikes'
                 THEN f.SalesAmount ELSE 0 END)                 AS OtherRevenue,
        SUM(f.SalesAmount)                                      AS OrderRevenue,
        SUM(f.SalesAmount - f.TotalProductCost)                 AS OrderGrossProfit
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE d.CalendarYear = 2013
    GROUP BY f.SalesOrderNumber, f.CustomerKey  -- every column in the SELECT without an aggregate function must be in the GROUP BY
),

-- Step 2: classify each order by its contents
ClassifiedOrders AS (
    SELECT
        *,
        CASE
            WHEN BikeRevenue > 0 AND OtherRevenue > 0 THEN '2. Bike + accessories/clothing'
            WHEN BikeRevenue > 0                      THEN '1. Bike only'
            ELSE                                           '3. Accessories/clothing only'
        END                                                     AS OrderType
    FROM Orders
)

-- Step 3: metrics by order type
-- CAST AS DECIMAL rounds the number to two decimals
-- SUM(COUNT(*)) OVER () = sum of the counts of all types, i.e. the total number of orders (1205+8501+11583)
SELECT
    OrderType,
    COUNT(*)                                                AS OrderCount,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER ()
         AS DECIMAL(5,2))                                   AS OrderSharePct,
    COUNT(DISTINCT Customer)                                AS CustomerCount,
    CAST(SUM(OrderRevenue) AS DECIMAL(12,2))                AS Revenue,
    CAST(100.0 * SUM(OrderRevenue)
         / SUM(SUM(OrderRevenue)) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(AVG(OrderRevenue) AS DECIMAL(10,2))                AS AvgOrderValue,
    CAST(AVG(BikeRevenue)  AS DECIMAL(10,2))                AS AvgBikePart,
    CAST(AVG(OtherRevenue) AS DECIMAL(10,2))                AS AvgOtherPart,
    CAST(100.0 * SUM(OrderGrossProfit) / SUM(OrderRevenue)
         AS DECIMAL(5,2))                                   AS GrossMarginPct
FROM ClassifiedOrders
GROUP BY OrderType
ORDER BY OrderType;

/*
FACTS (2013)
- Accessories/clothing only: 11,583 orders, 54.41% of the total, but only 3.59% of revenue
  (average value 50.66).
- Bike + accessories/clothing: 8,501 orders (39.93%) that make up 85.11% of revenue.
- Among the orders with a bike (1,205 + 8,501 = 9,706), 87.58% also contain accessories
  or clothing: buying them together is the rule.
- A mixed order is worth 1,637.09 on average, against 1,533.47 for a bike-only order
  (+103.62, that is +6.8%). Of this difference, only 47.67 comes from accessories and clothing
  (2.9% of the order); the other 55.95 comes from slightly more expensive bikes.
- Gross margin %: 40.08% bike only, 40.92% mixed orders, 56.31% accessories/clothing only.
- Customers cannot be added up across the three types (1,178 + 7,633 + 8,846 = 17,657): the same
  customer can appear in several types, for example with one bike-only order and one mixed order.
- Check: the three types add up to 21,289 orders, the 2013 total of query 2.1.

INTERPRETATION
- Buying a bike together with accessories is very common but adds little value to the order.
*/


-- ---------------------------------------------------------------------
-- 5.2 Are bike buyers and accessories-only buyers the same customers?
--     (whole period)
-- ---------------------------------------------------------------------

-- Step 1: one row per order: does it contain at least one bike? (1 = yes, 0 = no)
WITH Orders AS (
    SELECT
        f.SalesOrderNumber                                      AS OrderNumber,
        f.CustomerKey                                           AS Customer,
        MAX(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN 1 ELSE 0 END)                             AS HasBike
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY f.SalesOrderNumber, f.CustomerKey
),

-- Note: counting an order as "with a bike" does not rule out that it also contains accessories.
-- Step 2: one row per customer: how many orders with a bike and how many without
Customers AS (
    SELECT
        Customer,
        SUM(HasBike)                AS OrdersWithBike,
        SUM(1 - HasBike)            AS OrdersWithoutBike
    FROM Orders
    GROUP BY Customer
)

-- Step 3: how many customers for each behavior
SELECT
    COUNT(*)                                                    AS TotalCustomers,
    SUM(CASE WHEN OrdersWithBike > 0 AND OrdersWithoutBike = 0
             THEN 1 ELSE 0 END)                                 AS BikeInEveryOrder,
    SUM(CASE WHEN OrdersWithBike = 0 AND OrdersWithoutBike > 0
             THEN 1 ELSE 0 END)                                 AS NoBikeInAnyOrder,
    SUM(CASE WHEN OrdersWithBike > 0 AND OrdersWithoutBike > 0
             THEN 1 ELSE 0 END)                                 AS BothOrderTypes
FROM Customers;

/*
FACTS
- Out of 18,484 customers, 9,132 (49.4%) placed only orders with a bike and 9,352 (50.6%) only
  orders without a bike.
- BothOrderTypes = 0: over the whole period no customer placed both orders with a bike and
  orders without one. The two populations are separate.
- So in the data there is no customer who starts with an accessories-only order and then buys a
  bike, and no customer who starts with a bike and then comes back to buy accessories only.
  This does not mean that a customer never bought both a bike and an accessory in the same order.
- Anyone who bought a bike at least once has a bike in every one of their orders, on its own or
  together with accessories. If they came back and bought accessories, that same order also
  contains a new bike.
- Anyone who did not buy a bike in their first purchase does not buy one later either.

HYPOTHESES
- Such a clear-cut separation is very unlikely in reality: it is most probably a feature of the
  sample dataset. I report it as a limitation of the analysis.
*/


-- ---------------------------------------------------------------------
-- 5.3 Do customers who started with a bike come back to buy accessories?
-- ---------------------------------------------------------------------

-- Step 1: one row per order, numbered over time for each customer (1 = first order)
--         An order has a single date: MIN is needed only because we are inside a GROUP BY
WITH Orders AS (
    SELECT
        f.CustomerKey                                           AS Customer,
        f.SalesOrderNumber                                      AS OrderNumber,
        YEAR(MIN(f.OrderDate))                                  AS OrderYear,
        MAX(CASE WHEN pc.EnglishProductCategoryName =  'Bikes'
                 THEN 1 ELSE 0 END)                             AS HasBike,
        MAX(CASE WHEN pc.EnglishProductCategoryName <> 'Bikes'
                 THEN 1 ELSE 0 END)                             AS HasOther,
        -- OrderSequence: numbers each customer's orders over time (1 = first order)
        --   ROW_NUMBER()                assigns a sequential number to the rows: 1, 2, 3...
        --   OVER ( ... )                says which rows to number and in what order (the "window")
        --   PARTITION BY f.CustomerKey  the numbering restarts from 1 for each customer
        --   ORDER BY MIN(f.OrderDate)   within each customer, numbers from the oldest order to the newest
        --   , f.SalesOrderNumber        tie-breaker if two orders have the same date
        ROW_NUMBER() OVER (PARTITION BY f.CustomerKey
                           ORDER BY MIN(f.OrderDate), f.SalesOrderNumber)   AS OrderSequence
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY f.CustomerKey, f.SalesOrderNumber
),


/*
EXAMPLE (made-up order)

The order lines before the GROUP BY:

  Customer  OrderNumber  OrderDate   Category     CASE Bikes  CASE <> Bikes
  --------  -----------  ----------  -----------  ----------  -------------
  11500     SO51900      2013-04-12  Bikes        1           0
  11500     SO51900      2013-04-12  Accessories  0           1
  11500     SO51900      2013-04-12  Clothing     0           1

After the GROUP BY they become a single row:

  Customer  OrderNumber  OrderYear  HasBike  HasOther  OrderSequence
  --------  -----------  ---------  -------  --------  -------------
  11500     SO51900      2013       1        1         2 (if it is their second order)
*/


-- Step 2: one row per customer, with the first order and any returns
Customers AS (
    SELECT
        Customer,
        MIN(OrderYear)                                          AS FirstOrderYear,
        MAX(CASE WHEN OrderSequence = 1 AND HasBike = 1
                 THEN 1 ELSE 0 END)                             AS FirstOrderHasBike,
        MAX(CASE WHEN OrderSequence > 1 AND HasOther = 1
                 THEN 1 ELSE 0 END)                             AS ReturnedForAccessories
    FROM Orders
    GROUP BY Customer
)

-- Step 3: among the customers who started with a bike in 2011-2012, how many came back?
SELECT
    COUNT(*)                                                AS StartedWithBike,
    SUM(ReturnedForAccessories)                             AS CustomersReturnedForAccessories,
    CAST(100.0 * SUM(ReturnedForAccessories) / COUNT(*)
         AS DECIMAL(5,2))                                   AS ReturnedForAccessoriesPct
FROM Customers
WHERE FirstOrderHasBike = 1
  AND FirstOrderYear IN (2011, 2012);

/*
FACTS
- 5,441 customers started with a bike in 2011-2012. Of these, 4,377 (80.44%) later placed at
  least one more order with accessories or clothing.
  Because of result 5.2, that order always contains another bike too.
- I consider only those who started in 2011-2012 because the 2013 customers had little time to
  come back.
- Accessories are sold from December 28, 2012 and bikes until December 28, 2013 (3.2):
  so all these returns happen within those twelve months.

HYPOTHESES
- Repeat bike purchases that are so frequent (anyone who started with a bike and comes back always
  buys another one) and concentrated in a single year are not very realistic: another sign that
  this is sample data.
*/


-- ---------------------------------------------------------------------
-- 5.4 Which products most often end up in the same order as a bike? (2013)
-- ---------------------------------------------------------------------

-- Step 1: 2013 orders that contain at least one bike
WITH OrdersWithBike AS (
    SELECT DISTINCT
        f.SalesOrderNumber                                  AS OrderNumber
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE pc.EnglishProductCategoryName = 'Bikes'
      AND d.CalendarYear = 2013
)

-- Step 2: the 5 non-bike subcategories that appear most often in those orders
SELECT TOP (5)
    ps.EnglishProductSubcategoryName                        AS Subcategory,
    COUNT(DISTINCT f.SalesOrderNumber)                      AS OrderCount,
    CAST(100.0 * COUNT(DISTINCT f.SalesOrderNumber)  -- the JOIN keeps only orders with a bike: counts those that contain the subcategory
         / (SELECT COUNT(*) FROM OrdersWithBike)     -- separate subquery: the total number of orders with a bike, not filtered by subcategory
         AS DECIMAL(5,2))                                   AS PctOfOrdersWithBike  -- out of 100 orders with a bike
FROM dbo.FactInternetSales      AS f
JOIN OrdersWithBike             AS o   ON f.SalesOrderNumber      = o.OrderNumber       -- only orders with a bike
JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
WHERE pc.EnglishProductCategoryName <> 'Bikes'                                          -- what is bought along with the bike
GROUP BY ps.EnglishProductSubcategoryName
ORDER BY OrderCount DESC;

/*
FACTS (2013)
- Helmets are the most frequent match: they are in almost one in three orders with a bike
  (3,153 orders out of 9,706, 32.49%).
- Next come Bottles and Cages (25.45%), Tires and Tubes (21.67%), Jerseys (16.18%) and
  Caps (10.72%).
- The percentages cannot be added up: the same order can contain several subcategories.
*/


-- =====================================================================
-- 6. MONTHLY SEASONALITY
-- =====================================================================

-- ---------------------------------------------------------------------
-- 6.1 How are sales distributed over the months of the year? (2011-2013)
-- ---------------------------------------------------------------------

-- Step 1: totals by year and month
WITH ByMonth AS (
    SELECT
        d.CalendarYear                          AS Year,
        d.MonthNumberOfYear                     AS MonthNumber,
        d.EnglishMonthName                      AS MonthName,
        COUNT(DISTINCT f.SalesOrderNumber)      AS OrderCount,
        SUM(f.OrderQuantity)                    AS UnitsSold,
        SUM(f.SalesAmount)                      AS Revenue
    FROM dbo.FactInternetSales  AS f
    JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, d.MonthNumberOfYear, d.EnglishMonthName
)

-- Step 2: average order value and share of the month in the year's revenue
SELECT
    Year,
    MonthNumber,
    MonthName,
    OrderCount,
    UnitsSold,
    CAST(Revenue AS DECIMAL(12,2))                          AS Revenue,
    CAST(Revenue / OrderCount AS DECIMAL(10,2))             AS AvgOrderValue,
    CAST(100.0 * Revenue
         / SUM(Revenue) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS ShareOfYearPct       -- an "average" month is worth 8.33%
FROM ByMonth
ORDER BY Year, MonthNumber;

/*
FACTS
- June is always the best month of the first half of the year and beats both May and July:
  10.43% - 9.50% - 10.05% of annual revenue, against 7.94% - 6.14% - 7.86% for May
  and 8.43% - 7.61% - 8.39% for July. In 2012 and 2013, however, the highest month overall
  is December (10.69% and 11.46%).
- October, November and December are always above average (between 9.16% and 11.46%);
  March, April and May always below (between 6.14% and 7.94%).
- December 2011 -> January 2012: the average order value falls from 3,015.46 to 1,965.73.
  This is the exit of the premium models seen in 4.3.
- December 2012: for the first time units exceed orders (483 against 355).
  This is the launch of accessories and clothing on December 28 (3.2).
- January -> February 2013: orders more than double (632 -> 1,421) while revenue falls;
  the average order value goes from 1,357.10 to 542.82, then climbs back up to 855.09
  in December 2013.

HYPOTHESES
- The February 2013 jump is consistent with the arrival of accessories-only orders (5.1),
  which are worth 50.66 on average.

CAUTION
- The June peak needs to be checked by territory (file 02, geographic analysis).
*/


/* =====================================================================
   7. SUMMARY OF FINDINGS
   =====================================================================
   1. Comparable years: only 2011, 2012 and 2013. Over the whole period there are 27,659 orders
      from 18,484 customers.
   2. In 2012 orders grow (+48%) but revenue falls (-17%). This does not come from discounts
      (always zero) or from price cuts (where prices change, they go up by 12%): it is a mix
      effect. Road-150 and Mountain-100, which made up 96.8% of revenue in 2011, leave the
      catalog and are replaced by less expensive models.
   3. In 2013 the catalog expands: a wider bike range (which had already appeared with a few
      units in 2012) and, from December 28, 2012, accessories and clothing. Orders multiply
      by 6.5, but bikes are still 93.93% of revenue and 91.90% of gross profit.
   4. The gross margin % is stable (40.20% - 41.56% - 41.37%), but within bikes it hides two
      opposite trends: Road declining (from 39.37% to 36.36%), Mountain more profitable and
      gaining share every year.
   5. Bikes and accessories are often sold together (87.58% of orders with a bike), but the
      add-on is worth 47.67 on an average order of 1,637.09 (2.9%). The most frequent match is
      the helmet.
   6. June is the best month of the first half in all three years, and the last quarter is
      always above average: to be checked by territory.

   Dataset limitations (sample data)
   - No bikes sold after December 28, 2013.
   - Identical margins by category and by product line.
   - Bike customers (9,132) and accessories-only customers (9,352) are completely separate.
   - 80.44% of the customers who buy a bike in 2011-2012 buy another one by the end of 2013.
   - No returns table.
   ===================================================================== */
