FactResellerSales table: 
Grain -> 1 row = 1 order
Row Count -> 60855
Date Range -> from 12-29-2010 to 11-29-2013, checked using OrderDate
Problems -> there are 5 different currencies in this table, needing to be careful to not mix and match currencies with one another



Q&A for stakeholder:

    Definitions: 

    Q1: Is margin before or after discounts, does itr include tax and freight?
    A1: Margin is after discounts and excludes tax and freight: SalesAmount - TotalProductCost. If SalesAmount = ExtendedAmount - DiscountAmount , warn stakeholder.

    Q2: Fiscal or calendar quarters?
    A2: Fiscal, using the fiscal cols in DimDate. Label every axis "Fiscal Q".

    Q3: What counts as a loss-making or low-margin?
    A3: Loss making is a reseller whose total margin over the whole period is below zero. Low margin is under 5%.

    Q4: What does 'slow or stopped ordering' mean?
    A4: Stopped means no orders in the last two quarters of data. Slowed means sales in those two quarters are at least below 50% below the two quarters before. Measure from the latest date in the data, not today's date.

    Scope:
    
    Q5: Is in the internet channel in scope?
    A5: Only for the channel comparison on page 1. Resellers are the focus everywhere else.

    Q6: What currency do we report in?
    A6: USD. If there are other currencies in the sales data, don't convert on your own. Come back with insights and a proposal for how to handle.

    Trust: what do you do when the data is wrong?
    
    Q7: If the data has duplicates, nulls, or orphan keys, do I drop them?
    A7: Do not without informing. Log how many rows are affected, exclude them only under a written rule in a separate piece of documentation, and tell me the dollar impact.

    Q8: If my numbers don't match the source, who wins?
    A8: The source wins. Finance will compare your totals to it, so reconciliation must show zero differences, or an explained difference.

    Operations and people:

    Q9: Will this refresh once or repeatedly? And who sees it?
    A9: Monthly refresh, every load must be safe to rerun. Viewers are myself and Finance. Don't expose employee pay, birth dates, national IDs or contact details.

    Q10: What does success look like?
    A10: Three actions with dollar values, readable in 5 minutes. I'd rather have 3 solid actions over 10 vague actions.