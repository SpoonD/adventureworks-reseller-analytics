-- ============================================================================
-- Builds the whole bronze layer in AW_Analytics from AdventureWorksDW2025.
-- Safe to run top to bottom any number of times: it drops and recreates the bronze ->
-- tables, recreates the procedures, then reloads everything.
--
-- Order inside this file:
--   1. audit.load_log     |  records every load (when, how many rows, success or failure)
--   2. bronze tables      |  same columns as the source plus _loaded_at (when the row was loaded)
--   3. load procedures    |  one per table, each logs, uses a transaction and re-throws errors
--   4. bronze.load_all    |  runs every load procedure
--   5. checks             |  log, row counts against the source, identity check

-- ============================================================================
USE AW_Analytics;
GO

-- ---------------------------------------------------------------------------
-- 1. Audit log: to see what goes wrong in case of errors and how long each load takes
-- ---------------------------------------------------------------------------
IF OBJECT_ID('audit.load_log') IS NULL
BEGIN
    CREATE TABLE audit.load_log (
        load_id        INT IDENTITY(1,1) PRIMARY KEY,
        procedure_name SYSNAME        NOT NULL,
        started_at     DATETIME2      NOT NULL,
        finished_at    DATETIME2      NULL,
        rows_loaded    INT            NULL,
        status         VARCHAR(50)    NOT NULL,
        error_message  NVARCHAR(4000) NULL
    );
END;
GO

-- ---------------------------------------------------------------------------
-- 2. Bronze tables: same source columns plus a load timestamp. Again, confidential columns left out on purpose.
-- DROP TABLE IF EXISTS first, because SELECT ... INTO fails if the table already exists.
-- The surrogate key of each table is written as key + 0. SELECT INTO does not copy the
-- IDENTITY property of a column that is part of an expression, so the procedures can insert
-- the source key values.
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS bronze.dim_date;
SELECT TOP 0
    DateKey + 0 AS DateKey, FullDateAlternateKey, DayNumberOfWeek, EnglishDayNameOfWeek, SpanishDayNameOfWeek,
    FrenchDayNameOfWeek, DayNumberOfMonth, DayNumberOfYear, WeekNumberOfYear, EnglishMonthName,
    SpanishMonthName, FrenchMonthName, MonthNumberOfYear, CalendarQuarter, CalendarYear, CalendarSemester,
    FiscalQuarter, FiscalYear, FiscalSemester, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_date
FROM AdventureWorksDW2025.dbo.DimDate;
GO

DROP TABLE IF EXISTS bronze.dim_geography;
SELECT TOP 0
    GeographyKey + 0 AS GeographyKey, City, StateProvinceCode, StateProvinceName, CountryRegionCode,
    EnglishCountryRegionName, SpanishCountryRegionName, FrenchCountryRegionName, PostalCode,
    SalesTerritoryKey, IpAddressLocator, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_geography
FROM AdventureWorksDW2025.dbo.DimGeography;
GO

DROP TABLE IF EXISTS bronze.dim_sales_territory;
SELECT TOP 0
    SalesTerritoryKey + 0 AS SalesTerritoryKey, SalesTerritoryAlternateKey, SalesTerritoryRegion,
    SalesTerritoryCountry, SalesTerritoryGroup, SalesTerritoryImage, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_sales_territory
FROM AdventureWorksDW2025.dbo.DimSalesTerritory;
GO

DROP TABLE IF EXISTS bronze.dim_reseller;
SELECT TOP 0
    ResellerKey + 0 AS ResellerKey, GeographyKey, ResellerAlternateKey, Phone, BusinessType, ResellerName,
    NumberEmployees, OrderFrequency, OrderMonth, FirstOrderYear, LastOrderYear, ProductLine, AddressLine1,
    AddressLine2, AnnualSales, BankName, MinPaymentType, MinPaymentAmount, AnnualRevenue, YearOpened,
    CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_reseller
FROM AdventureWorksDW2025.dbo.DimReseller;
GO

DROP TABLE IF EXISTS bronze.dim_product_category;
SELECT TOP 0
    ProductCategoryKey + 0 AS ProductCategoryKey, ProductCategoryAlternateKey, EnglishProductCategoryName,
    SpanishProductCategoryName, FrenchProductCategoryName, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_product_category
FROM AdventureWorksDW2025.dbo.DimProductCategory;
GO

DROP TABLE IF EXISTS bronze.dim_product_subcategory;
SELECT TOP 0
    ProductSubcategoryKey + 0 AS ProductSubcategoryKey, ProductSubcategoryAlternateKey,
    EnglishProductSubcategoryName, SpanishProductSubcategoryName, FrenchProductSubcategoryName,
    ProductCategoryKey, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_product_subcategory
FROM AdventureWorksDW2025.dbo.DimProductSubcategory;
GO

DROP TABLE IF EXISTS bronze.dim_product;
SELECT TOP 0
    ProductKey + 0 AS ProductKey, ProductAlternateKey, ProductSubcategoryKey, WeightUnitMeasureCode,
    SizeUnitMeasureCode, EnglishProductName, SpanishProductName, FrenchProductName, StandardCost,
    FinishedGoodsFlag, Color, SafetyStockLevel, ReorderPoint, ListPrice, Size, SizeRange, Weight,
    DaysToManufacture, ProductLine, DealerPrice, Class, Style, ModelName, LargePhoto, EnglishDescription,
    FrenchDescription, ChineseDescription, ArabicDescription, HebrewDescription, ThaiDescription,
    GermanDescription, JapaneseDescription, TurkishDescription, StartDate, EndDate, Status, CAST(NULL AS
    DATETIME2) AS _loaded_at
INTO bronze.dim_product
FROM AdventureWorksDW2025.dbo.DimProduct;
GO

DROP TABLE IF EXISTS bronze.dim_employee;
SELECT TOP 0
    EmployeeKey + 0 AS EmployeeKey, ParentEmployeeKey, EmployeeNationalIDAlternateKey, ParentEmployeeNationalIDAlternateKey,
     SalesTerritoryKey, FirstName, LastName, MiddleName,
    NameStyle, Title, HireDate, BirthDate, LoginID, EmailAddress, Phone, MaritalStatus,
    EmergencyContactName, EmergencyContactPhone, SalariedFlag, Gender, PayFrequency, BaseRate,
    VacationHours, SickLeaveHours, CurrentFlag, SalesPersonFlag, DepartmentName, StartDate, EndDate, Status, EmployeePhoto, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_employee
FROM AdventureWorksDW2025.dbo.DimEmployee;
GO

DROP TABLE IF EXISTS bronze.dim_promotion;
SELECT TOP 0
    PromotionKey + 0 AS PromotionKey, PromotionAlternateKey, EnglishPromotionName, SpanishPromotionName,
    FrenchPromotionName, DiscountPct, EnglishPromotionType, SpanishPromotionType, FrenchPromotionType,
    EnglishPromotionCategory, SpanishPromotionCategory, FrenchPromotionCategory, StartDate, EndDate, MinQty,
    MaxQty, CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.dim_promotion
FROM AdventureWorksDW2025.dbo.DimPromotion;
GO

DROP TABLE IF EXISTS bronze.fact_reseller_sales;
SELECT TOP 0
    ProductKey, OrderDateKey, DueDateKey, ShipDateKey, ResellerKey, EmployeeKey, PromotionKey, CurrencyKey,
    SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber, OrderQuantity, UnitPrice,
    ExtendedAmount, UnitPriceDiscountPct, DiscountAmount, ProductStandardCost, TotalProductCost, SalesAmount,
    TaxAmt, Freight, CarrierTrackingNumber, CustomerPONumber, OrderDate, DueDate, ShipDate, CAST(NULL AS
    DATETIME2) AS _loaded_at
INTO bronze.fact_reseller_sales
FROM AdventureWorksDW2025.dbo.FactResellerSales;
GO

DROP TABLE IF EXISTS bronze.fact_internet_sales;
SELECT TOP 0
    ProductKey, OrderDateKey, DueDateKey, ShipDateKey, CustomerKey, PromotionKey, CurrencyKey,
    SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber, OrderQuantity, UnitPrice,
    ExtendedAmount, UnitPriceDiscountPct, DiscountAmount, ProductStandardCost, TotalProductCost, SalesAmount,
    TaxAmt, Freight, CarrierTrackingNumber, CustomerPONumber, OrderDate, DueDate, ShipDate, CAST(NULL AS
    DATETIME2) AS _loaded_at
INTO bronze.fact_internet_sales
FROM AdventureWorksDW2025.dbo.FactInternetSales;
GO

DROP TABLE IF EXISTS bronze.fact_sales_quota;
SELECT TOP 0
    SalesQuotaKey + 0 AS SalesQuotaKey, EmployeeKey, DateKey, CalendarYear, CalendarQuarter, SalesAmountQuota,
    [Date], CAST(NULL AS DATETIME2) AS _loaded_at
INTO bronze.fact_sales_quota
FROM AdventureWorksDW2025.dbo.FactSalesQuota;
GO

-- ---------------------------------------------------------------------------
-- 3. Load procedures. Each one: logs a RUNNING row, reloads inside a transaction (a failure
-- leaves the table as it was), logs SUCCESS, or on error rolls back, logs the message and
-- re-throws. Running a procedure twice gives the same row count (idempotent).
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE bronze.load_dim_date
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_date', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_date;

        INSERT INTO bronze.dim_date (
            DateKey, FullDateAlternateKey, DayNumberOfWeek, EnglishDayNameOfWeek, SpanishDayNameOfWeek,
            FrenchDayNameOfWeek, DayNumberOfMonth, DayNumberOfYear, WeekNumberOfYear, EnglishMonthName,
            SpanishMonthName, FrenchMonthName, MonthNumberOfYear, CalendarQuarter, CalendarYear,
            CalendarSemester, FiscalQuarter, FiscalYear, FiscalSemester, _loaded_at
        )
        SELECT
            DateKey, FullDateAlternateKey, DayNumberOfWeek, EnglishDayNameOfWeek, SpanishDayNameOfWeek,
            FrenchDayNameOfWeek, DayNumberOfMonth, DayNumberOfYear, WeekNumberOfYear, EnglishMonthName,
            SpanishMonthName, FrenchMonthName, MonthNumberOfYear, CalendarQuarter, CalendarYear,
            CalendarSemester, FiscalQuarter, FiscalYear, FiscalSemester, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimDate;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_geography
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_geography', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_geography;

        INSERT INTO bronze.dim_geography (
            GeographyKey, City, StateProvinceCode, StateProvinceName, CountryRegionCode,
            EnglishCountryRegionName, SpanishCountryRegionName, FrenchCountryRegionName, PostalCode,
            SalesTerritoryKey, IpAddressLocator, _loaded_at
        )
        SELECT
            GeographyKey, City, StateProvinceCode, StateProvinceName, CountryRegionCode,
            EnglishCountryRegionName, SpanishCountryRegionName, FrenchCountryRegionName, PostalCode,
            SalesTerritoryKey, IpAddressLocator, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimGeography;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_sales_territory
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_sales_territory', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_sales_territory;

        INSERT INTO bronze.dim_sales_territory (
            SalesTerritoryKey, SalesTerritoryAlternateKey, SalesTerritoryRegion, SalesTerritoryCountry,
            SalesTerritoryGroup, SalesTerritoryImage, _loaded_at
        )
        SELECT
            SalesTerritoryKey, SalesTerritoryAlternateKey, SalesTerritoryRegion, SalesTerritoryCountry,
            SalesTerritoryGroup, SalesTerritoryImage, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimSalesTerritory;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_reseller
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_reseller', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_reseller;

        INSERT INTO bronze.dim_reseller (
            ResellerKey, GeographyKey, ResellerAlternateKey, Phone, BusinessType, ResellerName,
            NumberEmployees, OrderFrequency, OrderMonth, FirstOrderYear, LastOrderYear, ProductLine,
            AddressLine1, AddressLine2, AnnualSales, BankName, MinPaymentType, MinPaymentAmount,
            AnnualRevenue, YearOpened, _loaded_at
        )
        SELECT
            ResellerKey, GeographyKey, ResellerAlternateKey, Phone, BusinessType, ResellerName,
            NumberEmployees, OrderFrequency, OrderMonth, FirstOrderYear, LastOrderYear, ProductLine,
            AddressLine1, AddressLine2, AnnualSales, BankName, MinPaymentType, MinPaymentAmount,
            AnnualRevenue, YearOpened, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimReseller;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_product_category
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_product_category', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_product_category;

        INSERT INTO bronze.dim_product_category (
            ProductCategoryKey, ProductCategoryAlternateKey, EnglishProductCategoryName,
            SpanishProductCategoryName, FrenchProductCategoryName, _loaded_at
        )
        SELECT
            ProductCategoryKey, ProductCategoryAlternateKey, EnglishProductCategoryName,
            SpanishProductCategoryName, FrenchProductCategoryName, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimProductCategory;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_product_subcategory
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_product_subcategory', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_product_subcategory;

        INSERT INTO bronze.dim_product_subcategory (
            ProductSubcategoryKey, ProductSubcategoryAlternateKey, EnglishProductSubcategoryName,
            SpanishProductSubcategoryName, FrenchProductSubcategoryName, ProductCategoryKey, _loaded_at
        )
        SELECT
            ProductSubcategoryKey, ProductSubcategoryAlternateKey, EnglishProductSubcategoryName,
            SpanishProductSubcategoryName, FrenchProductSubcategoryName, ProductCategoryKey, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimProductSubcategory;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_product
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_product', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_product;

        INSERT INTO bronze.dim_product (
            ProductKey, ProductAlternateKey, ProductSubcategoryKey, WeightUnitMeasureCode,
            SizeUnitMeasureCode, EnglishProductName, SpanishProductName, FrenchProductName, StandardCost,
            FinishedGoodsFlag, Color, SafetyStockLevel, ReorderPoint, ListPrice, Size, SizeRange, Weight,
            DaysToManufacture, ProductLine, DealerPrice, Class, Style, ModelName, LargePhoto, EnglishDescription,
            FrenchDescription, ChineseDescription, ArabicDescription, HebrewDescription, ThaiDescription,
            GermanDescription, JapaneseDescription, TurkishDescription, StartDate, EndDate, Status, _loaded_at
        )
        SELECT
            ProductKey, ProductAlternateKey, ProductSubcategoryKey, WeightUnitMeasureCode,
            SizeUnitMeasureCode, EnglishProductName, SpanishProductName, FrenchProductName, StandardCost,
            FinishedGoodsFlag, Color, SafetyStockLevel, ReorderPoint, ListPrice, Size, SizeRange, Weight,
            DaysToManufacture, ProductLine, DealerPrice, Class, Style, ModelName, LargePhoto, EnglishDescription,
            FrenchDescription, ChineseDescription, ArabicDescription, HebrewDescription, ThaiDescription,
            GermanDescription, JapaneseDescription, TurkishDescription, StartDate, EndDate, Status,
            SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimProduct;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_employee
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_employee', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_employee;

        INSERT INTO bronze.dim_employee (
            EmployeeKey, ParentEmployeeKey, EmployeeNationalIDAlternateKey, ParentEmployeeNationalIDAlternateKey,
             SalesTerritoryKey, FirstName, LastName, MiddleName, NameStyle,
            Title, HireDate, BirthDate, LoginID, EmailAddress, Phone, MaritalStatus,
            EmergencyContactName, EmergencyContactPhone, SalariedFlag, Gender, PayFrequency, BaseRate,
            VacationHours, SickLeaveHours, CurrentFlag, SalesPersonFlag, DepartmentName, StartDate, EndDate, Status, EmployeePhoto, _loaded_at
        )
        SELECT
            EmployeeKey, ParentEmployeeKey, EmployeeNationalIDAlternateKey, ParentEmployeeNationalIDAlternateKey,
             SalesTerritoryKey, FirstName, LastName, MiddleName, NameStyle,
            Title, HireDate, BirthDate, LoginID, EmailAddress, Phone, MaritalStatus,
            EmergencyContactName, EmergencyContactPhone, SalariedFlag, Gender, PayFrequency, BaseRate,
            VacationHours, SickLeaveHours, CurrentFlag, SalesPersonFlag, DepartmentName, StartDate, EndDate, Status, EmployeePhoto,
            SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimEmployee;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_dim_promotion
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_dim_promotion', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.dim_promotion;

        INSERT INTO bronze.dim_promotion (
            PromotionKey, PromotionAlternateKey, EnglishPromotionName, SpanishPromotionName,
            FrenchPromotionName, DiscountPct, EnglishPromotionType, SpanishPromotionType, FrenchPromotionType,
            EnglishPromotionCategory, SpanishPromotionCategory, FrenchPromotionCategory, StartDate, EndDate,
            MinQty, MaxQty, _loaded_at
        )
        SELECT
            PromotionKey, PromotionAlternateKey, EnglishPromotionName, SpanishPromotionName,
            FrenchPromotionName, DiscountPct, EnglishPromotionType, SpanishPromotionType, FrenchPromotionType,
            EnglishPromotionCategory, SpanishPromotionCategory, FrenchPromotionCategory, StartDate, EndDate,
            MinQty, MaxQty, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.DimPromotion;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_fact_reseller_sales
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_fact_reseller_sales', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.fact_reseller_sales;

        INSERT INTO bronze.fact_reseller_sales (
            ProductKey, OrderDateKey, DueDateKey, ShipDateKey, ResellerKey, EmployeeKey, PromotionKey,
            CurrencyKey, SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber,
            OrderQuantity, UnitPrice, ExtendedAmount, UnitPriceDiscountPct, DiscountAmount,
            ProductStandardCost, TotalProductCost, SalesAmount, TaxAmt, Freight, CarrierTrackingNumber,
            CustomerPONumber, OrderDate, DueDate, ShipDate, _loaded_at
        )
        SELECT
            ProductKey, OrderDateKey, DueDateKey, ShipDateKey, ResellerKey, EmployeeKey, PromotionKey,
            CurrencyKey, SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber,
            OrderQuantity, UnitPrice, ExtendedAmount, UnitPriceDiscountPct, DiscountAmount,
            ProductStandardCost, TotalProductCost, SalesAmount, TaxAmt, Freight, CarrierTrackingNumber,
            CustomerPONumber, OrderDate, DueDate, ShipDate, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.FactResellerSales;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_fact_internet_sales
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_fact_internet_sales', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.fact_internet_sales;

        INSERT INTO bronze.fact_internet_sales (
            ProductKey, OrderDateKey, DueDateKey, ShipDateKey, CustomerKey, PromotionKey, CurrencyKey,
            SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber, OrderQuantity,
            UnitPrice, ExtendedAmount, UnitPriceDiscountPct, DiscountAmount, ProductStandardCost,
            TotalProductCost, SalesAmount, TaxAmt, Freight, CarrierTrackingNumber, CustomerPONumber,
            OrderDate, DueDate, ShipDate, _loaded_at
        )
        SELECT
            ProductKey, OrderDateKey, DueDateKey, ShipDateKey, CustomerKey, PromotionKey, CurrencyKey,
            SalesTerritoryKey, SalesOrderNumber, SalesOrderLineNumber, RevisionNumber, OrderQuantity,
            UnitPrice, ExtendedAmount, UnitPriceDiscountPct, DiscountAmount, ProductStandardCost,
            TotalProductCost, SalesAmount, TaxAmt, Freight, CarrierTrackingNumber, CustomerPONumber,
            OrderDate, DueDate, ShipDate, SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.FactInternetSales;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_fact_sales_quota
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('bronze.load_fact_sales_quota', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE bronze.fact_sales_quota;

        INSERT INTO bronze.fact_sales_quota (
            SalesQuotaKey, EmployeeKey, DateKey, CalendarYear, CalendarQuarter, SalesAmountQuota, [Date],
            _loaded_at
        )
        SELECT
            SalesQuotaKey, EmployeeKey, DateKey, CalendarYear, CalendarQuarter, SalesAmountQuota, [Date],
            SYSDATETIME()
        FROM AdventureWorksDW2025.dbo.FactSalesQuota;

        SET @rows = @@ROWCOUNT;
        COMMIT TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), rows_loaded = @rows, status = 'SUCCESS'
        WHERE load_id = @log_id;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;

        UPDATE audit.load_log
        SET finished_at = SYSDATETIME(), status = 'FAILED', error_message = ERROR_MESSAGE()
        WHERE load_id = @log_id;

        THROW;
    END CATCH
END;
GO

CREATE OR ALTER PROCEDURE bronze.load_all
AS
BEGIN
    SET NOCOUNT ON;
    EXEC bronze.load_dim_date;
    EXEC bronze.load_dim_geography;
    EXEC bronze.load_dim_sales_territory;
    EXEC bronze.load_dim_reseller;
    EXEC bronze.load_dim_product_category;
    EXEC bronze.load_dim_product_subcategory;
    EXEC bronze.load_dim_product;
    EXEC bronze.load_dim_employee;
    EXEC bronze.load_dim_promotion;
    EXEC bronze.load_fact_reseller_sales;
    EXEC bronze.load_fact_internet_sales;
    EXEC bronze.load_fact_sales_quota;
END;
GO
-- ---------------------------------------------------------------------------
-- 5. Run everything, then check the results
-- ---------------------------------------------------------------------------
EXEC bronze.load_all;
GO

-- Every load should say SUCCESS
SELECT TOP 20 * FROM audit.load_log ORDER BY load_id DESC;

-- bronze_rows must equal source_rows for every table
SELECT 'dim_date' AS table_name, (SELECT COUNT(*) FROM bronze.dim_date) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimDate) AS source_rows
UNION ALL
SELECT 'dim_geography' AS table_name, (SELECT COUNT(*) FROM bronze.dim_geography) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimGeography) AS source_rows
UNION ALL
SELECT 'dim_sales_territory' AS table_name, (SELECT COUNT(*) FROM bronze.dim_sales_territory) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimSalesTerritory) AS source_rows
UNION ALL
SELECT 'dim_reseller' AS table_name, (SELECT COUNT(*) FROM bronze.dim_reseller) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimReseller) AS source_rows
UNION ALL
SELECT 'dim_product_category' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product_category) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimProductCategory) AS source_rows
UNION ALL
SELECT 'dim_product_subcategory' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product_subcategory) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimProductSubcategory) AS source_rows
UNION ALL
SELECT 'dim_product' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimProduct) AS source_rows
UNION ALL
SELECT 'dim_employee' AS table_name, (SELECT COUNT(*) FROM bronze.dim_employee) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimEmployee) AS source_rows
UNION ALL
SELECT 'dim_promotion' AS table_name, (SELECT COUNT(*) FROM bronze.dim_promotion) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.DimPromotion) AS source_rows
UNION ALL
SELECT 'fact_reseller_sales' AS table_name, (SELECT COUNT(*) FROM bronze.fact_reseller_sales) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.FactResellerSales) AS source_rows
UNION ALL
SELECT 'fact_internet_sales' AS table_name, (SELECT COUNT(*) FROM bronze.fact_internet_sales) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.FactInternetSales) AS source_rows
UNION ALL
SELECT 'fact_sales_quota' AS table_name, (SELECT COUNT(*) FROM bronze.fact_sales_quota) AS bronze_rows, (SELECT COUNT(*) FROM AdventureWorksDW2025.dbo.FactSalesQuota) AS source_rows;

-- Expect no rows here: a bronze table that kept an IDENTITY column would break the loads
SELECT OBJECT_NAME(object_id) AS table_name, name AS column_name
FROM sys.columns
WHERE is_identity = 1 AND OBJECT_SCHEMA_NAME(object_id) = 'bronze';

-- Expect 13 (12 load procedures + load_all)
SELECT COUNT(*) AS bronze_procedures FROM sys.procedures WHERE schema_id = SCHEMA_ID('bronze');