/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 04 - Reseller channel and comparison with the online channel
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channels : Resellers (FactResellerSales) and Internet (FactInternetSales)
   Purpose  : understand how important the second channel is, how it differs from the
              online channel, and decide whether to include it in the Power BI model.

   Contents
     1. Reseller channel overview and checks
     2. Comparison between the two channels
     3. Bikes: premium models and prices in the two channels
     4. Discounts and promotions
     5. Reseller types
     6. Summary of findings

   Definitions: the same as in file 01 (Revenue = SalesAmount,
   Gross profit = SalesAmount - TotalProductCost, full years 2011-2013).

   The figures quoted in the comments are the results of the queries in this file.
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. RESELLER CHANNEL OVERVIEW AND CHECKS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 How large is the reseller table, and which period does it cover?
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                            AS SalesRows,
    COUNT(DISTINCT SalesOrderNumber)    AS OrderCount,
    COUNT(DISTINCT ResellerKey)         AS ResellerCount,
    COUNT(DISTINCT EmployeeKey)         AS SalespersonCount,
    COUNT(DISTINCT ProductKey)          AS ProductCount,
    CAST(MIN(OrderDate) AS DATE)        AS FirstOrder,
    CAST(MAX(OrderDate) AS DATE)        AS LastOrder
FROM dbo.FactResellerSales;

/*
FACTS
- 60,855 sales rows, 3,796 orders (16 rows per order on average), 635 resellers served by
  17 salespeople, 334 products sold (158 online).
- First order on December 29, 2010, last order on November 29, 2013: compared with the online
  channel, December 2013 and January 2014 are missing.
- DimReseller has 701 resellers: 66 have never bought.
*/


-- ---------------------------------------------------------------------
-- 1.2 Quality check: do I lose sales rows when I join the dimensions?
--     (same check as in file 01, query 1.5, with the reseller added)
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                        AS SalesRows,
    COUNT(d.DateKey)                AS RowsWithDate,
    COUNT(r.ResellerKey)            AS RowsWithReseller,
    COUNT(ps.ProductSubcategoryKey) AS RowsWithSubcategory,
    COUNT(pc.ProductCategoryKey)    AS RowsWithCategory
FROM dbo.FactResellerSales          AS f
LEFT JOIN dbo.DimDate               AS d   ON f.OrderDateKey          = d.DateKey
LEFT JOIN dbo.DimReseller           AS r   ON f.ResellerKey           = r.ResellerKey
LEFT JOIN dbo.DimProduct            AS p   ON f.ProductKey            = p.ProductKey
LEFT JOIN dbo.DimProductSubcategory AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
LEFT JOIN dbo.DimProductCategory    AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey;

/*
FACT
- The five numbers match (60,855): every row has a date, a reseller, a subcategory and a
  category. I can use regular JOINs without losing sales.

WHY THIS CHECK
- If I joined (INNER JOIN) sales with date, reseller, subcategory and category, and a sale were
  missing even one of these matches, I would lose that row.
- In this case every sale has a date, a reseller, a subcategory and a category:
  I can use INNER JOIN without losing sales.
*/


-- =====================================================================
-- 2. COMPARISON BETWEEN THE TWO CHANNELS
--    The two fact tables have the same sales columns: with UNION ALL I stack them
--    one below the other and add a column that says which channel each row
--    comes from.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2.1 How much does each channel sell, year by year, and with what gross margin?
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, OrderDateKey, SalesOrderNumber, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, OrderDateKey, SalesOrderNumber, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactResellerSales
),

-- Step 2: totals by year and channel
ByYearChannel AS (
    SELECT
        d.CalendarYear                              AS Year,
        v.Channel,
        COUNT(DISTINCT d.MonthNumberOfYear)         AS MonthsWithSales,
        COUNT(DISTINCT v.SalesOrderNumber)          AS OrderCount,
        SUM(v.OrderQuantity)                        AS UnitsSold,
        SUM(v.SalesAmount)                          AS Revenue,
        SUM(v.SalesAmount - v.TotalProductCost)     AS GrossProfit
    FROM Sales          AS v
    JOIN dbo.DimDate    AS d   ON v.OrderDateKey = d.DateKey
    GROUP BY d.CalendarYear, v.Channel
)

-- Step 3: gross margin %, average order value and share of the channel in the year's total
SELECT
    Year,
    Channel,
    MonthsWithSales,
    OrderCount,
    UnitsSold,
    CAST(Revenue     AS DECIMAL(12,2))                      AS Revenue,
    CAST(GrossProfit AS DECIMAL(12,2))                      AS GrossProfit,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))     AS GrossMarginPct,
    CAST(Revenue / OrderCount AS DECIMAL(12,2))             AS AvgOrderValue,
    CAST(100.0 * Revenue
         / SUM(Revenue) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS ChannelSharePct
FROM ByYearChannel
ORDER BY Year, Channel;

/*
FACTS
- Check: the "Internet" rows match file 01 (for example 2011: 2,216 orders,
  7,075,525.93 of revenue, gross margin 40.20%). Combining the channels does not alter the numbers.
- Resellers are the main channel by revenue: in 2011-2013 they make 79.96 million
  against 29.27 online, that is 73.2% of the total (109.23 million).
- Their gross margin is almost zero: 0.16% in 2011, 3.25% in 2012 and -1.46% in 2013.
  Over 2011-2013 resellers bring in 453,449.17 of gross profit (0.57%), online 12,037,481.74
  (41.13%). Online accounts for 26.8% of revenue and 96.4% of gross profit.

  Reseller gross margin % over 2011-2013 (gross profit of the three years / revenue of the three years):
  (29420.14 + 915899.04 - 491870.01) / (18192802.71 + 28193631.53 + 33574834.16) = 0.57%

- A reseller order is worth about 20,000 on average (from 19,657.40 to 23,535.32), against
  768-3,193 online.
- CAUTION: resellers do not have sales in every month. 2011 has 9 out of 12 and
  2013 has 11. Only 2012 has all the months (details in query 2.3).

HYPOTHESES
- A margin close to zero on the main channel depends on how the dataset is built: the cost used is
  the standard cost of the product, and reseller prices are very close to that cost. In a real
  company this would be the first topic to bring to management.
*/


-- ---------------------------------------------------------------------
-- 2.2 What does each channel sell? Categories, share of the channel and gross margin (2011-2013)
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactResellerSales
),

-- Step 2: totals by channel and category
ByCategory AS (
    SELECT
        v.Channel,
        pc.EnglishProductCategoryName               AS Category,
        SUM(v.OrderQuantity)                        AS UnitsSold,
        SUM(v.SalesAmount)                          AS Revenue,
        SUM(v.SalesAmount - v.TotalProductCost)     AS GrossProfit
    FROM Sales                      AS v
    JOIN dbo.DimDate                AS d   ON v.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON v.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY v.Channel, pc.EnglishProductCategoryName
)

-- Step 3: share of the category in its channel's revenue, and gross margin %
SELECT
    Channel,
    Category,
    UnitsSold,
    CAST(Revenue AS DECIMAL(12,2))                          AS Revenue,
    CAST(100.0 * Revenue
         / SUM(Revenue) OVER (PARTITION BY Channel)
         AS DECIMAL(5,2))                                   AS ShareOfChannelPct,
    CAST(GrossProfit AS DECIMAL(12,2))                      AS GrossProfit,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))     AS GrossMarginPct
FROM ByCategory
ORDER BY Channel, Revenue DESC;

/*
FACTS (2011-2013)
- Checks: the categories add up to 29,269,561.46 for online and 79,961,268.41 for
  resellers, as in query 2.1.
- Resellers also sell Components (14.72% of their revenue), which do not exist online.
- Bikes are 82.35% of reseller revenue but have a negative margin: -1.53%, that is a gross loss
  of 1,005,603.45. Components offset it almost exactly (+1,031,357.98, margin 8.76%).
- Resellers buy 74,560 bikes against 15,191 online (4.9 times), but bike revenue is only
  2.3 times: prices are much lower (see 3.2).
- The same product is less profitable through resellers: Accessories 34.25% against 62.60% online,
  Clothing 13.10% against 40.03%.
*/


-- ---------------------------------------------------------------------
-- 2.3 In which months does each channel sell? (2011-2013)
--     This shows which reseller years can be compared: in 2.1, 2011 has sales in
--     9 months and 2013 in 11.
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, OrderDateKey, SalesOrderNumber, SalesAmount
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, OrderDateKey, SalesOrderNumber, SalesAmount
    FROM dbo.FactResellerSales
),

-- Step 2: orders and revenue by year, month and channel
ByMonthChannel AS (
    SELECT
        d.CalendarYear                              AS Year,
        d.MonthNumberOfYear                         AS MonthNumber,
        v.Channel,
        COUNT(DISTINCT v.SalesOrderNumber)          AS OrderCount,
        SUM(v.SalesAmount)                          AS Revenue
    FROM Sales          AS v
    JOIN dbo.DimDate    AS d   ON v.OrderDateKey = d.DateKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, d.MonthNumberOfYear, v.Channel
),

-- Step 3: the full list of 36 months, taken from the calendar
Months AS (
    SELECT DISTINCT
        CalendarYear                                AS Year,
        MonthNumberOfYear                           AS MonthNumber
    FROM dbo.DimDate
    WHERE CalendarYear BETWEEN 2011 AND 2013
)

-- Step 4: one month per row with the two channels in columns.
--         LEFT JOIN from the calendar: a month without sales stays visible, with zero.
SELECT
    m.Year,
    m.MonthNumber,
    COALESCE(i.OrderCount, 0)                               AS InternetOrders,
    CAST(COALESCE(i.Revenue, 0) AS DECIMAL(12,2))           AS InternetRevenue,
    COALESCE(r.OrderCount, 0)                               AS ResellerOrders,
    CAST(COALESCE(r.Revenue, 0) AS DECIMAL(12,2))           AS ResellerRevenue
FROM Months                 AS m
LEFT JOIN ByMonthChannel    AS i
    ON  i.Year = m.Year AND i.MonthNumber = m.MonthNumber AND i.Channel = 'Internet'
LEFT JOIN ByMonthChannel    AS r
    ON  r.Year = m.Year AND r.MonthNumber = m.MonthNumber AND r.Channel = 'Resellers'
ORDER BY m.Year, m.MonthNumber;

/*
FACTS
- Check: the reseller months add up to the annual totals of query 2.1
  (18,192,802.70 in 2011, 28,193,631.52 in 2012, 33,574,834.14 in 2013, apart from
  a few cents of rounding).
- Online has sales in all 36 months.
- Resellers 2011: no orders in February, April and June; from July onwards there are orders
  every month. The year still covers the whole January-December period.
- Resellers 2012: all 12 months. Resellers 2013: December is missing, because the data stops
  on November 29.
- In 2012 and 2013, March, June and September are the months with the fewest orders (2012: 73, 65
  and 74 against 94-139 in the other months; 2013: 99, 94 and 93 against 174-185). June, which is a
  peak online, is a weak month for resellers.
- Like-for-like comparison on January-November 2013: online 14.48 million, resellers 33.57.
  The reseller share is 69.87%.

HYPOTHESES
- Resellers order at a fixed pace: every two months at the beginning of 2011, then on a
  quarterly cycle (see the ResellerOrders column).

DECISION
- For resellers, 2011 and 2012 are whole years and 2013 lacks December: I point this out in the
  2013 comparisons between channels.
- The monthly trend of resellers describes the pace of their orders, not a seasonality.
*/


-- =====================================================================
-- 3. BIKES: PREMIUM MODELS AND PRICES IN THE TWO CHANNELS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 3.1 Road-150 and Mountain-100 disappeared from the online channel after 2011: are they
--     still sold to resellers? (all years)
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount, TotalProductCost
    FROM dbo.FactResellerSales
)

-- Step 2: units, average price and gross margin of the two models by channel and year
SELECT
    p.ModelName                                             AS Model,
    v.Channel,
    d.CalendarYear                                          AS Year,
    SUM(v.OrderQuantity)                                    AS UnitsSold,
    CAST(SUM(v.SalesAmount) AS DECIMAL(12,2))               AS Revenue,
    CAST(SUM(v.SalesAmount) / SUM(v.OrderQuantity)
         AS DECIMAL(10,2))                                  AS AvgPrice,
    CAST(100.0 * SUM(v.SalesAmount - v.TotalProductCost)
         / SUM(v.SalesAmount) AS DECIMAL(6,2))              AS GrossMarginPct
FROM Sales              AS v
JOIN dbo.DimDate        AS d   ON v.OrderDateKey = d.DateKey
JOIN dbo.DimProduct     AS p   ON v.ProductKey   = p.ProductKey
WHERE p.ModelName IN ('Road-150', 'Mountain-100')
GROUP BY p.ModelName, v.Channel, d.CalendarYear
ORDER BY Model, Channel, Year;

/*
FACTS
- No: Road-150 and Mountain-100 are sold only in 2010 and 2011 in both channels.
  After 2011 they leave the catalog; they do not move to resellers.
- Mountain-100 was mainly a reseller product (4,438 units in 2011 against 391 online),
  Road-150 mainly an online one (1,544 against 1,084).
- Resellers pay 2,146.96 for the Road-150, against 3,578.27 online: exactly 60% of the
  retail price. The Mountain-100 is at 55% (1,877.31 against 3,386.56).
- At these prices the reseller margin is zero or negative (-1.13% and -1.46% in 2011),
  against 39.32% and 43.76% online.
*/


-- ---------------------------------------------------------------------
-- 3.2 At what price are bikes sold to resellers compared with online? (2011-2013)
--     The two channels become columns with SUM(CASE WHEN ...): one row per year and line.
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, OrderDateKey, ProductKey, OrderQuantity, SalesAmount
    FROM dbo.FactResellerSales
),

-- Step 2: bike units and revenue by year and line, with the two channels in columns
ByLine AS (
    SELECT
        d.CalendarYear                                                         AS Year,
        ps.EnglishProductSubcategoryName                                       AS Subcategory,
        SUM(CASE WHEN v.Channel = 'Internet'  THEN v.OrderQuantity ELSE 0 END) AS InternetUnits,
        SUM(CASE WHEN v.Channel = 'Resellers' THEN v.OrderQuantity ELSE 0 END) AS ResellerUnits,
        SUM(CASE WHEN v.Channel = 'Internet'  THEN v.SalesAmount   ELSE 0 END) AS InternetRevenue,
        SUM(CASE WHEN v.Channel = 'Resellers' THEN v.SalesAmount   ELSE 0 END) AS ResellerRevenue
    FROM Sales                      AS v
    JOIN dbo.DimDate                AS d   ON v.OrderDateKey          = d.DateKey
    JOIN dbo.DimProduct             AS p   ON v.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE pc.EnglishProductCategoryName = 'Bikes'
      AND d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, ps.EnglishProductSubcategoryName
)

-- Step 3: average price in the two channels and % difference (NULLIF avoids division by zero)
SELECT
    Year,
    Subcategory,
    InternetUnits,
    ResellerUnits,
    CAST(InternetRevenue / NULLIF(InternetUnits, 0) AS DECIMAL(10,2))           AS InternetAvgPrice,
    CAST(ResellerRevenue / NULLIF(ResellerUnits, 0) AS DECIMAL(10,2))           AS ResellerAvgPrice,
    CAST(100.0 * (ResellerRevenue / NULLIF(ResellerUnits, 0)
                  - InternetRevenue / NULLIF(InternetUnits, 0))
         / (InternetRevenue / NULLIF(InternetUnits, 0))
         AS DECIMAL(7,2))                                                       AS PriceGapPct
FROM ByLine
ORDER BY Year, Subcategory;

/*
HOW NULLIF WORKS
NULLIF compares two values: if they are equal it returns NULL, otherwise it returns the first one.

  Expression       Result
  NULLIF(10, 0)    10
  NULLIF(0, 0)     NULL

So, if the denominator is NULL, the result of the division is NULL.
More generally, in SQL any calculation with a NULL gives NULL.

FACTS
- In every year and for every line the average reseller price is lower than the online one:
  from -34.21% (Road 2013) to -76.43% (Road 2011).
- Resellers buy many more bikes: 14,984 in 2011, 27,951 in 2012 and 31,625 in 2013,
  against 2,216, 3,269 and 9,706 online.

CAUTION
- The price difference mixes two effects: the wholesale discount (40% for the Road-150,
  see 3.1) and a different mix of models. This query does not separate them: that would
  require a comparison model by model.
*/


-- =====================================================================
-- 4. DISCOUNTS AND PROMOTIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 4.1 Which promotions are used in the two channels, and how much do they cost in discounts and margin?
--     (whole period)
-- ---------------------------------------------------------------------

-- Step 1: the sales of the two channels in a single table
WITH Sales AS (
    SELECT 'Internet'  AS Channel, PromotionKey, ExtendedAmount, DiscountAmount, SalesAmount, TotalProductCost
    FROM dbo.FactInternetSales
    UNION ALL
    SELECT 'Resellers' AS Channel, PromotionKey, ExtendedAmount, DiscountAmount, SalesAmount, TotalProductCost
    FROM dbo.FactResellerSales
)

-- Step 2: rows, discounts and gross margin by channel and promotion
SELECT
    v.Channel,
    pr.EnglishPromotionType                                 AS PromotionType,
    pr.EnglishPromotionName                                 AS Promotion,
    COUNT(*)                                                AS SalesRows,
    CAST(SUM(v.ExtendedAmount) AS DECIMAL(12,2))            AS ListAmount,
    CAST(SUM(v.DiscountAmount) AS DECIMAL(12,2))            AS Discounts,
    CAST(100.0 * SUM(v.DiscountAmount)
         / NULLIF(SUM(v.ExtendedAmount), 0) AS DECIMAL(5,2)) AS DiscountPct,
    CAST(SUM(v.SalesAmount) AS DECIMAL(12,2))               AS Revenue,
    CAST(100.0 * SUM(v.SalesAmount - v.TotalProductCost)
         / NULLIF(SUM(v.SalesAmount), 0) AS DECIMAL(6,2))   AS GrossMarginPct
FROM Sales                  AS v
JOIN dbo.DimPromotion       AS pr  ON v.PromotionKey = pr.PromotionKey
GROUP BY v.Channel, pr.EnglishPromotionType, pr.EnglishPromotionName
ORDER BY v.Channel, Revenue DESC;

/*
FACTS
- Checks: the rows add up to 60,398 for online and 60,855 for resellers.
- Online: 2,151 rows (3.56%) have a promotion assigned, but the discount is always 0.00.
  The online promotion is only a label: list amount and revenue are the same.
- Resellers: 94.61% of the rows have no discount. Discounts are worth 527,507.93 in total,
  0.65% of the list amount.
- Even without discounts the reseller margin is low (3.06%): the almost zero margin of the
  channel does not depend on promotions but on wholesale prices.
- "Volume Discount 11 to 14" means a quantity discount for those who buy 11 to 14 units of the same product.
- Volume discounts go from 2% to 15% and push the margin below zero
  (from -2.20% to -16.99%).
- Promotions on single products have strongly negative margins: from -62.51%
  (Touring-3000) to -354.61% (Mountain-500 Silver Clearance Sale).

DATA ISSUE
- A margin of -246% or -354% cannot be explained by a 35-40% discount: it means that the
  recorded cost is between 3.5 and 4.5 times the revenue. On these rows, price or cost is not
  consistent with the rest of the table. They are few (fewer than 1,200 rows) and I report them
  as a limitation.
- The open question of file 03 still has no answer in the numbers: "On Promotion" is cited online
  in 12.71% of orders, but no online row has a discount.
  "On Promotion" is in the DimSalesReason table, SalesReasonName column.
  It is a sales reason, like "Price" or "Quality": the customer states that they bought because the
  product was on promotion. Hypothesis: the customer sees the "On Promotion" label without an
  actual price reduction.
*/


-- =====================================================================
-- 5. RESELLER TYPES
-- =====================================================================

-- ---------------------------------------------------------------------
-- 5.1 What types of reseller are there, and how much is each one worth? (2011-2013)
-- ---------------------------------------------------------------------

-- Step 1: totals by reseller business type
WITH ByType AS (
    SELECT
        r.BusinessType                              AS ResellerType,
        COUNT(DISTINCT f.ResellerKey)               AS ResellerCount,
        COUNT(DISTINCT f.SalesOrderNumber)          AS OrderCount,
        SUM(f.SalesAmount)                          AS Revenue,
        SUM(f.SalesAmount - f.TotalProductCost)     AS GrossProfit
    FROM dbo.FactResellerSales  AS f
    JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
    JOIN dbo.DimReseller        AS r   ON f.ResellerKey  = r.ResellerKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY r.BusinessType
)

-- Step 2: share, gross margin % and average revenue per reseller
SELECT
    ResellerType,
    ResellerCount,
    OrderCount,
    CAST(Revenue AS DECIMAL(12,2))                          AS Revenue,
    CAST(100.0 * Revenue / SUM(Revenue) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))     AS GrossMarginPct,
    CAST(Revenue / ResellerCount AS DECIMAL(12,2))          AS RevenuePerReseller
FROM ByType
ORDER BY Revenue DESC;

/*
FACTS (2011-2013)
- Checks: the three types add up to 635 resellers, 3,758 orders and 79,961,268.41 of revenue.
- The three types have almost the same number of resellers (219, 216 and 200), but very
  different shares of revenue: Warehouse 48.14%, Value Added Reseller 43.46%, Specialty Bike
  Shop 8.40%.
- A Warehouse buys 175,784.07 on average, a specialty shop 33,572.84: 5.2 times less.
- The gross margin is close to zero for all: from -0.03% (Warehouse) to 1.26% (Value Added Reseller).
*/


/* =====================================================================
   6. SUMMARY OF FINDINGS
   =====================================================================
   1. Resellers are the main channel by revenue: 79.96 million in 2011-2013, 73.2% of the
      total. But their gross margin is almost zero (0.57%): online, with 26.8% of revenue,
      generates 96.4% of gross profit.
   2. Bikes sold to resellers make a gross loss (-1.53%), and Components, which do not exist
      online, offset it. The same product is much less profitable than online.
   3. Road-150 and Mountain-100 leave the catalog after 2011 in both channels.
      For resellers the Road-150 cost 60% of the online price.
   4. Discounts have little impact (0.65% of the list amount): the low margin depends on wholesale
      prices, not on promotions. Online, promotions are only a label.
   5. Three reseller types with similar numbers (about 200 each), but specialty shops buy
      5.2 times less than a Warehouse.
   6. Resellers order at a fixed pace: June, a peak online, is a weak month for them.

   Data rules for this channel
   - 2011 and 2012 are whole years (in 2011 no orders in February, April and June);
     2013 lacks December.

   Dataset limitations (sample data)
   - Almost zero gross margin on the main channel.
   - Margins between -62% and -355% on fewer than 1,200 promotion rows, not explained by discounts.
   - Promotions assigned to online rows without any discount.
   ===================================================================== */
