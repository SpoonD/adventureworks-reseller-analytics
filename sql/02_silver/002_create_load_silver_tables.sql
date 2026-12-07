-- ============================================================================
-- Builds the silver layer in AW_Analytics from the bronze tables (not from the source database).
-- Run bronze_layer_complete.sql first, so the bronze tables are loaded.
-- Safe to run top to bottom as many times as you like: it drops and recreates the silver
-- tables, recreates the procedures, then reloads everything.
--
-- Order inside this file:
--   1. audit.load_log      records every load (already exists if bronze was built)
--   2. silver tables       typed, with primary keys and NOT NULL where the business needs it
--   3. load procedures     one per table: clean, rename, log, check row counts against bronze
--   4. silver.load_all     runs every load procedure
--   5. checks              log, row counts against bronze, columns stricter than the source
--
-- Silver rules used everywhere:
--   * Text is trimmed, and blank text becomes NULL (NOT NULL text columns are only trimmed).
--   * Spanish/French columns, images and personal data are left out.
--   * Each table gets _bronze_loaded_at (when bronze loaded the row) and _silver_loaded_at.
--   * Primary keys enforce the grain: a duplicate makes the load fail instead of passing through.
--   * Each load compares its row count to bronze, and rolls back if they differ.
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
-- 2. Silver tables
-- ---------------------------------------------------------------------------
DROP TABLE IF EXISTS silver.dim_date; -- dropped Spanish and French day and month names: not needed.
CREATE TABLE silver.dim_date (
    date_key                 INT NOT NULL,
    full_date_alternate_key  DATE NOT NULL,
    day_number_of_week       INT NOT NULL,
    english_day_name_of_week NVARCHAR(20) NOT NULL,
    day_number_of_month      INT NOT NULL,
    day_number_of_year       INT NOT NULL,
    week_number_of_year      INT NOT NULL,
    english_month_name       NVARCHAR(20) NOT NULL,
    month_number_of_year     INT NOT NULL,
    calendar_quarter         INT NOT NULL,
    calendar_year            INT NOT NULL,
    calendar_semester        INT NOT NULL,
    fiscal_quarter           INT NOT NULL,
    fiscal_year              INT NOT NULL,
    fiscal_semester          INT NOT NULL,
    _bronze_loaded_at        DATETIME2 NOT NULL,
    _silver_loaded_at        DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_date PRIMARY KEY (date_key)
);
GO

DROP TABLE IF EXISTS silver.dim_geography; -- dropped English, Spanish, French country names because they're not needed and IP it's a PII column.
CREATE TABLE silver.dim_geography (
    geography_key       INT NOT NULL,
    city                NVARCHAR(100) NULL,
    state_province_code NVARCHAR(10) NULL,
    state_province_name NVARCHAR(100) NULL,
    country_region_code NVARCHAR(10) NULL,
    country_region_name NVARCHAR(100) NULL,
    postal_code         NVARCHAR(20) NULL,
    sales_territory_key INT NULL,
    _bronze_loaded_at   DATETIME2 NOT NULL,
    _silver_loaded_at   DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_geography PRIMARY KEY (geography_key)
);
GO

DROP TABLE IF EXISTS silver.dim_sales_territory; -- dropped the image column: not needed.
CREATE TABLE silver.dim_sales_territory (
    sales_territory_key           INT NOT NULL,
    sales_territory_alternate_key INT NOT NULL,
    sales_territory_region        NVARCHAR(50) NOT NULL,
    sales_territory_country       NVARCHAR(50) NOT NULL,
    sales_territory_group         NVARCHAR(50) NULL,
    _bronze_loaded_at             DATETIME2 NOT NULL,
    _silver_loaded_at             DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_sales_territory PRIMARY KEY (sales_territory_key)
);
GO

DROP TABLE IF EXISTS silver.dim_reseller;
CREATE TABLE silver.dim_reseller (
    reseller_key           INT NOT NULL,
    geography_key          INT NULL,
    reseller_alternate_key NVARCHAR(15) NOT NULL,
    phone                  NVARCHAR(25) NULL,
    business_type          NVARCHAR(50) NOT NULL,
    reseller_name          NVARCHAR(100) NOT NULL,
    number_employees       INT NULL,
    order_frequency        NVARCHAR(50) NULL,
    order_month            TINYINT NULL,
    first_order_year       INT NULL,
    last_order_year        INT NULL,
    product_line           NVARCHAR(50) NULL,
    address_line1          NVARCHAR(100) NULL,
    address_line2          NVARCHAR(100) NULL,
    annual_sales           MONEY NULL,
    bank_name              NVARCHAR(50) NULL,
    min_payment_type       TINYINT NULL,
    min_payment_amount     MONEY NULL,
    annual_revenue         MONEY NULL,
    year_opened            INT NULL,
    _bronze_loaded_at      DATETIME2 NOT NULL,
    _silver_loaded_at      DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_reseller PRIMARY KEY (reseller_key)
);
GO

DROP TABLE IF EXISTS silver.dim_product_category; -- dropped Spanish and French names.
CREATE TABLE silver.dim_product_category (
    product_category_key           INT NOT NULL,
    product_category_alternate_key INT NULL,
    english_product_category_name  NVARCHAR(50) NOT NULL,
    _bronze_loaded_at              DATETIME2 NOT NULL,
    _silver_loaded_at              DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_product_category PRIMARY KEY (product_category_key)
);
GO

DROP TABLE IF EXISTS silver.dim_product_subcategory; -- dropped Spanish and French names.
CREATE TABLE silver.dim_product_subcategory (
    product_subcategory_key           INT NOT NULL,
    product_subcategory_alternate_key INT NULL,
    english_product_subcategory_name  NVARCHAR(50) NOT NULL,
    product_category_key              INT NULL,
    _bronze_loaded_at                 DATETIME2 NOT NULL,
    _silver_loaded_at                 DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_product_subcategory PRIMARY KEY (product_subcategory_key)
);
GO

DROP TABLE IF EXISTS silver.dim_product; -- dropped Spanish and French names, all non-English descriptions and the photo. is_current is derived: EndDate is NULL on the current version of a product.
CREATE TABLE silver.dim_product (
    product_key              INT NOT NULL,
    product_alternate_key    NVARCHAR(25) NULL,
    product_subcategory_key  INT NULL,
    weight_unit_measure_code NVARCHAR(3) NULL,
    size_unit_measure_code   NVARCHAR(3) NULL,
    english_product_name     NVARCHAR(50) NOT NULL,
    standard_cost            MONEY NULL,
    finished_goods_flag      BIT NOT NULL,
    color                    NVARCHAR(15) NOT NULL,
    safety_stock_level       SMALLINT NULL,
    reorder_point            SMALLINT NULL,
    list_price               MONEY NULL,
    size                     NVARCHAR(50) NULL,
    size_range               NVARCHAR(50) NULL,
    weight                   DECIMAL(8, 2) NULL,
    days_to_manufacture      INT NULL,
    product_line             NVARCHAR(2) NULL,
    dealer_price             MONEY NULL,
    class                    NVARCHAR(2) NULL,
    style                    NVARCHAR(2) NULL,
    model_name               NVARCHAR(50) NULL,
    start_date               DATE NOT NULL,
    end_date                 DATE NULL,
    status                   NVARCHAR(20) NULL,
    is_current               BIT NOT NULL,
    _bronze_loaded_at        DATETIME2 NOT NULL,
    _silver_loaded_at        DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_product PRIMARY KEY (product_key)
);
GO

DROP TABLE IF EXISTS silver.dim_employee; -- left out email, phone, birth date, pay and other personal columns (project rule). end_date and status stay nullable: they are empty for current employees.
CREATE TABLE silver.dim_employee (
    employee_key        INT NOT NULL,
    parent_employee_key INT NULL,
    sales_territory_key INT NULL,
    first_name          NVARCHAR(50) NOT NULL,
    last_name           NVARCHAR(50) NOT NULL,
    middle_name         NVARCHAR(50) NULL,
    name_style          BIT NOT NULL,
    title               NVARCHAR(50) NULL,
    hire_date           DATE NOT NULL,
    current_flag        BIT NOT NULL,
    sales_person_flag   BIT NOT NULL,
    department_name     NVARCHAR(50) NOT NULL,
    start_date          DATE NOT NULL,
    end_date            DATE NULL,
    status              NVARCHAR(20) NULL,
    _bronze_loaded_at   DATETIME2 NOT NULL,
    _silver_loaded_at   DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_employee PRIMARY KEY (employee_key)
);
GO

DROP TABLE IF EXISTS silver.dim_promotion; -- dropped Spanish and French names, types and categories.
CREATE TABLE silver.dim_promotion (
    promotion_key              INT NOT NULL,
    promotion_alternate_key    INT NULL,
    english_promotion_name     NVARCHAR(50) NULL,
    discount_pct               DECIMAL(5, 2) NULL,
    english_promotion_type     NVARCHAR(50) NULL,
    english_promotion_category NVARCHAR(50) NULL,
    start_date                 DATETIME2 NOT NULL,
    end_date                   DATETIME2 NULL,
    min_qty                    INT NULL,
    max_qty                    INT NULL,
    _bronze_loaded_at          DATETIME2 NOT NULL,
    _silver_loaded_at          DATETIME2 NOT NULL,
    CONSTRAINT pk_dim_promotion PRIMARY KEY (promotion_key)
);
GO

DROP TABLE IF EXISTS silver.fact_reseller_sales; -- the grain is one row per order LINE, so the primary key is order number plus line number.
CREATE TABLE silver.fact_reseller_sales (
    product_key             INT NOT NULL,
    order_date_key          INT NOT NULL,
    due_date_key            INT NOT NULL,
    ship_date_key           INT NOT NULL,
    reseller_key            INT NOT NULL,
    employee_key            INT NOT NULL,
    promotion_key           INT NOT NULL,
    currency_key            INT NOT NULL,
    sales_territory_key     INT NOT NULL,
    sales_order_number      NVARCHAR(20) NOT NULL,
    sales_order_line_number TINYINT NOT NULL,
    revision_number         TINYINT NULL,
    order_quantity          SMALLINT NULL,
    unit_price              MONEY NULL,
    extended_amount         MONEY NULL,
    unit_price_discount_pct DECIMAL(5, 2) NULL,
    discount_amount         MONEY NULL,
    product_standard_cost   MONEY NULL,
    total_product_cost      MONEY NULL,
    sales_amount            MONEY NULL,
    tax_amt                 MONEY NULL,
    freight                 MONEY NULL,
    carrier_tracking_number NVARCHAR(25) NULL,
    customer_po_number      NVARCHAR(25) NULL,
    order_date              DATETIME2 NOT NULL,
    due_date                DATETIME2 NOT NULL,
    ship_date               DATETIME2 NOT NULL,
    _bronze_loaded_at       DATETIME2 NOT NULL,
    _silver_loaded_at       DATETIME2 NOT NULL,
    CONSTRAINT pk_fact_reseller_sales PRIMARY KEY (sales_order_number, sales_order_line_number)
);
GO

DROP TABLE IF EXISTS silver.fact_internet_sales; -- the grain is one row per order LINE, so the primary key is order number plus line number.
CREATE TABLE silver.fact_internet_sales (
    product_key             INT NOT NULL,
    order_date_key          INT NOT NULL,
    due_date_key            INT NOT NULL,
    ship_date_key           INT NOT NULL,
    customer_key            INT NOT NULL,
    promotion_key           INT NOT NULL,
    currency_key            INT NOT NULL,
    sales_territory_key     INT NOT NULL,
    sales_order_number      NVARCHAR(20) NOT NULL,
    sales_order_line_number TINYINT NOT NULL,
    revision_number         TINYINT NOT NULL,
    order_quantity          SMALLINT NOT NULL,
    unit_price              MONEY NOT NULL,
    extended_amount         MONEY NOT NULL,
    unit_price_discount_pct DECIMAL(5, 2) NOT NULL,
    discount_amount         MONEY NOT NULL,
    product_standard_cost   MONEY NOT NULL,
    total_product_cost      MONEY NOT NULL,
    sales_amount            MONEY NOT NULL,
    tax_amt                 MONEY NOT NULL,
    freight                 MONEY NOT NULL,
    carrier_tracking_number NVARCHAR(25) NULL,
    customer_po_number      NVARCHAR(25) NULL,
    order_date              DATETIME2 NOT NULL,
    due_date                DATETIME2 NOT NULL,
    ship_date               DATETIME2 NOT NULL,
    _bronze_loaded_at       DATETIME2 NOT NULL,
    _silver_loaded_at       DATETIME2 NOT NULL,
    CONSTRAINT pk_fact_internet_sales PRIMARY KEY (sales_order_number, sales_order_line_number)
);
GO

DROP TABLE IF EXISTS silver.fact_sales_quota;
CREATE TABLE silver.fact_sales_quota (
    sales_quota_key    INT NOT NULL,
    employee_key       INT NOT NULL,
    date_key           INT NOT NULL,
    calendar_year      INT NOT NULL,
    calendar_quarter   INT NOT NULL,
    sales_amount_quota MONEY NOT NULL,
    [date]             DATETIME2 NOT NULL,
    _bronze_loaded_at  DATETIME2 NOT NULL,
    _silver_loaded_at  DATETIME2 NOT NULL,
    CONSTRAINT pk_fact_sales_quota PRIMARY KEY (sales_quota_key)
);
GO


-- ---------------------------------------------------------------------------
-- 3. Load procedures. Each one: logs a RUNNING row, reloads inside a transaction (a failure
-- leaves the table as it was), checks the row count against bronze, logs SUCCESS, or on error
-- rolls back, logs the message and re-throws. Every procedure ends with GO because
-- CREATE PROCEDURE runs to the end of its batch.
-- ---------------------------------------------------------------------------
CREATE OR ALTER PROCEDURE silver.load_dim_date
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_date', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_date;

        INSERT INTO silver.dim_date (
            date_key,
            full_date_alternate_key,
            day_number_of_week,
            english_day_name_of_week,
            day_number_of_month,
            day_number_of_year,
            week_number_of_year,
            english_month_name,
            month_number_of_year,
            calendar_quarter,
            calendar_year,
            calendar_semester,
            fiscal_quarter,
            fiscal_year,
            fiscal_semester,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            DateKey,
            FullDateAlternateKey,
            DayNumberOfWeek,
            TRIM(EnglishDayNameOfWeek),
            DayNumberOfMonth,
            DayNumberOfYear,
            WeekNumberOfYear,
            TRIM(EnglishMonthName),
            MonthNumberOfYear,
            CalendarQuarter,
            CalendarYear,
            CalendarSemester,
            FiscalQuarter,
            FiscalYear,
            FiscalSemester,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_date;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_date;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_date row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_geography
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_geography', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_geography;

        INSERT INTO silver.dim_geography (
            geography_key,
            city,
            state_province_code,
            state_province_name,
            country_region_code,
            country_region_name,
            postal_code,
            sales_territory_key,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            GeographyKey,
            NULLIF(TRIM(City), ''),
            NULLIF(TRIM(StateProvinceCode), ''),
            NULLIF(TRIM(StateProvinceName), ''),
            NULLIF(TRIM(CountryRegionCode), ''),
            NULLIF(TRIM(EnglishCountryRegionName), ''),
            NULLIF(TRIM(PostalCode), ''),
            SalesTerritoryKey,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_geography;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_geography;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_geography row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_sales_territory
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_sales_territory', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_sales_territory;

        INSERT INTO silver.dim_sales_territory (
            sales_territory_key,
            sales_territory_alternate_key,
            sales_territory_region,
            sales_territory_country,
            sales_territory_group,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            SalesTerritoryKey,
            SalesTerritoryAlternateKey,
            TRIM(SalesTerritoryRegion),
            TRIM(SalesTerritoryCountry),
            NULLIF(TRIM(SalesTerritoryGroup), ''),
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_sales_territory;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_sales_territory;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_sales_territory row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_reseller
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_reseller', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_reseller;

        INSERT INTO silver.dim_reseller (
            reseller_key,
            geography_key,
            reseller_alternate_key,
            phone,
            business_type,
            reseller_name,
            number_employees,
            order_frequency,
            order_month,
            first_order_year,
            last_order_year,
            product_line,
            address_line1,
            address_line2,
            annual_sales,
            bank_name,
            min_payment_type,
            min_payment_amount,
            annual_revenue,
            year_opened,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ResellerKey,
            GeographyKey,
            TRIM(ResellerAlternateKey),
            NULLIF(TRIM(Phone), ''),
            TRIM(BusinessType),
            TRIM(ResellerName),
            NumberEmployees,
            NULLIF(TRIM(OrderFrequency), ''),
            OrderMonth,
            FirstOrderYear,
            LastOrderYear,
            NULLIF(TRIM(ProductLine), ''),
            NULLIF(TRIM(AddressLine1), ''),
            NULLIF(TRIM(AddressLine2), ''),
            AnnualSales,
            NULLIF(TRIM(BankName), ''),
            MinPaymentType,
            MinPaymentAmount,
            AnnualRevenue,
            YearOpened,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_reseller;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_reseller;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_reseller row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_product_category
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_product_category', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_product_category;

        INSERT INTO silver.dim_product_category (
            product_category_key,
            product_category_alternate_key,
            english_product_category_name,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ProductCategoryKey,
            ProductCategoryAlternateKey,
            TRIM(EnglishProductCategoryName),
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_product_category;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_product_category;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_product_category row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_product_subcategory
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_product_subcategory', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_product_subcategory;

        INSERT INTO silver.dim_product_subcategory (
            product_subcategory_key,
            product_subcategory_alternate_key,
            english_product_subcategory_name,
            product_category_key,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ProductSubcategoryKey,
            ProductSubcategoryAlternateKey,
            TRIM(EnglishProductSubcategoryName),
            ProductCategoryKey,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_product_subcategory;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_product_subcategory;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_product_subcategory row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_product
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_product', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_product;

        INSERT INTO silver.dim_product (
            product_key,
            product_alternate_key,
            product_subcategory_key,
            weight_unit_measure_code,
            size_unit_measure_code,
            english_product_name,
            standard_cost,
            finished_goods_flag,
            color,
            safety_stock_level,
            reorder_point,
            list_price,
            size,
            size_range,
            weight,
            days_to_manufacture,
            product_line,
            dealer_price,
            class,
            style,
            model_name,
            start_date,
            end_date,
            status,
            is_current,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ProductKey,
            NULLIF(TRIM(ProductAlternateKey), ''),
            ProductSubcategoryKey,
            NULLIF(TRIM(WeightUnitMeasureCode), ''),
            NULLIF(TRIM(SizeUnitMeasureCode), ''),
            TRIM(EnglishProductName),
            StandardCost,
            FinishedGoodsFlag,
            TRIM(Color),
            SafetyStockLevel,
            ReorderPoint,
            ListPrice,
            NULLIF(TRIM(Size), ''),
            NULLIF(TRIM(SizeRange), ''),
            CAST(Weight AS DECIMAL(8, 2)),
            DaysToManufacture,
            NULLIF(TRIM(ProductLine), ''),
            DealerPrice,
            NULLIF(TRIM(Class), ''),
            NULLIF(TRIM(Style), ''),
            NULLIF(TRIM(ModelName), ''),
            CAST(StartDate AS DATE),
            CAST(EndDate AS DATE),
            NULLIF(TRIM(Status), ''),
            CASE WHEN EndDate IS NULL THEN 1 ELSE 0 END,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_product;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_product;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_product row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_employee
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_employee', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_employee;

        INSERT INTO silver.dim_employee (
            employee_key,
            parent_employee_key,
            sales_territory_key,
            first_name,
            last_name,
            middle_name,
            name_style,
            title,
            hire_date,
            current_flag,
            sales_person_flag,
            department_name,
            start_date,
            end_date,
            status,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            EmployeeKey,
            ParentEmployeeKey,
            SalesTerritoryKey,
            TRIM(FirstName),
            TRIM(LastName),
            NULLIF(TRIM(MiddleName), ''),
            NameStyle,
            NULLIF(TRIM(Title), ''),
            HireDate,
            CurrentFlag,
            SalesPersonFlag,
            TRIM(DepartmentName),
            StartDate,
            EndDate,
            NULLIF(TRIM(Status), ''),
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_employee;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_employee;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_employee row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_dim_promotion
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_dim_promotion', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.dim_promotion;

        INSERT INTO silver.dim_promotion (
            promotion_key,
            promotion_alternate_key,
            english_promotion_name,
            discount_pct,
            english_promotion_type,
            english_promotion_category,
            start_date,
            end_date,
            min_qty,
            max_qty,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            PromotionKey,
            PromotionAlternateKey,
            NULLIF(TRIM(EnglishPromotionName), ''),
            CAST(DiscountPct AS DECIMAL(5, 2)),
            NULLIF(TRIM(EnglishPromotionType), ''),
            NULLIF(TRIM(EnglishPromotionCategory), ''),
            StartDate,
            EndDate,
            MinQty,
            MaxQty,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.dim_promotion;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.dim_promotion;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.dim_promotion row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_fact_reseller_sales
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_fact_reseller_sales', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.fact_reseller_sales;

        INSERT INTO silver.fact_reseller_sales (
            product_key,
            order_date_key,
            due_date_key,
            ship_date_key,
            reseller_key,
            employee_key,
            promotion_key,
            currency_key,
            sales_territory_key,
            sales_order_number,
            sales_order_line_number,
            revision_number,
            order_quantity,
            unit_price,
            extended_amount,
            unit_price_discount_pct,
            discount_amount,
            product_standard_cost,
            total_product_cost,
            sales_amount,
            tax_amt,
            freight,
            carrier_tracking_number,
            customer_po_number,
            order_date,
            due_date,
            ship_date,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ProductKey,
            OrderDateKey,
            DueDateKey,
            ShipDateKey,
            ResellerKey,
            EmployeeKey,
            PromotionKey,
            CurrencyKey,
            SalesTerritoryKey,
            TRIM(SalesOrderNumber),
            SalesOrderLineNumber,
            RevisionNumber,
            OrderQuantity,
            UnitPrice,
            ExtendedAmount,
            CAST(UnitPriceDiscountPct AS DECIMAL(5, 2)),
            CAST(DiscountAmount AS MONEY),
            ProductStandardCost,
            TotalProductCost,
            SalesAmount,
            TaxAmt,
            Freight,
            NULLIF(TRIM(CarrierTrackingNumber), ''),
            NULLIF(TRIM(CustomerPONumber), ''),
            OrderDate,
            DueDate,
            ShipDate,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.fact_reseller_sales;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.fact_reseller_sales;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.fact_reseller_sales row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_fact_internet_sales
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_fact_internet_sales', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.fact_internet_sales;

        INSERT INTO silver.fact_internet_sales (
            product_key,
            order_date_key,
            due_date_key,
            ship_date_key,
            customer_key,
            promotion_key,
            currency_key,
            sales_territory_key,
            sales_order_number,
            sales_order_line_number,
            revision_number,
            order_quantity,
            unit_price,
            extended_amount,
            unit_price_discount_pct,
            discount_amount,
            product_standard_cost,
            total_product_cost,
            sales_amount,
            tax_amt,
            freight,
            carrier_tracking_number,
            customer_po_number,
            order_date,
            due_date,
            ship_date,
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            ProductKey,
            OrderDateKey,
            DueDateKey,
            ShipDateKey,
            CustomerKey,
            PromotionKey,
            CurrencyKey,
            SalesTerritoryKey,
            TRIM(SalesOrderNumber),
            SalesOrderLineNumber,
            RevisionNumber,
            OrderQuantity,
            UnitPrice,
            ExtendedAmount,
            CAST(UnitPriceDiscountPct AS DECIMAL(5, 2)),
            CAST(DiscountAmount AS MONEY),
            ProductStandardCost,
            TotalProductCost,
            SalesAmount,
            TaxAmt,
            Freight,
            NULLIF(TRIM(CarrierTrackingNumber), ''),
            NULLIF(TRIM(CustomerPONumber), ''),
            OrderDate,
            DueDate,
            ShipDate,
            _loaded_at,
            SYSDATETIME()
        FROM bronze.fact_internet_sales;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.fact_internet_sales;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.fact_internet_sales row count does not match bronze.', 1;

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

CREATE OR ALTER PROCEDURE silver.load_fact_sales_quota
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @log_id INT, @rows INT, @bronze_rows INT;

    INSERT INTO audit.load_log (procedure_name, started_at, status)
    VALUES ('silver.load_fact_sales_quota', SYSDATETIME(), 'RUNNING');
    SET @log_id = SCOPE_IDENTITY();

    BEGIN TRY
        BEGIN TRANSACTION;

        TRUNCATE TABLE silver.fact_sales_quota;

        INSERT INTO silver.fact_sales_quota (
            sales_quota_key,
            employee_key,
            date_key,
            calendar_year,
            calendar_quarter,
            sales_amount_quota,
            [date],
            _bronze_loaded_at,
            _silver_loaded_at
        )
        SELECT
            SalesQuotaKey,
            EmployeeKey,
            DateKey,
            CalendarYear,
            CalendarQuarter,
            SalesAmountQuota,
            [Date],
            _loaded_at,
            SYSDATETIME()
        FROM bronze.fact_sales_quota;

        SET @rows = @@ROWCOUNT;

        SELECT @bronze_rows = COUNT(*) FROM bronze.fact_sales_quota;
        IF @rows <> @bronze_rows
            THROW 50001, 'silver.fact_sales_quota row count does not match bronze.', 1;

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

------------------------------------------------------------------------------
-- 4. Run every silver load. Run bronze.load_all first.
-- ---------------------------------------------------------------------------

CREATE OR ALTER PROCEDURE silver.load_all
AS
BEGIN
    SET NOCOUNT ON;
    EXEC silver.load_dim_date;
    EXEC silver.load_dim_geography;
    EXEC silver.load_dim_sales_territory;
    EXEC silver.load_dim_reseller;
    EXEC silver.load_dim_product_category;
    EXEC silver.load_dim_product_subcategory;
    EXEC silver.load_dim_product;
    EXEC silver.load_dim_employee;
    EXEC silver.load_dim_promotion;
    EXEC silver.load_fact_reseller_sales;
    EXEC silver.load_fact_internet_sales;
    EXEC silver.load_fact_sales_quota;
END;
GO
-- ---------------------------------------------------------------------------
-- 5. Run everything, then check the results
-- ---------------------------------------------------------------------------
EXEC silver.load_all;
GO

-- Every load should say SUCCESS
SELECT TOP 30 * FROM audit.load_log ORDER BY load_id DESC;

-- silver_rows must equal source_rows for every table
SELECT 'dim_date' AS table_name, (SELECT COUNT(*) FROM bronze.dim_date) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_date) AS silver_rows
UNION ALL
SELECT 'dim_geography' AS table_name, (SELECT COUNT(*) FROM bronze.dim_geography) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_geography) AS silver_rows
UNION ALL
SELECT 'dim_sales_territory' AS table_name, (SELECT COUNT(*) FROM bronze.dim_sales_territory) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_sales_territory) AS silver_rows
UNION ALL
SELECT 'dim_reseller' AS table_name, (SELECT COUNT(*) FROM bronze.dim_reseller) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_reseller) AS silver_rows
UNION ALL
SELECT 'dim_product_category' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product_category) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_product_category) AS silver_rows
UNION ALL
SELECT 'dim_product_subcategory' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product_subcategory) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_product_subcategory) AS silver_rows
UNION ALL
SELECT 'dim_product' AS table_name, (SELECT COUNT(*) FROM bronze.dim_product) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_product) AS silver_rows
UNION ALL
SELECT 'dim_employee' AS table_name, (SELECT COUNT(*) FROM bronze.dim_employee) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_employee) AS silver_rows
UNION ALL
SELECT 'dim_promotion' AS table_name, (SELECT COUNT(*) FROM bronze.dim_promotion) AS bronze_rows, (SELECT COUNT(*) FROM silver.dim_promotion) AS silver_rows
UNION ALL
SELECT 'fact_reseller_sales' AS table_name, (SELECT COUNT(*) FROM bronze.fact_reseller_sales) AS bronze_rows, (SELECT COUNT(*) FROM silver.fact_reseller_sales) AS silver_rows
UNION ALL
SELECT 'fact_internet_sales' AS table_name, (SELECT COUNT(*) FROM bronze.fact_internet_sales) AS bronze_rows, (SELECT COUNT(*) FROM silver.fact_internet_sales) AS silver_rows
UNION ALL
SELECT 'fact_sales_quota' AS table_name, (SELECT COUNT(*) FROM bronze.fact_sales_quota) AS bronze_rows, (SELECT COUNT(*) FROM silver.fact_sales_quota) AS silver_rows;

-- columns where silver is a bit more strict than the source (not null, nullable in the source)
-- each count should be 0. if a count is > 0, the load fails on that column.
-- [ if this is the first time silver is being built, run this before the loads to see what will fail. (below)]

SELECT 'dim_sales_territory.sales_territory_alternate_key' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_sales_territory WHERE SalesTerritoryAlternateKey IS NULL
UNION ALL
SELECT 'dim_reseller.reseller_alternate_key' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_reseller WHERE ResellerAlternateKey IS NULL
UNION ALL
SELECT 'dim_product.start_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_product WHERE StartDate IS NULL
UNION ALL
SELECT 'dim_employee.hire_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_employee WHERE HireDate IS NULL
UNION ALL
SELECT 'dim_employee.department_name' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_employee WHERE DepartmentName IS NULL
UNION ALL
SELECT 'dim_employee.start_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.dim_employee WHERE StartDate IS NULL
UNION ALL
SELECT 'fact_reseller_sales.order_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_reseller_sales WHERE OrderDate IS NULL
UNION ALL
SELECT 'fact_reseller_sales.due_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_reseller_sales WHERE DueDate IS NULL
UNION ALL
SELECT 'fact_reseller_sales.ship_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_reseller_sales WHERE ShipDate IS NULL
UNION ALL
SELECT 'fact_internet_sales.order_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_internet_sales WHERE OrderDate IS NULL
UNION ALL
SELECT 'fact_internet_sales.due_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_internet_sales WHERE DueDate IS NULL
UNION ALL
SELECT 'fact_internet_sales.ship_date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_internet_sales WHERE ShipDate IS NULL
UNION ALL
SELECT 'fact_sales_quota.date' AS silver_column, COUNT(*) AS rows_that_would_fail FROM bronze.fact_sales_quota WHERE [Date] IS NULL;

-- float columns converted to decimal: all counts should be 0, otherwise, values must have been rounded somewhere.
SELECT 'dim_product.weight' AS silver_column, COUNT(*) AS rows_that_lose_precision FROM bronze.dim_product WHERE Weight IS NOT NULL AND ABS(Weight - CAST(Weight AS DECIMAL(8, 2))) > 0.000001
UNION ALL
SELECT 'dim_promotion.discount_pct' AS silver_column, COUNT(*) AS rows_that_lose_precision FROM bronze.dim_promotion WHERE DiscountPct IS NOT NULL AND ABS(DiscountPct - CAST(DiscountPct AS DECIMAL(5, 2))) > 0.000001
UNION ALL
SELECT 'fact_reseller_sales.unit_price_discount_pct' AS silver_column, COUNT(*) AS rows_that_lose_precision FROM bronze.fact_reseller_sales WHERE UnitPriceDiscountPct IS NOT NULL AND ABS(UnitPriceDiscountPct - CAST(UnitPriceDiscountPct AS DECIMAL(5, 2))) > 0.000001
UNION ALL
SELECT 'fact_internet_sales.unit_price_discount_pct' AS silver_column, COUNT(*) AS rows_that_lose_precision FROM bronze.fact_internet_sales WHERE UnitPriceDiscountPct IS NOT NULL AND ABS(UnitPriceDiscountPct - CAST(UnitPriceDiscountPct AS DECIMAL(5, 2))) > 0.000001;

-- is_current should agree with status: current = 1 and anything else = 0
SELECT status, is_current, COUNT(*) AS products FROM silver.dim_product GROUP BY status, is_current;

-- expecting 13 for this count, it's each table + the load_all procedure

SELECT COUNT(*) AS silver_procedures FROM sys.procedures WHERE schema_id = SCHEMA_ID('silver');

