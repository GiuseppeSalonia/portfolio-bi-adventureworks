**English** · [Italiano](README.it.md)

# AdventureWorks online sales: a Business Intelligence portfolio project

An end-to-end analysis of the online sales of **AdventureWorks**, the bicycle company in Microsoft's **AdventureWorksDW2025** sample database. The project starts with data exploration and preparation in **SQL Server**, continues with a **Power BI** report and ends with a **management control (FP&A) workbook in Excel**: budget, variance analysis and forecast.

![Power BI report, Overview page](en/screenshots/power-bi/01_overview.png)

## At a glance

- **Questions**: How did online sales perform between 2011 and 2013? Which products, countries and customers matter most? How far did 2013 move away from a budget, and how reliable is a forecast made during the year?
- **Scope**: online channel only, 2011-2013. In total 29.27 million in revenue, 26,774 orders, 17,977 customers and a gross margin of 41.1%.
- **Tools**: SQL Server 2025 (T-SQL), Power BI Desktop (Power Query, star schema, DAX), Excel for Microsoft 365 (Power Query, dynamic array formulas, charts).
- **Deliverables**: 6 commented SQL scripts, 5 views, a 6-page Power BI report with 27 DAX measures, and a 10-sheet Excel workbook with 13 integrity checks. Power BI and Excel totals are reconciled with SQL.

Amounts are shown without a currency symbol: they are in the currency of the dataset, presumably US dollars.

## Workflow

```mermaid
flowchart LR
    DB[("AdventureWorksDW2025<br/>SQL Server")] --> EXP["SQL exploration<br/>scripts 01-04"]
    EXP -. decisions .-> VW["5 views<br/>script 05"]
    DB --> VW
    VW --> PBI["Power BI<br/>star schema, 27 DAX measures"]
    VW --> XLS["Excel<br/>budget, variances, forecast"]
```

## Repository contents

The whole project is available in two languages: `en/` holds the English version described below, `it/` the Italian one.

```
en/
  sql/
    01_exploration_and_annual_sales.sql      sales, products, cross-selling, seasonality
    02_geographic_analysis.sql               countries, macro-areas, currency, hemispheres
    03_customer_analysis.sql                 Pareto, new and returning customers, profile
    04_reseller_analysis.sql                 online channel compared with resellers
    05_views.sql                             5 views for Power BI and Excel, reconciliation queries
    06_checks_for_excel.sql                  supporting checks for the Excel workbook
  power-bi/
    Power_BI_Report.pbix                     report (6 pages)
    Power_BI_Report.pdf                      export for readers without Power BI
    adventureworks_theme.json                report theme
    data_dictionary.md                       tables, relationships, columns and measure formulas
  excel/
    Management_Control_AdventureWorks.xlsx   2013 management control (10 sheets)
  screenshots/
    power-bi/   excel/                       images of the report and the workbook
it/                                          Italian version, same structure
```

## 1. Data exploration in SQL

Each script is divided into sections: a question before every query and, below the result, comments split into **FACTS**, **HYPOTHESES** and **DECISIONS** for the views and the report. Hypotheses that turned out to be wrong stay in the file, together with the query that tested them.

Techniques used: multi-step CTEs, window functions (`SUM() OVER`, `LAG`, `ROW_NUMBER`, `NTILE`), conditional aggregation to put years or channels side by side, `EXISTS`, checks on rows lost in joins.

| Year | Orders | Revenue | Gross margin % | Average order value |
|---|---:|---:|---:|---:|
| 2011 | 2,216 | 7,075,526 | 40.2% | 3,193 |
| 2012 | 3,269 | 5,842,485 | 41.6% | 1,787 |
| 2013 | 21,289 | 16,351,550 | 41.4% | 768 |

**Key findings (online channel, 2011-2013)**

- **2012: more orders, less revenue.** Orders grew by 48% but revenue fell by 17%. Two high-end models, Road-150 and Mountain-100, which made up 96.8% of 2011 revenue, left the catalog and were replaced by a cheaper range: the average price of a bike dropped from 3,193 to 1,786.
- **2013: revenue almost tripled (+180%).** Accessories, clothing and Touring bikes were launched on December 28, 2012, and 89.9% of the customers from previous years came back to buy. Returning customers generated 64% of 2013 revenue, while revenue from new customers stayed between 5.8 and 7.1 million a year.
- **Bikes drive revenue, accessories drive volume.** Bikes: 96.6% of revenue with 26% of units. Accessories: 59% of units and 2.3% of revenue.
- **Cross-selling.** In 2013, 87.6% of the orders with a bike also included accessories, but the add-on was worth only 48 per order on average (2.9%). The most frequent pairing is the helmet.
- **Two types of customer.** Bike buyers and accessories-only buyers are separate groups: no customer has placed orders both with and without a bike. Bike buyers are 51% of customers and generate 98% of revenue. The Pareto pattern (the top 20% of customers make 66% of revenue) reflects this split more than a true 80/20 rule.
- **Geography.** The United States (32%) and Australia (31%) account for almost two thirds of revenue. Revenue per customer in Australia is twice that of the United States (2,549 against 1,240), and the higher share of bike buyers explains only part of the gap.
- **Online and resellers (script 04).** Resellers make 73% of total revenue but only 3.6% of gross profit (a margin of 0.6% against 41.1% online): bikes sold to resellers make a gross loss, offset by components. The report and the Excel workbook cover the online channel only; resellers remain a SQL analysis.

## 2. Views for the model (script 05)

Five views prepare the data row by row, with no aggregation: shares, changes and margin percentages are calculated in DAX.

| View | Contents | Rows |
|---|---|---:|
| `vw_Sales` | facts: one row per online order line, with revenue, cost and gross profit | 60,398 |
| `vw_Calendar` | one row per day (2010-2014), month names, full-year flag | 1,826 |
| `vw_Products` | the products sold online, with model, subcategory and category | 158 |
| `vw_Customers` | customer profile, customer type, first order date; no personal data | 18,484 |
| `vw_Territories` | group, country, region | 10 |

The script ends with four reconciliation queries (rows, keys, totals by year, customer type), later used to check Power BI and Excel.

## 3. Power BI report

- **Star schema**: the `Sales` table is linked to four dimensions through one-to-many, single-direction relationships; the date table is marked as such; keys and amount columns are hidden, because the visuals use measures only.
- **27 documented DAX measures**: core metrics (revenue, gross profit, orders, customers), year-over-year comparison (`SAMEPERIODLASTYEAR`, blank when the previous year is incomplete), shares of the total (`ALLSELECTED`), new and returning customers. Definitions and formulas are in the [data dictionary](en/power-bi/data_dictionary.md).
- **Pages**: Overview, Products, Monthly Trend, Geography, Customers, Data Notes, plus a hidden page of checks. Chart titles state the finding, for example "In 2012 orders grew by 48% but revenue fell by 17%".
- No Power BI? Read the [PDF version of the report](en/power-bi/Power_BI_Report.pdf).

Screenshots: [Overview](en/screenshots/power-bi/01_overview.png) · [Products](en/screenshots/power-bi/02_products.png) · [Monthly Trend](en/screenshots/power-bi/03_monthly_trend.png) · [Geography](en/screenshots/power-bi/04_geography.png) · [Customers](en/screenshots/power-bi/05_customers.png) · [Data Notes](en/screenshots/power-bi/06_data_notes.png)

## 4. Management control in Excel

The [Excel workbook](en/excel/Management_Control_AdventureWorks.xlsx) compares **2013** with a **budget**, breaks down the variances and measures how reliable a **forecast** made during the year is. It is independent of the Power BI report: same source, different questions.

- **Data**: Power Query joins three views and groups them by month and product (1,921 rows). Nothing is copied by hand.
- **2013 budget** built with stated rules and data up to 2012 only, because the database has no budget for the online channel.
- **Sheets**: ReadMe, Summary, PnL_Lines (profit and loss by product line, down to gross profit), Variances, Forecast, Budget, Assumptions (all the inputs, on a yellow background), Data, Checks, Exploration.
- **Formulas**: structured tables, named cells, `LET`, `XLOOKUP`, `SUMIFS`, dynamic arrays (`FILTER`, `UNIQUE`, `SORT`), waterfall chart; 3 reconciliations with SQL and 10 internal checks.

**Results**

- **Revenue above budget.** Revenue was 16.35 million against a budget of 12.71 (+28.7%). Touring, Accessories and Clothing, launched at the end of 2012, made up 17% of the budget but explain 72% of the variance.
- **Gross profit up, gross margin % down.** Gross profit exceeded the budget by 1.36 million (+25.1%), but gross margin was 41.4% against 42.5% (−1.2 points before rounding).

![Waterfall chart from budget gross profit to actual gross profit](en/screenshots/excel/02b_variances.png)

Volume added 2.35 million; mix took away 1.26, because the cheaper Road and Mountain models grew; price (+0.89) and cost (−0.62) come from three price list updates, with prices up 12% and costs up 13-18%. The lower margin percentage is mainly due to these costs and to the smaller share of Mountain bikes in revenue.

- **Full-year forecast.** With data up to June, the forecast predicts 15.42 million: an error of −5.7%, against −22.3% for the budget. With a November cut-off the error falls to −0.9%. The workbook calculates three scenarios (±10% on the volumes of the remaining months).

![Forecast and budget error by cut-off month](en/screenshots/excel/03c_forecast.png)

More screenshots: [Summary](en/screenshots/excel/01a_summary.png) · [Summary charts](en/screenshots/excel/01b_summary.png) · [Reading the results](en/screenshots/excel/01c_summary.png) · [Variances by product line](en/screenshots/excel/02a_variances.png) · [Forecast](en/screenshots/excel/03a_forecast.png) · [Forecast summary](en/screenshots/excel/03b_forecast.png) · [Checks](en/screenshots/excel/04_checks.png)

## Data notes and limitations

- Only the full years 2011-2013 are compared: 2010 (December 29-31) and 2014 (January 1-28) are excluded.
- Margin means gross margin (revenue − standard product cost): no operating costs, taxes or shipping.
- This is sample data, and it shows patterns that would be unusual in a real company: two models make 96.8% of 2011 revenue and then disappear; no customer has orders both with and without a bike; 1.35% of previous customers buy again in 2012 and 89.9% in 2013; margin percentages are almost constant within each subcategory; every order line has a quantity of 1; there is no weather-related seasonality between the two hemispheres. In a real setting, each of these points would be a question for the business.
- The budget in the Excel workbook is reconstructed: the variances show the method of analysis, not real performance.

## How to reproduce the project

1. Download `AdventureWorksDW2025.bak` from [Microsoft's sample databases page](https://github.com/Microsoft/sql-server-samples/releases/tag/adventureworks) and restore it in SQL Server ([instructions](https://learn.microsoft.com/en-us/sql/samples/adventureworks-install-configure)).
2. Run `en/sql/05_views.sql` to create the five views. Scripts 01-04 and 06 are exploratory.
3. The Power BI report and the Excel workbook are connected to the local instance `.\SQLDEV`: they open with the data already loaded, but to refresh them you need to point them to your own server.
   - Power BI: Home → Transform data → Data source settings → Change Source.
   - Excel: Data → Get Data → Data Source Settings → Change Source.

Excel may show a security warning about external data connections. You can ignore it: the data is already in the file.

## Skills

- **SQL**: exploring a data warehouse, quality checks on joins, CTEs and window functions, views for a star schema.
- **Power BI**: star schema modeling, DAX (time intelligence, `CALCULATE`, `ALLSELECTED`, `KEEPFILTERS`), reconciliation with the source, model documentation.
- **Excel and FP&A**: Power Query, budgeting, volume / mix / price / cost variance analysis, full-year forecast with scenarios, integrity checks.
- **Method**: separating facts from hypotheses, testing hypotheses on the data, understanding the limits of a dataset.

## Author

**Giuseppe Salonia**, bachelor's degree in business administration and master's degree in data science.
[LinkedIn](https://www.linkedin.com/in/giuseppe-salonia/)
