/* =====================================================================
   BI PORTFOLIO - ADVENTUREWORKS
   File 06 - Checks supporting the Excel file (phase 4 of the project)
   ---------------------------------------------------------------------
   Database : AdventureWorksDW2025 on SQL Server 2025
   Channel  : Internet (views dbo.vw_Sales, dbo.vw_Calendar, dbo.vw_Products)
   Purpose  : answer with a query the questions that come up while building
              Management_Control_AdventureWorks.xlsx, when the figure cannot be read
              from the monthly table tblActuals (for example an exact date).

   Contents
     1. Launch date of the product lines

   Definitions
     ProductLine = subcategory for bikes (Road Bikes, Mountain Bikes, Touring Bikes),
                   category for Accessories and Clothing. It is the same rule as the
                   ProductLine column created in Power Query.

   The figures quoted in the comments are the results of the queries in this file
   (run on November 16, 2026).
   ===================================================================== */

USE AdventureWorksDW2025;
GO


-- =====================================================================
-- 1. LAUNCH DATE OF THE PRODUCT LINES
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1.1 On which day does each line start, and how many days of sales does it have by the end of 2012?
--     This is needed for the 2013 budget: for the lines without a full year of history, budget units
--     are calculated from the daily pace of the first days (Assumptions sheet, assumption 2).
-- ---------------------------------------------------------------------

-- Step 1: each sale with its line (same rule as the ProductLine column in Excel)
WITH SalesWithLine AS (
    SELECT
        CASE WHEN p.Category = 'Bikes'
             THEN p.Subcategory
             ELSE p.Category END                        AS ProductLine,
        c.Date,
        c.Year,
        v.Quantity
    FROM dbo.vw_Sales           AS v
    JOIN dbo.vw_Calendar        AS c   ON v.DateKey    = c.DateKey
    JOIN dbo.vw_Products        AS p   ON v.ProductKey = p.ProductKey
)

-- Step 2: for each line, first day of sale, days of sale until the end of 2012
--         (both ends included, hence "+ 1") and units sold in 2012
SELECT
    ProductLine,
    MIN(Date)                                           AS FirstSale,
    DATEDIFF(DAY, MIN(Date), '2012-12-31') + 1          AS DaysToEndOf2012,
    SUM(CASE WHEN Year = 2012
             THEN Quantity ELSE 0 END)                  AS Units2012
FROM SalesWithLine
GROUP BY ProductLine
ORDER BY FirstSale;

/*
RESULT
    ProductLine       FirstSale      DaysToEndOf2012   Units2012
    Road Bikes        2010-12-29     734               2,158
    Mountain Bikes    2010-12-29     734               1,098
    Clothing          2012-12-28     4                 22
    Touring Bikes     2012-12-28     4                 13
    Accessories       2012-12-28     4                 106

FACTS
- Road Bikes and Mountain Bikes are sold from the first day of data (December 29, 2010).
- Touring Bikes, Accessories and Clothing all start on the same day, December 28, 2012:
  in 2012 they have 4 days of sales (December 28, 29, 30 and 31).
- Check: the 2012 units add up to 3,397 (2,158 + 1,098 + 22 + 13 + 106), as in
  file 01 (query 2.1) and in the Checks sheet of the Excel file.
- For Accessories and Clothing the date confirms file 01 (query 3.2). For Touring it is new
  information: file 01 only showed "13 units in 2012", without the date.

HYPOTHESES
- Three lines launched on the same day at the end of December support the hypothesis of file 01:
  the catalog seems to change every year at the end of December. It is a feature of the sample
  dataset.

DECISION
- In the Assumptions sheet, the parameter for the days of sale of the new lines in the base year
  is 4 (cell p_LaunchDays) for all three new lines.
- 2013 budget units of the new lines = 2012 units / 4 * 365:
  Touring Bikes 1,186, Accessories 9,673, Clothing 2,008.

LIMITATION
- Four days at the turn of the year are a weak basis for estimating a full year:
  this must be stated in the Assumptions sheet and in the README.
*/
