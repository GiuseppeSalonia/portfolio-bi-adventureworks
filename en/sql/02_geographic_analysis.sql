/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 02 - Geographic analysis of online sales
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channel  : Internet (FactInternetSales)
   Purpose  : understand where sales are made, with what margins, and whether the seasonality
              seen in file 01 differs between the northern and the southern hemisphere.

   Contents
     1. Territory structure and checks
     2. Sales and margins by country
     3. Seasonality by hemisphere
     4. Summary of findings

   Definitions: the same as in file 01 (Revenue = SalesAmount,
   Gross profit = SalesAmount - TotalProductCost, full years 2011-2013).

   The figures quoted in the comments are the results of the queries in this file.
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. TERRITORY STRUCTURE AND CHECKS
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 Which territories exist, how are they grouped, and which ones have online sales?
--     I start from the dimension with LEFT JOIN: a territory without sales stays visible.
-- ---------------------------------------------------------------------

-- Step 1: sales totals by territory (full years)
WITH SalesByTerritory AS (
    SELECT
        f.SalesTerritoryKey,
        COUNT(DISTINCT f.SalesOrderNumber)      AS OrderCount,
        COUNT(DISTINCT f.CustomerKey)           AS CustomerCount,
        SUM(f.SalesAmount)                      AS Revenue
    FROM dbo.FactInternetSales  AS f
    JOIN dbo.DimDate            AS d   ON f.OrderDateKey = d.DateKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY f.SalesTerritoryKey
)

-- Step 2: all the territories in the dimension, with their sales where there are any
SELECT
    t.SalesTerritoryKey                                     AS TerritoryKey,
    t.SalesTerritoryGroup                                   AS TerritoryGroup,  -- level 1: macro-area
    t.SalesTerritoryCountry                                 AS Country,         -- level 2
    t.SalesTerritoryRegion                                  AS Region,          -- level 3
    COALESCE(v.OrderCount, 0)                               AS OrderCount,    -- COALESCE: NULL (no sales) becomes 0
    COALESCE(v.CustomerCount, 0)                            AS CustomerCount,
    CAST(COALESCE(v.Revenue, 0) AS DECIMAL(12,2))           AS Revenue,
    CAST(100.0 * COALESCE(v.Revenue, 0)
         / SUM(v.Revenue) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct
FROM dbo.DimSalesTerritory      AS t
LEFT JOIN SalesByTerritory      AS v   ON t.SalesTerritoryKey = v.SalesTerritoryKey
ORDER BY TerritoryGroup, Country, Region;

/*
FACTS
- The dimension (DimSalesTerritory) has 11 rows: 10 real territories and one placeholder row, "NA",
  without sales, which a regular JOIN would not have shown. Running only step 1, the "NA" row does not appear.
- There are three macro-areas: North America 38.68% of revenue (11.32 million), Pacific 30.86%
  (9.03 million, Australia alone) and Europe 30.46% (8.92 million).
- Only the United States is divided into regions, five of them. Online sales are almost all in the
  west: Southwest 19.47% and Northwest 12.43% of the total, that is 99.77% of the United States.
  Central, Northeast and Southeast together make 34 orders and 21,697.17 of revenue.
- Checks: the total is 29,269,561.45 (2 cents of rounding compared with file 01)
  and the five US regions add up to 9,357,412.76, as in query 2.1.

HYPOTHESES
- Three almost empty US regions are most probably a feature of the dataset: online customers seem
  to be concentrated on the west coast. This can be checked with the customer's state in
  DimGeography.

DECISION
- In the model I keep the three levels (group, country, region) but I analyze by country: the
  United States is treated as a single geographic unit, combining the data of its five sales
  regions. The "NA" row is not needed for online sales.
*/


-- ---------------------------------------------------------------------
-- 1.2 Quality check: is the territory recorded on the sale the same as the
--     customer's? (customer -> DimCustomer -> DimGeography -> territory)
-- ---------------------------------------------------------------------
SELECT
    COUNT(*)                                                AS SalesRows,
    SUM(CASE WHEN f.SalesTerritoryKey =  g.SalesTerritoryKey
             THEN 1 ELSE 0 END)                             AS RowsSameTerritory,
    SUM(CASE WHEN f.SalesTerritoryKey <> g.SalesTerritoryKey
             THEN 1 ELSE 0 END)                             AS RowsDifferentTerritory,
    COUNT(*) - COUNT(g.GeographyKey)                        AS RowsWithoutGeography
FROM dbo.FactInternetSales      AS f
LEFT JOIN dbo.DimCustomer       AS c   ON f.CustomerKey  = c.CustomerKey
LEFT JOIN dbo.DimGeography      AS g   ON c.GeographyKey = g.GeographyKey;

/*
WHY THIS CHECK
- A customer lives in one place but could have bought the product in another; we would then have
  a mismatch between the customer's residence and the place of purchase.
- The query joins sales to customers (CustomerKey) and customers to geography (GeographyKey), then
  checks whether the sales territory assigned to the sale matches the one associated with the
  customer's address.

EXAMPLE (made-up data)
| Sale | Sale territory | Customer territory | Outcome           |
|------|----------------|--------------------|-------------------|
| 1    | France         | France             | Match             |
| 2    | Germany        | Germany            | Match             |
| 3    | France         | Germany            | Different         |
| 4    | Australia      | Australia          | Match             |
| 5    | Canada         | NULL               | Missing geography |

RESULT OF THE EXAMPLE
| SalesRows | RowsSameTerritory | RowsDifferentTerritory | RowsWithoutGeography |
|-----------|-------------------|------------------------|----------------------|
| 5         | 3                 | 1                      | 1                    |

FACTS
- All 60,398 rows have the same territory on the sale and in the customer's record:
  no different rows, no customers without geography.
- Each customer therefore belongs to a single territory: in this file the number of customers
  can be added up across countries, and the customer's city and state (DimGeography) can be used
  for finer detail.
*/


-- ---------------------------------------------------------------------
-- 1.3 In which currency does each country buy?
-- ---------------------------------------------------------------------
SELECT
    t.SalesTerritoryCountry                         AS Country,
    cu.CurrencyAlternateKey                         AS CurrencyCode,
    cu.CurrencyName                                 AS Currency,
    COUNT(*)                                        AS SalesRows,
    CAST(SUM(f.SalesAmount) AS DECIMAL(12,2))       AS Revenue
FROM dbo.FactInternetSales      AS f
JOIN dbo.DimSalesTerritory      AS t   ON f.SalesTerritoryKey = t.SalesTerritoryKey
JOIN dbo.DimCurrency            AS cu  ON f.CurrencyKey       = cu.CurrencyKey
GROUP BY t.SalesTerritoryCountry, cu.CurrencyAlternateKey, cu.CurrencyName
ORDER BY Country, Revenue DESC;

/*
FACTS
- The country does not determine the currency. France and Germany almost always buy in US dollars
  (98.2% and 98.6% of the rows); the French franc and the German mark appear in a few rows
  (59 and 76) and the euro never appears.
- Australia, Canada and the United Kingdom also have some rows in US dollars (357, 511
  and 205), and the United States has 26 rows in Canadian dollars.
- Check: the rows of the 13 combinations add up to 60,398.

HYPOTHESES
- The rows in francs and marks are worth about 3,060 and 3,129 each on average, like the premium
  bikes of 2011: they may belong only to the first sales period.

DECISION
- CurrencyKey is not reliable geographic information: for geography I use the territory.
*/


-- ---------------------------------------------------------------------
-- 1.4 Are the amounts converted into the customer's currency?
--     If they were, the same product would have different prices from one currency to another.
-- ---------------------------------------------------------------------

-- Step 1: for each product, in how many currencies it is sold and at how many different prices
WITH ByProduct AS (
    SELECT
        f.ProductKey,
        COUNT(DISTINCT f.CurrencyKey)       AS CurrencyCount,
        COUNT(DISTINCT f.UnitPrice)         AS PriceCount
    FROM dbo.FactInternetSales AS f
    GROUP BY f.ProductKey
)

-- Step 2: how many products sold in several currencies have more than one price
SELECT
    COUNT(*)                                                    AS ProductCount,
    SUM(CASE WHEN CurrencyCount > 1
             THEN 1 ELSE 0 END)                                 AS ProductsInSeveralCurrencies,
    SUM(CASE WHEN CurrencyCount > 1 AND PriceCount > 1
             THEN 1 ELSE 0 END)                                 AS OfWhichWithSeveralPrices
FROM ByProduct;

/*
FACTS
- All 158 products are sold in several currencies and none has more than one price: the same
  product has the same price in US dollars, Australian dollars, pounds and so on.
  The amounts are not converted into the customer's currency.
- Each ProductKey has a single price over the whole period.

HYPOTHESES
- All the amounts are in US dollars (it is the price paid by US customers) and CurrencyKey only
  shows the payment currency.
- A model includes several products. When the price of a product changes, it seems to get a new key
  to tell it apart from the previous one: this is why each key has a single price.
- In file 01 the prices of some models go up by 12%: if each key has a single price, in the views
  it will be better to group by model or by product name, not by key.

DECISION
- I add up SalesAmount across countries without conversions and leave currency out of the model.
*/


-- =====================================================================
-- 2. SALES AND MARGINS BY COUNTRY
-- =====================================================================

-- ---------------------------------------------------------------------
-- 2.1 How much does each country sell, how does it grow, and with what gross margin? (2011-2013)
--     The years become columns with SUM(CASE WHEN ...): one row per country.
-- ---------------------------------------------------------------------

-- Step 1: totals by country
WITH ByCountry AS (
    SELECT
        t.SalesTerritoryCountry                                         AS Country,
        COUNT(DISTINCT f.CustomerKey)                                   AS CustomerCount,
        COUNT(DISTINCT f.SalesOrderNumber)                              AS OrderCount,
        SUM(CASE WHEN d.CalendarYear = 2011 THEN f.SalesAmount ELSE 0 END)  AS Revenue2011,
        SUM(CASE WHEN d.CalendarYear = 2012 THEN f.SalesAmount ELSE 0 END)  AS Revenue2012,
        SUM(CASE WHEN d.CalendarYear = 2013 THEN f.SalesAmount ELSE 0 END)  AS Revenue2013,
        SUM(f.SalesAmount)                                              AS Revenue,
        SUM(f.SalesAmount - f.TotalProductCost)                         AS GrossProfit
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey      = d.DateKey
    JOIN dbo.DimSalesTerritory      AS t   ON f.SalesTerritoryKey = t.SalesTerritoryKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY t.SalesTerritoryCountry
)

-- Step 2: shares and metrics
SELECT
    Country,
    CustomerCount,
    OrderCount,
    CAST(Revenue2011 AS DECIMAL(12,2))                      AS Revenue2011,
    CAST(Revenue2012 AS DECIMAL(12,2))                      AS Revenue2012,
    CAST(Revenue2013 AS DECIMAL(12,2))                      AS Revenue2013,
    CAST(Revenue     AS DECIMAL(12,2))                      AS TotalRevenue,
    CAST(100.0 * Revenue / SUM(Revenue) OVER ()
         AS DECIMAL(5,2))                                   AS RevenueSharePct,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))     AS GrossMarginPct,
    CAST(Revenue / CustomerCount AS DECIMAL(10,2))          AS RevenuePerCustomer
FROM ByCountry
ORDER BY TotalRevenue DESC;

/*
FACTS
- Checks: the revenue of the six countries adds up to 29,269,561.45 (2 cents of rounding compared
  with file 01) and the orders to 26,774 (2,216 + 3,269 + 21,289). There are 17,977 active
  customers in 2011-2013.
- The United States (31.97%) and Australia (30.86%) together make up 62.8% of revenue. Next come
  the United Kingdom 11.57%, Germany 9.88%, France 9.01% and Canada 6.71%.
- Australia has less than half the customers of the United States (3,543 against 7,549) but almost
  the same revenue: 2,549.13 per customer against 1,239.56. In 2011 it was the largest market
  (2.56 million against 2.46).
- The 2012 decline is not the same everywhere. Canada (-46.2%), the United States (-41.5%) and
  Australia (-17.0%) go down; France (+57.7%), the United Kingdom (+29.4%) and Germany (+16.9%)
  go up. Overall: North America -42.4%, Europe +32.9%.
- In 2013 every country grows: from 2.0 times (Australia) to 3.8 times (United States).
- The gross margin % is almost the same everywhere: from 40.66% (Australia) to 41.89% (Canada).
- Orders per customer: Canada 2.07, Australia 1.85, United States 1.22.

HYPOTHESES
- The 2012 decline is the mix effect of file 01 (exit of the premium models): if it hit mainly
  North America, those models must have had a larger share there in 2011.
  Checked in query 2.3: this is not the case.
*/


-- ---------------------------------------------------------------------
-- 2.2 Why does the gross margin % change from one country to another? Comparing the product mix (2013)
-- ---------------------------------------------------------------------

-- Step 1: totals by country, with revenue split by category and by bike line
WITH ByCountry AS (
    SELECT
        t.SalesTerritoryCountry                                         AS Country,
        SUM(f.SalesAmount)                                              AS Revenue,
        SUM(f.SalesAmount - f.TotalProductCost)                         AS GrossProfit,
        SUM(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN f.SalesAmount ELSE 0 END)                         AS BikeRevenue,
        SUM(CASE WHEN pc.EnglishProductCategoryName = 'Bikes'
                 THEN f.OrderQuantity ELSE 0 END)                       AS BikeUnits,
        SUM(CASE WHEN ps.EnglishProductSubcategoryName = 'Mountain Bikes'
                 THEN f.SalesAmount ELSE 0 END)                         AS MountainRevenue,
        SUM(CASE WHEN ps.EnglishProductSubcategoryName = 'Road Bikes'
                 THEN f.SalesAmount ELSE 0 END)                         AS RoadRevenue,
        SUM(CASE WHEN ps.EnglishProductSubcategoryName = 'Touring Bikes'
                 THEN f.SalesAmount ELSE 0 END)                         AS TouringRevenue
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimSalesTerritory      AS t   ON f.SalesTerritoryKey     = t.SalesTerritoryKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE d.CalendarYear = 2013
    GROUP BY t.SalesTerritoryCountry
)

-- Step 2: gross margin, share of bikes, average price and share of each line in bike revenue
SELECT
    Country,
    CAST(Revenue AS DECIMAL(12,2))                                      AS Revenue,
    CAST(100.0 * GrossProfit / Revenue AS DECIMAL(5,2))                 AS GrossMarginPct,
    CAST(100.0 * BikeRevenue / Revenue AS DECIMAL(5,2))                 AS BikeSharePct,
    CAST(BikeRevenue / NULLIF(BikeUnits, 0) AS DECIMAL(10,2))           AS AvgBikePrice,  -- NULLIF avoids a division by zero
    CAST(100.0 * MountainRevenue / NULLIF(BikeRevenue, 0)
         AS DECIMAL(5,2))                                               AS MountainSharePct,
    CAST(100.0 * RoadRevenue / NULLIF(BikeRevenue, 0)
         AS DECIMAL(5,2))                                               AS RoadSharePct,
    CAST(100.0 * TouringRevenue / NULLIF(BikeRevenue, 0)
         AS DECIMAL(5,2))                                               AS TouringSharePct
FROM ByCountry
ORDER BY Revenue DESC;

/*
FACTS (2013)
- The gross margin % goes from 40.14% in Australia to 43.18% in Canada: a 3-point difference.
- The average bike price is similar everywhere (from 1,546.86 to 1,623.42): price is not what
  makes the difference.
- The mix changes. Mountain bikes are 48.07% in the United States and 47.44% in Canada, but only
  30.21% in Australia, where Road bikes are 45.93% (between 23.77% and 34.48% in the other
  countries). Touring bikes are similar everywhere (between 22.79% and 28.79%).
- In Canada bikes are only 86.46% of revenue: accessories and clothing are worth 13.54%,
  against 4.6-6.8% in the other countries.
- Verification: applying the margins of file 01 (Mountain 45.45%, Road 36.36%, Touring 37.84%,
  non-bike 55.24%) to each country's mix gives almost the actual margin:
  Australia 40.19% (actual 40.14%), United States 42.07% (42.10%), Canada 43.01% (43.18%).

CONCLUSION
- The margin differences between countries are a mix effect: more Mountain bikes and more
  accessories raise the margin, more Road bikes lower it. They do not come from different prices
  or costs by country.
*/


-- ---------------------------------------------------------------------
-- 2.3 Why does revenue fall in North America and Australia in 2012 but grow in Europe?
--     I break down the change in bike revenue into units sold and average price,
--     and I measure the 2011 share of the two premium models that left the catalog.
-- ---------------------------------------------------------------------

-- Step 1: bike units and revenue by country, with 2011 and 2012 in columns
WITH ByCountry AS (
    SELECT
        t.SalesTerritoryCountry                                         AS Country,
        SUM(CASE WHEN d.CalendarYear = 2011 THEN f.OrderQuantity ELSE 0 END)    AS Units2011,
        SUM(CASE WHEN d.CalendarYear = 2012 THEN f.OrderQuantity ELSE 0 END)    AS Units2012,
        SUM(CASE WHEN d.CalendarYear = 2011 THEN f.SalesAmount   ELSE 0 END)    AS Revenue2011,
        SUM(CASE WHEN d.CalendarYear = 2012 THEN f.SalesAmount   ELSE 0 END)    AS Revenue2012,
        SUM(CASE WHEN d.CalendarYear = 2011
                  AND p.ModelName IN ('Road-150', 'Mountain-100')
                 THEN f.SalesAmount ELSE 0 END)                         AS PremiumRevenue2011
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey          = d.DateKey
    JOIN dbo.DimSalesTerritory      AS t   ON f.SalesTerritoryKey     = t.SalesTerritoryKey
    JOIN dbo.DimProduct             AS p   ON f.ProductKey            = p.ProductKey
    JOIN dbo.DimProductSubcategory  AS ps  ON p.ProductSubcategoryKey = ps.ProductSubcategoryKey
    JOIN dbo.DimProductCategory     AS pc  ON ps.ProductCategoryKey   = pc.ProductCategoryKey
    WHERE pc.EnglishProductCategoryName = 'Bikes'
      AND d.CalendarYear IN (2011, 2012)
    GROUP BY t.SalesTerritoryCountry
)

-- Step 2: changes in units, average price and revenue, and share of the premium models in 2011
SELECT
    Country,
    Units2011,
    Units2012,
    CAST(100.0 * (Units2012 - Units2011) / Units2011
         AS DECIMAL(7,2))                                               AS UnitsYoYPct,
    CAST(Revenue2011 / Units2011 AS DECIMAL(10,2))                      AS AvgPrice2011,
    CAST(Revenue2012 / Units2012 AS DECIMAL(10,2))                      AS AvgPrice2012,
    CAST(100.0 * (Revenue2012 / Units2012 - Revenue2011 / Units2011)
         / (Revenue2011 / Units2011) AS DECIMAL(7,2))                   AS AvgPriceYoYPct,
    CAST(100.0 * (Revenue2012 - Revenue2011) / Revenue2011
         AS DECIMAL(7,2))                                               AS RevenueYoYPct,
    CAST(100.0 * PremiumRevenue2011 / Revenue2011
         AS DECIMAL(5,2))                                               AS PremiumShare2011Pct
FROM ByCountry
ORDER BY RevenueYoYPct;

/*
FACTS
- Check: units add up to 2,216 in 2011 and 3,269 in 2012, as in file 01.
- In 2011 the two premium models have a similar share in every country: between 94.46%
  and 98.30% of bike revenue.
- The average price falls everywhere by a similar amount: from -38.53% in France to -48.10%
  in the United States.
- The difference is in the units sold. France +156.43%, United Kingdom +131.43% and Germany
  +93.71% (Europe as a whole from 490 to 1,103 units, +125%); Australia +43.77%;
  United States +12.60% and Canada -0.59% (North America from 940 to 1,036 units, +10%).
- With an average price that is almost halved, about twice the units are needed to keep the same
  revenue: only Europe manages to do so.

CONCLUSION
- The hypothesis made in 2.1 is not confirmed: the premium models did not have a larger
  share in North America. The mix effect is the same in every country; what changes is the growth in volumes,
  strong in Europe and almost flat in North America.

HYPOTHESES
- The European countries start from small volumes (between 140 and 175 bikes in 2011): they may be
  younger markets, still growing.
*/


-- =====================================================================
-- 3. SEASONALITY BY HEMISPHERE
-- =====================================================================

-- ---------------------------------------------------------------------
-- 3.1 Does the June peak appear in both hemispheres? (2011-2013)
--     Southern hemisphere = Australia, northern hemisphere = all the other countries
--     (the countries with sales are the six of query 1.1).
-- ---------------------------------------------------------------------

-- Step 1: revenue by year and month, split between the two hemispheres
WITH ByMonth AS (
    SELECT
        d.CalendarYear                                                  AS Year,
        d.MonthNumberOfYear                                             AS MonthNumber,
        d.EnglishMonthName                                              AS MonthName,
        SUM(CASE WHEN t.SalesTerritoryCountry <> 'Australia'
                 THEN f.SalesAmount ELSE 0 END)                         AS NorthRevenue,
        SUM(CASE WHEN t.SalesTerritoryCountry =  'Australia'
                 THEN f.SalesAmount ELSE 0 END)                         AS SouthRevenue
    FROM dbo.FactInternetSales      AS f
    JOIN dbo.DimDate                AS d   ON f.OrderDateKey      = d.DateKey
    JOIN dbo.DimSalesTerritory      AS t   ON f.SalesTerritoryKey = t.SalesTerritoryKey
    WHERE d.CalendarYear BETWEEN 2011 AND 2013
    GROUP BY d.CalendarYear, d.MonthNumberOfYear, d.EnglishMonthName
)

-- Step 2: share of each month in the annual revenue of the same hemisphere
SELECT
    Year,
    MonthNumber,
    MonthName,
    CAST(NorthRevenue AS DECIMAL(12,2))                     AS NorthRevenue,
    CAST(100.0 * NorthRevenue
         / SUM(NorthRevenue) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS NorthSharePct,       -- an "average" month is worth 8.33%
    CAST(SouthRevenue AS DECIMAL(12,2))                     AS SouthRevenue,
    CAST(100.0 * SouthRevenue
         / SUM(SouthRevenue) OVER (PARTITION BY Year)
         AS DECIMAL(5,2))                                   AS SouthSharePct
FROM ByMonth
ORDER BY Year, MonthNumber;

/*
FACTS
- Six countries have sales (2.1), and only Australia is in the southern hemisphere.
- Northern hemisphere: June is a peak in all three years (10.43% - 9.64% - 10.65%),
  always above May (7.63% - 6.68% - 7.74%) and July (8.28% - 6.85% - 8.15%).
- Southern hemisphere: June is a peak in 2011 (10.42%, the highest month of the year and almost
  identical to the north), is just above July in 2012 (9.27% against 8.93%) and is no longer a
  peak in 2013 (8.39%, below July 9.04% and August 10.02%).
- There is no reversed seasonality: in Australia, January and February, which are summer months,
  are not stronger (January 8.08% - 5.82% - 5.25%; February 7.96% - 6.63% - 4.04%).
- The strong January-February 2012 seen in file 01 comes only from the north (10.00% and 9.85%,
  against 5.82% and 6.63% in the south).
- In 2013 the second half is worth about 59% of the year in both hemispheres;
  in 2012 it is 59% in the south and 51% in the north.
- Check: in 2011 north (4,511,793.69) + south (2,563,732.25) = 2011 revenue in file 01.

HYPOTHESES
- The June peak does not depend on the weather: in 2011 it is identical in the two hemispheres,
  where June falls in opposite seasons. It is more likely a feature of the sample dataset.
- The stronger second half in 2012 and 2013 is mostly growth during the year, not seasonality.

DECISION
- In the dashboard I show the monthly trend, but without reading it "by season".
*/


/* =====================================================================
   4. SUMMARY OF FINDINGS
   =====================================================================
   1. Sales are made in six countries and three macro-areas of almost equal size (North America
      38.68%, Pacific 30.86%, Europe 30.46%). The United States and Australia make up 62.8% of
      revenue; in the United States online sales are almost all in the west.
   2. Australia has less than half the customers of the United States but spends twice as much
      per customer (2,549.13 against 1,239.56).
   3. The 2012 decline affects North America and Australia, while Europe grows. The average bike
      price almost halves everywhere; the difference is in the units sold, which more than double
      in Europe and stay almost flat in North America.
   4. The gross margin % is similar in every country (between 40.66% and 41.89% in 2011-2013): the
      small differences are a mix effect between Mountain, Road and accessories.
   5. The June peak does not depend on the weather: in 2011 it is identical in the two hemispheres,
      and there is no reversed seasonality in Australia.

   Decisions for the model
   - Geography on three levels (group, country, region), analyzed by country.
   - The territory of the sale always matches the customer's.
   - No currency dimension: the amounts are not converted and can be added up across countries.
   - Products to be grouped by model, not by ProductKey.

   Dataset limitations (sample data)
   - Three US regions with almost no online sales.
   - CurrencyKey does not follow the country (France and Germany buy 98% in US dollars).
   - No weather-related seasonality: the June 2011 peak is the same in the two hemispheres.
   ===================================================================== */
