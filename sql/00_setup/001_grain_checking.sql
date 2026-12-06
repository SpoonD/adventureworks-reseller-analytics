-- Duplicates on the supposed grain (expect zero rows)
SELECT SalesOrderNumber, SalesOrderLineNumber, COUNT(*) AS n

FROM AdventureWorksDW2025.dbo.FactResellerSales
GROUP BY SalesOrderNumber, SalesOrderLineNumber
HAVING COUNT(*) > 1;
-- zero rows returned as expected

-- Sales whose reseller is missing from the dimension table (expect zero rows)
SELECT COUNT(*) as orphan_rows
FROM AdventureWorksDW2025.dbo.FactResellerSales f 
LEFT JOIN AdventureWorksDW2025.dbo.DimReseller r ON r.ResellerKey = f.ResellerKey
WHERE r.ResellerKey IS NULL;
-- zero rows returned as expected

-- checking for more than 1 currency, do not want to sum across different currencies
SELECT CurrencyKey, COUNT(*) as lines, SUM(SalesAmount) as sales

FROM AdventureWorksDW2025.dbo.FactResellerSales
GROUP BY CurrencyKey;

SELECT COUNT(OrderDateKey) as rows

FROM AdventureWorksDW2025.dbo.FactResellerSales
