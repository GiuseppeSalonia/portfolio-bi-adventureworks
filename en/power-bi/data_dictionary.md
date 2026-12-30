# Data dictionary: "AdventureWorks online sales" Power BI report

This document describes the model of the `Power_BI_Report.pbix` file: tables, relationships, visible columns and the 27 DAX measures, with their definitions and formulas.

- **Source**: `AdventureWorksDW2025` database on SQL Server, read through five views (`05_views.sql`).
- **Scope**: online channel only. The report shows the full years 2011-2013 (filter `IsFullYear = 1` on all pages).
- **Origin of this document**: generated from the model; inside the report, the same information is in the hidden calculated table `Data Dictionary` (DAX `INFO.VIEW` functions).

## Contents

1. [Tables](#tables)
2. [Relationships](#relationships)
3. [Columns](#columns)
4. [Measures](#measures)
5. [DAX formulas](#dax-formulas)

## Tables

| Table | Role | Source SQL view | Contents |
|---|---|---|---|
| Sales | Facts | `vw_Sales` | One row per online order line (60,398 rows). |
| Calendar | Dimension | `vw_Calendar` | One row per day, 2010-2014 (1,826 rows). Marked as date table. |
| Products | Dimension | `vw_Products` | The 158 products sold online, with model, subcategory and category. |
| Customers | Dimension | `vw_Customers` | The 18,484 online customers, without personal data (name, email, address). |
| Territories | Dimension | `vw_Territories` | The 10 sales territories on three levels: group, country, region. |
| _Measures | Measures table | — | Contains only the DAX measures. |

## Relationships

Star schema: four one-to-many relationships that filter in a single direction (from the dimension to the facts).

| Dimension (one side) | Facts (many side) | Key |
|---|---|---|
| Calendar | Sales | `DateKey` |
| Customers | Sales | `CustomerKey` |
| Products | Sales | `ProductKey` |
| Territories | Sales | `TerritoryKey` |

## Columns

This section lists the columns visible in the report. The following are **hidden** and therefore not listed: the four keys (`DateKey`, `ProductKey`, `CustomerKey`, `TerritoryKey`), both in `Sales` and in the dimensions, and the `Quantity`, `Revenue`, `Cost` and `GrossProfit` columns of `Sales`, which the visuals use only through measures.

### Calendar

| Column | Type | Description |
|---|---|---|
| Date | Date | Calendar day; column of the marked date table. |
| Year | Whole number | Calendar year (2010-2014). |
| Quarter | Whole number | Quarter of the year (1-4). |
| MonthNumber | Whole number | Month of the year (1-12); used to sort the MonthName column. |
| MonthName | Text | Month name, sorted by MonthNumber. |
| YearMonth | Whole number | Year and month in YYYYMM format (e.g. 201306). |
| IsFullYear | Whole number | 1 for 2011, 2012 and 2013; 0 for the incomplete years 2010 and 2014. |

### Customers

| Column | Type | Description |
|---|---|---|
| City | Text | City of the customer. |
| StateProvince | Text | State or province of the customer. |
| Occupation | Text | Stated occupation. |
| YearlyIncome | Fixed decimal | Stated yearly income. |
| IncomeBand | Text | Four income bands, numbered so that they sort correctly. |
| CustomerType | Text | "Bike buyer" if the customer has bought at least one bike, otherwise "Accessories only". |
| FirstOrderDate | Date | Date of the customer's first online order. |
| FirstOrderYear | Whole number | Year of the first order. |

### Products

| Column | Type | Description |
|---|---|---|
| Product | Text | Product name; for bikes and clothing it includes color and size. |
| Model | Text | Model; the level used to group products. |
| Subcategory | Text | Subcategory (e.g. Road Bikes, Helmets). |
| Category | Text | Bikes, Accessories or Clothing. |
| Color | Text | Product color. |

### Territories

| Column | Type | Description |
|---|---|---|
| TerritoryGroup | Text | Macro-area: Europe, North America, Pacific. |
| Country | Text | Country of the sales territory. |
| Region | Text | Sales region (for the United States: Northwest, Southwest...). |

### Sales

| Column | Type | Description |
|---|---|---|
| OrderNumber | Text | Order code (e.g. SO43697); used to count orders. |
| OrderLine | Whole number | Position of the line within the order. |

## Measures

All the measures are in the `_Measures` table. Each name links to its formula in the next section.

### Core measures

| Measure | Description |
|---|---|
| [Revenue](#revenue) | Online sales amount, excluding taxes and shipping. |
| [Cost](#cost) | Standard cost of the products sold. |
| [Gross Profit](#gross-profit) | Gross profit: revenue minus standard cost. |
| [Gross Margin %](#gross-margin-) | Gross profit divided by revenue. |
| [Orders](#orders) | Number of distinct orders. |
| [Units](#units) | Units sold. |
| [Customers](#customers-1) | Distinct customers with at least one purchase in the period. |
| [Average Order Value](#average-order-value) | Revenue divided by number of orders. |
| [Revenue per Customer](#revenue-per-customer) | Revenue divided by active customers. |

### Year-over-year comparison

| Measure | Description |
|---|---|
| [Revenue PY](#revenue-py) | Revenue of the previous year. Blank if the previous year is incomplete or if more than one year is selected. |
| [Revenue YoY %](#revenue-yoy-) | % change in revenue compared with the previous year. |
| [Orders PY](#orders-py) | Orders of the previous year, with the same rules as Revenue PY. |
| [Orders YoY %](#orders-yoy-) | % change in orders compared with the previous year. |
| [Gross Margin % PY](#gross-margin--py) | Gross margin % of the previous year, with the same rules as Revenue PY. |
| [Gross Margin YoY (pp)](#gross-margin-yoy-pp) | Difference in gross margin % compared with the previous year, in percentage points. |

### Shares of the total

| Measure | Description |
|---|---|
| [Revenue Share % (products)](#revenue-share--products) | Share of revenue over the total of the selected products. |
| [Units Share % (products)](#units-share--products) | Share of units over the total of the selected products. |
| [Revenue Share % (territories)](#revenue-share--territories) | Share of revenue over the total of the selected territories. |
| [Customer Share %](#customer-share-) | Share of customers over the total of the selected customers. |
| [Revenue Share % (customers)](#revenue-share--customers) | Share of revenue over the total of the selected customers. |

### New and returning customers

| Measure | Description |
|---|---|
| [New Customers](#new-customers) | Customers whose first order falls within the period. |
| [Returning Customers](#returning-customers) | Customers active in the period who had already purchased before. |
| [Returning Customer Share %](#returning-customer-share-) | Returning customers divided by active customers. |
| [New Customer Revenue](#new-customer-revenue) | Revenue of the period generated by new customers. |
| [Returning Customer Revenue](#returning-customer-revenue) | Revenue of the period generated by returning customers. |
| [Returning Revenue Share %](#returning-revenue-share-) | Share of revenue generated by returning customers. |
| [Bike Buyer Share %](#bike-buyer-share-) | Share of customers who bought at least one bike. |

**Common rules**

- The "PY" (previous year) measures return blank if more than one year is selected or if the previous year is incomplete: this way 2011 is not compared with the three days of 2010.
- Changes in a percentage (gross margin) are in percentage points, not in percent.
- `Orders` and `Customers` are distinct counts: totals are not the sum of the rows.
- New and returning depend on the period: the returning customers of a year are not the sum of those of its months.

## DAX formulas

### Core measures

#### Revenue

```dax
Revenue = SUM ( Sales[Revenue] )
// Revenue: sum of the sales amounts of the rows in the current context
// (year, country, product... whatever the visual is filtering)
```

#### Cost

```dax
Cost = SUM ( Sales[Cost] )
// Standard cost of the products sold
```

#### Gross Profit

```dax
Gross Profit = SUM ( Sales[GrossProfit] )
// Gross Profit = Revenue - Cost (already calculated row by row in the view)
```

#### Gross Margin %

```dax
Gross Margin % = DIVIDE ( [Gross Profit], [Revenue] )
// Ratio of gross profit to revenue.
// DIVIDE instead of "/" returns blank, not an error, when revenue is zero.
```

#### Orders

```dax
Orders = DISTINCTCOUNT ( Sales[OrderNumber] )
// One order has several rows, so the distinct order numbers are counted
```

#### Units

```dax
Units = SUM ( Sales[Quantity] )
// Units sold
```

#### Customers

```dax
Customers = DISTINCTCOUNT ( Sales[CustomerKey] )
// Active customers: distinct customers with at least one purchase in the current context
```

#### Average Order Value

```dax
Average Order Value = DIVIDE ( [Revenue], [Orders] )
// Revenue divided by number of orders
```

#### Revenue per Customer

```dax
Revenue per Customer = DIVIDE ( [Revenue], [Customers] )
// Average spend per customer active in the period: revenue divided by distinct customers.
```

### Year-over-year comparison

#### Revenue PY

```dax
Revenue PY =
IF (
    HASONEVALUE ( 'Calendar'[Year] ),               -- calculate only if a single year is selected
    CALCULATE (
        [Revenue],                                  -- the measure to recalculate...
        SAMEPERIODLASTYEAR ( 'Calendar'[Date] ),    -- ...on the same dates, one year earlier
        'Calendar'[IsFullYear] = 1                  -- ...but only if that year is complete
    )
)
// PY = previous year. Returns blank for 2011 (2010 is incomplete) and on the total.
```

#### Revenue YoY %

```dax
Revenue YoY % =
VAR CurrentValue = [Revenue]
VAR PriorValue = [Revenue PY]
RETURN
    DIVIDE ( CurrentValue - PriorValue, PriorValue )
// Change compared with the previous year. Blank if there is no previous year.
```

#### Orders PY

```dax
Orders PY =
IF (
    HASONEVALUE ( 'Calendar'[Year] ),
    CALCULATE (
        [Orders],
        SAMEPERIODLASTYEAR ( 'Calendar'[Date] ),
        'Calendar'[IsFullYear] = 1
    )
)
// Orders of the previous year, with the same rules as Revenue PY.
```

#### Orders YoY %

```dax
Orders YoY % =
VAR CurrentValue = [Orders]
VAR PriorValue = [Orders PY]
RETURN
    DIVIDE ( CurrentValue - PriorValue, PriorValue )
// % change in the number of orders compared with the previous year.
```

#### Gross Margin % PY

```dax
Gross Margin % PY =
IF (
    HASONEVALUE ( 'Calendar'[Year] ),
    CALCULATE (
        [Gross Margin %],
        SAMEPERIODLASTYEAR ( 'Calendar'[Date] ),
        'Calendar'[IsFullYear] = 1
    )
)
// Gross margin % of the previous year, with the same rules as Revenue PY.
```

#### Gross Margin YoY (pp)

```dax
Gross Margin YoY (pp) =
VAR CurrentValue = [Gross Margin %]
VAR PriorValue = [Gross Margin % PY]
RETURN
    IF ( NOT ISBLANK ( PriorValue ), ( CurrentValue - PriorValue ) * 100 )
// Difference between two percentages, expressed in percentage points (pp).
// Example: if gross margin goes from 40% to 42%, the change is +2.
```

### Shares of the total

#### Revenue Share % (products)

```dax
Revenue Share % (products) =
DIVIDE (
    [Revenue],                                        -- revenue of the row (e.g. one category)
    CALCULATE ( [Revenue], ALLSELECTED ( Products ) ) -- revenue of all the selected products
)
// Share of a product, model or category over the total of the selected products.
```

#### Units Share % (products)

```dax
Units Share % (products) =
DIVIDE (
    [Units],
    CALCULATE ( [Units], ALLSELECTED ( Products ) )
)
// Same as above, but on units sold.
```

#### Revenue Share % (territories)

```dax
Revenue Share % (territories) =
DIVIDE (
    [Revenue],
    CALCULATE ( [Revenue], ALLSELECTED ( Territories ) )
)
// Share of a country, group or region over the total of the selected territories.
```

#### Customer Share %

```dax
Customer Share % =
DIVIDE (
    [Customers],
    CALCULATE ( [Customers], ALLSELECTED ( Customers ) )
)
// Share of a group of customers (type, income band, occupation) over the selected customers.
```

#### Revenue Share % (customers)

```dax
Revenue Share % (customers) =
DIVIDE (
    [Revenue],
    CALCULATE ( [Revenue], ALLSELECTED ( Customers ) )
)
// Revenue share of a group of customers over the total of the selected customers.
```

### New and returning customers

#### New Customers

```dax
New Customers =
VAR PeriodStart = MIN ( 'Calendar'[Date] )      -- first day of the period in the current context
VAR PeriodEnd = MAX ( 'Calendar'[Date] )        -- last day of the period in the current context
RETURN
    CALCULATE (
        [Customers],                                -- customers active in the period...
        Customers[FirstOrderDate] >= PeriodStart,   -- ...whose first order
        Customers[FirstOrderDate] <= PeriodEnd      --    falls within the same period
    )
// Customers active in the period whose first order falls within that same period.
// MIN and MAX return the first and last day of the period of the cell, which can be a year or a month.
```

#### Returning Customers

```dax
Returning Customers = [Customers] - [New Customers]
// Customers active in the period who had already purchased before.
```

#### Returning Customer Share %

```dax
Returning Customer Share % = DIVIDE ( [Returning Customers], [Customers] )
// Share of returning customers over the active customers of the period.
```

#### New Customer Revenue

```dax
New Customer Revenue =
VAR PeriodStart = MIN ( 'Calendar'[Date] )
VAR PeriodEnd = MAX ( 'Calendar'[Date] )
RETURN
    CALCULATE (
        [Revenue],
        Customers[FirstOrderDate] >= PeriodStart,
        Customers[FirstOrderDate] <= PeriodEnd
    )
// Revenue of the period generated by new customers (same logic as New Customers).
```

#### Returning Customer Revenue

```dax
Returning Customer Revenue = [Revenue] - [New Customer Revenue]
// Revenue of the period generated by returning customers.
```

#### Returning Revenue Share %

```dax
Returning Revenue Share % = DIVIDE ( [Returning Customer Revenue], [Revenue] )
// Share of the revenue of the period generated by returning customers.
```

#### Bike Buyer Share %

```dax
Bike Buyer Share % =
DIVIDE (
    CALCULATE (
        [Customers],
        KEEPFILTERS ( Customers[CustomerType] = "Bike buyer" )   -- only the customers who bought bikes
    ),
    [Customers]                                                  -- all the customers in the current context
)
// Share of the customers of a group (income band, country...) who bought at least one bike.
```
