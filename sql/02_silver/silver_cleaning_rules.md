Cleaning Rules:

- if tables are not in snake_case, change them to snake_case.
- fixing data types
- dropping columns/fields that i do not need and should not be using (sensitive data)


Table Specific:
-------Dim Date:
- dropped spanish/french columns because I will not be using them.

-------Dim Geography: 
- dropped English, Spanish, French country names because they're not needed and IP it's a PII column.

--------Dim Sales Territory:
- dropped SalesTerritoryImage, not a readable value, also unneeded.

-------Dim Product Category:
- dropping spanish and french names

-------Dim Product Subcategory:
- dropping spanish and french names

-------Dim Product:
- keeps history with StartDate, EndDate, and Status. If EndDate is null then status is current, if enddate is not null, status becomes "inactive"
- dropping spanish french and other language columns

-------Dim Employee:
- removing sensitive PII / employee information
- remove employee photo

-------Dim Promotion
-  remove french and spanish descriptions


-------FactResellerSales:
- NULL values here mean -> there was no order or sale


-------Other:
- is_current is used for slowly changing dimensions. If a product is no longer current, it should have an end date.
- trimmed values to eliminate blank spaces or trailing blanks, easier for gold table to read





