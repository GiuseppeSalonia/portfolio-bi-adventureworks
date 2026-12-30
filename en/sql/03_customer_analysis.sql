/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 03 - Analysis of online channel customers
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channel  : Internet (FactInternetSales, DimCustomer)
   Purpose  : understand how concentrated revenue is across customers, how many come back
              to buy, who the highest-spending customers are and why they buy.

   Contents
     1. Customer overview
     2. Revenue concentration (Pareto)
     3. New and returning customers
     4. Customer profile
     5. Sales reasons
     6. Summary of findings

   Definitions: the same as in file 01. Sections 1, 2, 4 and 5 look at the whole period
   (2010-12-29 to 2014-01-28, total revenue 29,358,677.23); section 3 compares
   the full years 2011-2013.

   The figures quoted in the comments are the results of the queries in this file.
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. CUSTOMER OVERVIEW
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 Have all the registered customers bought at least once?
-- ---------------------------------------------------------------------

-- Step 1: customers who appear in the sales
WITH CustomersWithPurchases AS (
    SELECT DISTINCT
        f.CustomerKey
    FROM dbo.FactInternetSales AS f
)

-- Step 2: comparison with the customer table (LEFT JOIN: those who never bought also stay)
SELECT
    COUNT(*)                                AS RegisteredCustomers,
    COUNT(a.CustomerKey)                    AS CustomersWithPurchases,
    COUNT(*) - COUNT(a.CustomerKey)         AS CustomersWithoutPurchases
FROM dbo.DimCustomer             AS c
LEFT JOIN CustomersWithPurchases AS a  ON c.CustomerKey = a.CustomerKey;

/*
FACT
- All 18,484 registered customers have bought at least once: DimCustomer contains only
  online channel customers, with no names without purchases.
*/


-- ---------------------------------------------------------------------
-- 1.2 How many orders does a customer place? How much do repeat buyers account for?
-- ---------------------------------------------------------------------

-- Step 1: one row per customer
WITH Customers AS (
    SELECT
        f.CustomerKey                               AS Customer,
        COUNT(DISTINCT f.SalesOrderNumber)          AS OrderCount,
        SUM(f.SalesAmount)                          AS Revenue
    FROM dbo.FactInternetSales AS f
    GROUP BY f.CustomerKey
),

-- Step 2: customer class by number of orders
ClassifiedCustomers AS (
    SELECT
        *,
        CASE
            WHEN OrderCount = 1 THEN '1 order'
            WHEN OrderCount = 2 THEN '2 orders'
            WHEN OrderCount = 3 THEN '3 orders'
            ELSE                     '4+ orders'
        END                                         AS OrderCountClass
    FROM Customers
)

-- Step 3: customers and revenue by class
SELECT
    OrderCountClass,
    COUNT(*)                                                AS CustomerCount,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER ()
         AS DECIMAL(5,2))                                   AS CustomerSharePct,
    CAST(SUM(Revenue) AS DECIMAL(12,2))                     AS Revenue,
    CAST(100.0 * SUM(Revenue)
         / SUM(SUM(Revenue)) OVER ()    -- inner SUM = revenue of each group; outer SUM ... OVER () = grand total
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(AVG(Revenue) AS DECIMAL(10,2))                     AS AvgRevenuePerCustomer
FROM ClassifiedCustomers
GROUP BY OrderCountClass
ORDER BY OrderCountClass;

/*
FACTS
- Checks: the customers add up to 18,484 and revenue to 29,358,677.21 (2 cents of rounding
  compared with the total for the period).
- 62.86% of customers placed a single order and account for 22.98% of revenue
  (580.77 each).
- The 37.14% of customers with two or more orders make up 77.02% of revenue. The most important
  group is the one with 2 orders: 29.51% of customers, 54.43% of revenue.
- Those who placed 4 or more orders spend less on average than those who placed 3
  (3,434.65 against 4,966.15).

HYPOTHESES
- Customers with many orders may largely be accessories-only customers: many small orders.
  This can be checked by separating bike buyers from the others.
*/


-- =====================================================================
-- 2. REVENUE CONCENTRATION (PARETO)
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2.1 Do 20% of customers generate 80% of revenue?
--     I sort customers from the largest to the smallest and split them into 10 equal groups (deciles).
-- ---------------------------------------------------------------------

-- Step 1: revenue of each customer
WITH Customers AS (
    SELECT
        f.CustomerKey                               AS Customer,
        SUM(f.SalesAmount)                          AS Revenue
    FROM dbo.FactInternetSales AS f
    GROUP BY f.CustomerKey
),

-- Step 2: NTILE(10) assigns a decile to each customer (1 = the 10% who spend the most)
Deciles AS (
    SELECT
        Customer,
        Revenue,
        NTILE(10) OVER (ORDER BY Revenue DESC)      AS Decile  -- DESC: decile 1 is the one with the highest revenue
    FROM Customers
),

-- Step 3: totals by decile
ByDecile AS (
    SELECT
        Decile,
        COUNT(*)                                    AS CustomerCount,
        SUM(Revenue)                                AS Revenue,
        MIN(Revenue)                                AS MinSpend,
        MAX(Revenue)                                AS MaxSpend
    FROM Deciles
    GROUP BY Decile
)

-- Step 4: share of each decile and cumulative share (running total from decile 1 down)
SELECT
    Decile,
    CustomerCount,
    CAST(MinSpend AS DECIMAL(10,2))                         AS MinSpend,
    CAST(MaxSpend AS DECIMAL(10,2))                         AS MaxSpend,
    CAST(Revenue  AS DECIMAL(12,2))                         AS Revenue,
    CAST(100.0 * Revenue / SUM(Revenue) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(100.0 * SUM(Revenue) OVER (ORDER BY Decile ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)  -- running total up to this decile
         / SUM(Revenue) OVER ()
         AS DECIMAL(5,2))                                   AS CumulativeSharePct
FROM ByDecile
ORDER BY Decile;

/*
FACTS
- The 80/20 rule does not hold literally here: the top 20% of customers make up 66.42% of
  revenue; it takes 30% of them to reach 80% (83.17%).
- Half of the customers generate almost all the revenue: the first 5 deciles reach 98.05%, the last 5
  (9,240 customers) are worth 1.95%.
- The first decile alone (1,849 customers, spending from 4,827.10 to 13,295.38) makes up 40.28%.
- Spending collapses from the fifth to the sixth decile: in the fifth it goes from 1,155.48 to
  268.25, in the sixth it does not exceed 267.84.

INTERPRETATION
- The concentration mirrors the separation seen in file 01: 9,132 customers bought bikes and
  9,352 only accessories. The lower half of the ranking (9,240 customers) has almost the same
  number of customers as the accessories-only group.

HYPOTHESES
- Among bike buyers alone, concentration is much lower: the first decile corresponds to about
  20% of bike buyers and makes up 40% of revenue, far from 80/20.

DECISION
- In the dashboard the Pareto must be read together with the "bike buyer / accessories only"
  distinction, which is the most important segmentation in this dataset.
*/


-- =====================================================================
-- 3. NEW AND RETURNING CUSTOMERS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 3.1 Each year, how many customers are new and how many had already bought? (2011-2013)
--     New = their first order ever is in that year.
-- ---------------------------------------------------------------------

-- Step 1: year of each customer's first order (over the whole period, 2010 included)
WITH FirstOrders AS (
    SELECT
        f.CustomerKey                               AS Customer,
        MIN(d.CalendarYear)                         AS FirstOrderYear
    FROM dbo.FactInternetSales  AS f
    JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
    GROUP BY f.CustomerKey
),

-- Step 2: one row per customer and year in which they bought
CustomerYear AS (
    SELECT
        d.CalendarYear                              AS Year,
        f.CustomerKey                               AS Customer,
        SUM(f.SalesAmount)                          AS Revenue
    FROM dbo.FactInternetSales  AS f
    JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, f.CustomerKey
)

-- Step 3: customers and revenue, split between new and returning
SELECT
    a.Year,
    COUNT(*)                                                        AS ActiveCustomers,
    SUM(CASE WHEN p.FirstOrderYear = a.Year THEN 1 ELSE 0 END)      AS NewCustomers,
    SUM(CASE WHEN p.FirstOrderYear < a.Year THEN 1 ELSE 0 END)      AS ReturningCustomers,
    CAST(100.0 * SUM(CASE WHEN p.FirstOrderYear < a.Year THEN 1 ELSE 0 END)
         / COUNT(*) AS DECIMAL(5,2))                                AS ReturningCustomerSharePct,
    CAST(SUM(CASE WHEN p.FirstOrderYear = a.Year
                  THEN a.Revenue ELSE 0 END) AS DECIMAL(12,2))      AS NewCustomerRevenue,
    CAST(SUM(CASE WHEN p.FirstOrderYear < a.Year
                  THEN a.Revenue ELSE 0 END) AS DECIMAL(12,2))      AS ReturningCustomerRevenue,
    CAST(100.0 * SUM(CASE WHEN p.FirstOrderYear < a.Year
                          THEN a.Revenue ELSE 0 END)
         / SUM(a.Revenue) AS DECIMAL(5,2))                          AS ReturningRevenueSharePct
FROM CustomerYear   AS a
JOIN FirstOrders    AS p   ON a.Customer = p.Customer
GROUP BY a.Year
ORDER BY a.Year;

/*
FACTS
- Checks: new + returning gives the annual revenue of file 01 (5,842,485.20 in 2012
  and 16,351,550.34 in 2013).
- In 2011 and 2012 almost nobody comes back: 0 returning customers in 2011 and 30 in 2012 (0.92%).
- In 2013 there are 4,906 returning customers, 28.15% of active customers, but they make up 63.97%
  of revenue: 2,132.25 each against 470.39 for new customers.
- 5,455 customers arrived before 2013 (14 + 2,216 + 3,225): in 2013, 89.94% of them come back
  (4,906 / 5,455 = 0.8994).

HYPOTHESES
- It is not realistic for 90% of customers to come back all in the same year, after two years
  without repeat purchases: it is another feature of the sample dataset. In a real company I would
  ask whether there was a campaign aimed at past customers in 2013.
*/


-- =====================================================================
-- 4. CUSTOMER PROFILE
-- =====================================================================

-- ---------------------------------------------------------------------
-- 4.1 What do customers do for a living, and which occupations buy the most bikes?
-- ---------------------------------------------------------------------

-- Step 1: one row per customer: how much they spent and whether they bought at least one bike
WITH Customers AS (
    SELECT
        f.CustomerKey                                           AS Customer,
        SUM(f.SalesAmount)                                      AS Revenue,
        MAX(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN 1 ELSE 0 END)                             AS BoughtBike
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY f.CustomerKey
)

-- Step 2: metrics by occupation
SELECT
    c.EnglishOccupation                                     AS Occupation,
    COUNT(*)                                                AS CustomerCount,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER ()
         AS DECIMAL(5,2))                                   AS CustomerSharePct,
    CAST(AVG(c.YearlyIncome) AS DECIMAL(10,2))              AS AvgIncome,
    CAST(100.0 * SUM(k.BoughtBike) / COUNT(*)
         AS DECIMAL(5,2))                                   AS BikeBuyersPct,
    CAST(SUM(k.Revenue) AS DECIMAL(12,2))                   AS Revenue,
    CAST(SUM(k.Revenue) / COUNT(*) AS DECIMAL(10,2))        AS RevenuePerCustomer
FROM Customers          AS k
JOIN dbo.DimCustomer    AS c   ON k.Customer = c.CustomerKey
GROUP BY c.EnglishOccupation
ORDER BY RevenuePerCustomer DESC;

/*
FACTS
- Check: the five occupations add up to 18,484 customers.
- The share of bike buyers changes little across occupations: from 43.62% (Manual) to
  55.98% (Clerical), against an overall average of 49.40%.
- Revenue per customer goes from 1,198.81 (Manual) to 1,794.92 (Professional): 1.5 times.
- Clerical has a low average income (30,710) but the highest share of bike buyers and a
  revenue per customer (1,600.00) above Skilled Manual, which earns more.

INTERPRETATION
- Occupation alone explains little: no group buys much more than the others.
*/


-- ---------------------------------------------------------------------
-- 4.2 Do customers with a higher income buy more bikes and spend more?
-- ---------------------------------------------------------------------

-- Step 1: one row per customer: how much they spent and whether they bought at least one bike
WITH Customers AS (
    SELECT
        f.CustomerKey                                           AS Customer,
        SUM(f.SalesAmount)                                      AS Revenue,
        MAX(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN 1 ELSE 0 END)                             AS BoughtBike
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    GROUP BY f.CustomerKey
),

-- Step 2: band of the yearly income declared by the customer
CustomersWithBand AS (
    SELECT
        k.Customer,
        k.Revenue,
        k.BoughtBike,
        CASE
            WHEN c.YearlyIncome <  40000 THEN '1. under 40,000'
            WHEN c.YearlyIncome <  70000 THEN '2. 40,000 to 69,999'
            WHEN c.YearlyIncome < 100000 THEN '3. 70,000 to 99,999'
            ELSE                              '4. 100,000 and over'
        END                                                     AS IncomeBand
    FROM Customers          AS k
    JOIN dbo.DimCustomer    AS c   ON k.Customer = c.CustomerKey
)

-- Step 3: metrics by band
SELECT
    IncomeBand,
    COUNT(*)                                                AS CustomerCount,
    CAST(100.0 * COUNT(*) / SUM(COUNT(*)) OVER ()
         AS DECIMAL(5,2))                                   AS CustomerSharePct,
    CAST(100.0 * SUM(BoughtBike) / COUNT(*)
         AS DECIMAL(5,2))                                   AS BikeBuyersPct,
    CAST(SUM(Revenue) AS DECIMAL(12,2))                     AS Revenue,
    CAST(100.0 * SUM(Revenue)
         / SUM(SUM(Revenue)) OVER ()     -- revenue of the row divided by the revenue of all the rows
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(SUM(Revenue) / COUNT(*) AS DECIMAL(10,2))          AS RevenuePerCustomer
FROM CustomersWithBand
GROUP BY IncomeBand
ORDER BY IncomeBand;

/*
FACTS
- Check: the four bands add up to 18,484 customers.
- The share of bike buyers is almost the same in every band (between 44.88% and 51.62%):
  income does not decide whether a customer buys a bike.
- Revenue per customer, on the other hand, grows with income: from 1,215.07 below 40,000 to
  2,194.71 above 100,000 (1.8 times).
- The top band is 11.89% of customers and makes up 16.43% of revenue.

HYPOTHESES
- With a similar share of bike buyers, those who earn more buy more expensive bikes or more than
  one. This can be checked with the average bike price by band.

DECISION
- In the customer view I include occupation and income (with the band), besides geography.
*/


-- =====================================================================
-- 5. SALES REASONS
--    FactInternetSalesReason is a bridge table: an order line can have
--    no reason, one reason or several reasons.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 5.1 How many order lines have a sales reason, and how many have more than one?
-- ---------------------------------------------------------------------

-- Step 1: number of reasons for each order line (0 if it has none)
WITH ReasonsPerRow AS (
    SELECT
        f.SalesOrderNumber,
        f.SalesOrderLineNumber,
        COUNT(r.SalesReasonKey)                     AS ReasonCount
    FROM dbo.FactInternetSales              AS f
    LEFT JOIN dbo.FactInternetSalesReason   AS r
        ON  f.SalesOrderNumber     = r.SalesOrderNumber
        AND f.SalesOrderLineNumber = r.SalesOrderLineNumber
    GROUP BY f.SalesOrderNumber, f.SalesOrderLineNumber
)

-- Step 2: how many rows by number of reasons
SELECT
    COUNT(*)                                                AS SalesRows,
    SUM(CASE WHEN ReasonCount = 0 THEN 1 ELSE 0 END)        AS RowsWithoutReason,
    SUM(CASE WHEN ReasonCount = 1 THEN 1 ELSE 0 END)        AS RowsWithOneReason,
    SUM(CASE WHEN ReasonCount > 1 THEN 1 ELSE 0 END)        AS RowsWithSeveralReasons,
    SUM(ReasonCount)                                        AS BridgeTableRows    -- dbo.FactInternetSalesReason
FROM ReasonsPerRow;

/*
FACTS
- Check: the bridge table has 64,515 rows, as in file 01.
- 72.67% of order lines have a single reason, 16.69% have more than one (2 on average)
  and 10.64% have none.
- So a direct JOIN between sales and reasons changes the totals: it loses the 6,429 rows without
  a reason and counts the 10,078 rows with several reasons more than once.
*/


-- ---------------------------------------------------------------------
-- 5.2 What are the most frequent sales reasons?
--     Caution: a row with two reasons is counted in both, so the orders and the
--     revenue of the reasons cannot be added up.
-- ---------------------------------------------------------------------
SELECT
    sr.SalesReasonReasonType                                AS ReasonType,
    sr.SalesReasonName                                      AS Reason,
    COUNT(*)                                                AS SalesRows,
    COUNT(DISTINCT f.SalesOrderNumber)                      AS OrderCount,
    CAST(100.0 * COUNT(DISTINCT f.SalesOrderNumber)
         / (SELECT COUNT(DISTINCT SalesOrderNumber) FROM dbo.FactInternetSales)
         AS DECIMAL(5,2))                                   AS PctOfAllOrders,
    CAST(SUM(f.SalesAmount) AS DECIMAL(12,2))               AS LinkedRevenue
FROM dbo.FactInternetSalesReason    AS r
JOIN dbo.FactInternetSales          AS f
    ON  r.SalesOrderNumber     = f.SalesOrderNumber
    AND r.SalesOrderLineNumber = f.SalesOrderLineNumber
JOIN dbo.DimSalesReason             AS sr  ON r.SalesReasonKey = sr.SalesReasonKey
GROUP BY sr.SalesReasonReasonType, sr.SalesReasonName
ORDER BY OrderCount DESC;

/*
FACTS
- Check: the rows of the seven reasons add up to 64,515. Of the 10 reasons in DimSalesReason
  only 7 are used.
- "Price" is by far the most cited reason: 63.17% of orders. Next come "On Promotion"
  (12.71%), "Manufacturer" (6.31%) and "Quality" (5.61%).
- The linked revenue depends on the type of product: a "Price" row is worth on average
  229.94 (10975842.56/47733), a "Manufacturer" row 3,299.30 (5998122.10/1818).
- The 1,551 "Quality" rows are worth exactly 3,578.27 each (1,551 x 3,578.27 =
  5,549,896.77): this is the price of the Road-150.

HYPOTHESES
- A reason ("Quality") tied to a single model is an artifact of the sample dataset, not real
  customer behavior.
- "On Promotion" is cited in 12.71% of orders, but in file 01 the discounts on bikes are zero:
  to be clarified in file 04 with the promotions table.

DECISION
- Sales reasons stay out of the first version of the model: they add a many-to-many relationship
  and say little. I mention them in the README as an explored analysis.
*/


/* =====================================================================
   6. SUMMARY OF FINDINGS
   =====================================================================
   1. All 18,484 registered customers have bought. 62.86% placed a single order;
      the 37.14% with two or more orders make up 77.02% of revenue.
   2. Revenue is concentrated on half of the customers: the first 5 deciles make up 98.05%.
      It is not a true 80/20 (the top 20% make up 66.42%): it is the separation between bike
      buyers and accessories-only customers.
   3. Until 2012 almost nobody comes back to buy. In 2013, 89.94% of past customers come back
      and make up 63.97% of revenue: the 2013 growth (+10.51 million) is almost equal to the
      revenue of returning customers (10.46 million).
   4. Occupation and income do not decide who buys a bike (share between 44% and 56% in every
      group), but revenue per customer grows with income (1.8 times between the lowest and the
      highest band).
   5. The most cited sales reason is price (63.17% of orders).

   Decisions for the model
   - Customer view with geography, occupation, income and income band.
   - Main segmentation: bike buyer / accessories-only customer.
   - New and returning customers calculated with DAX measures.
   - Sales reasons left out of the first version of the model.

   Dataset limitations (sample data)
   - Repeat purchases concentrated in a single year (2013) and on almost all past customers.
   - The "Quality" reason appears only for the Road-150.
   - "On Promotion" cited as a reason even though discounts are zero (to be clarified).
   ===================================================================== */
