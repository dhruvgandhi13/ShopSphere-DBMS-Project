-- ============================================================================
-- ShopSphere E-Commerce Order & Inventory Management System
-- File 02: Business Queries & Reporting Views (Tasks 1 through 30)
-- Run after 01_schema_and_data.sql in MySQL Workbench.
-- ============================================================================

USE shopsphere;

-- ----------------------------------------------------------------------------
-- SECTION A: DATABASE CREATION AND DATA MANIPULATION (Tasks 1 - 6)
-- ----------------------------------------------------------------------------

-- Task 1: Verify tables and schema definition
SHOW TABLES;
DESCRIBE Products;

-- Task 2: Verify populated sample record counts across all eight tables
SELECT 'Customers' AS table_name, COUNT(*) AS row_count FROM Customers
UNION ALL SELECT 'Categories', COUNT(*) FROM Categories
UNION ALL SELECT 'Products', COUNT(*) FROM Products
UNION ALL SELECT 'Orders', COUNT(*) FROM Orders
UNION ALL SELECT 'Order_Items', COUNT(*) FROM Order_Items
UNION ALL SELECT 'Payments', COUNT(*) FROM Payments
UNION ALL SELECT 'Shipments', COUNT(*) FROM Shipments
UNION ALL SELECT 'Returns', COUNT(*) FROM Returns;

-- Task 3: ALTER TABLE Products to add brand_name and populate values
ALTER TABLE Products
    ADD COLUMN brand_name VARCHAR(80) NOT NULL DEFAULT 'ShopSphere Generic' AFTER product_name;

UPDATE Products SET brand_name = 'SoundPulse' WHERE product_id IN (1, 4, 9);
UPDATE Products SET brand_name = 'VoltCraft' WHERE product_id IN (2, 7, 8, 19);
UPDATE Products SET brand_name = 'KeyForge' WHERE product_id IN (3, 5, 6, 22);
UPDATE Products SET brand_name = 'ScholarPress' WHERE product_id BETWEEN 10 AND 17;
UPDATE Products SET brand_name = 'TrailPack' WHERE product_id IN (18, 20, 21, 23, 24);
UPDATE Products SET brand_name = 'HomeEase' WHERE product_id BETWEEN 25 AND 29;
UPDATE Products SET brand_name = 'PeakFit' WHERE product_id IN (30, 31);
UPDATE Products SET brand_name = 'PaperCraft' WHERE product_id = 32;

SELECT product_id, product_name, brand_name, price, stock FROM Products LIMIT 10;

-- Task 4: Simulated inventory replenishment for low/zero-stock products
UPDATE Products
SET stock = stock + 20,
    is_active = TRUE
WHERE product_id IN (2, 7, 9);

SELECT product_id, product_name, stock, reorder_level, is_active
FROM Products
WHERE product_id IN (2, 7, 9);

-- Task 5: Safely update a Confirmed order to Shipped
UPDATE Orders
SET status = 'Shipped'
WHERE order_id = 19 AND status = 'Confirmed';

SELECT order_id, customer_id, order_date, status, shipping_fee, discount_amount
FROM Orders
WHERE order_id = 19;

-- Task 6: Safe deletion of an eligible unreferenced test record
INSERT INTO Customers (customer_name, email, phone, city, registration_date)
VALUES ('Temp Test User', 'temp.test.user@example.com', '9999900000', 'Rajpura', '2026-11-01');

DELETE FROM Customers
WHERE email = 'temp.test.user@example.com';

SELECT COUNT(*) AS remaining_temp_users
FROM Customers
WHERE email = 'temp.test.user@example.com';

-- ----------------------------------------------------------------------------
-- SECTION B: BASIC RETRIEVAL AND FILTERING (Tasks 7 - 11)
-- ----------------------------------------------------------------------------

-- Task 7: Active products sorted by price descending
SELECT product_id, product_name, brand_name, price, stock
FROM Products
WHERE is_active = TRUE
ORDER BY price DESC, product_name ASC;

-- Task 8: Products at or below reorder level
SELECT product_id, product_name, stock, reorder_level, is_active
FROM Products
WHERE stock <= reorder_level
ORDER BY stock ASC, product_id ASC;

-- Task 9: Customers registered in Q1 2026
SELECT customer_id, customer_name, email, city, registration_date
FROM Customers
WHERE registration_date BETWEEN '2026-01-01' AND '2026-03-31'
ORDER BY registration_date ASC;

-- Task 10: Orders with Pending, Cancelled, or Delivered status
SELECT order_id, customer_id, order_date, status, shipping_fee, discount_amount
FROM Orders
WHERE status IN ('Pending', 'Cancelled', 'Delivered')
ORDER BY status ASC, order_date DESC;

-- Task 11: Products priced between 1000.00 and 3000.00
SELECT product_id, product_name, price, stock
FROM Products
WHERE price BETWEEN 1000.00 AND 3000.00
ORDER BY price ASC;

-- ----------------------------------------------------------------------------
-- SECTION C: AGGREGATE FUNCTIONS AND GROUPING (Tasks 12 - 17)
-- ----------------------------------------------------------------------------

-- Task 12: Total vs active vs inactive products
SELECT
    COUNT(*) AS total_products,
    SUM(CASE WHEN is_active = TRUE THEN 1 ELSE 0 END) AS active_products,
    SUM(CASE WHEN is_active = FALSE THEN 1 ELSE 0 END) AS inactive_products
FROM Products;

-- Task 13: Average, minimum, and maximum product price
SELECT
    ROUND(AVG(price), 2) AS avg_product_price,
    MIN(price) AS min_product_price,
    MAX(price) AS max_product_price
FROM Products;

-- Task 14: Order count per customer including customers with zero orders
SELECT
    c.customer_id,
    c.customer_name,
    c.city,
    COUNT(o.order_id) AS total_orders
FROM Customers c
LEFT JOIN Orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.customer_name, c.city
ORDER BY total_orders DESC, c.customer_id ASC;

-- Task 15: Total quantity sold per product (policy: non-cancelled orders count as sales)
SELECT
    p.product_id,
    p.product_name,
    COALESCE(SUM(CASE WHEN o.status <> 'Cancelled' THEN oi.quantity ELSE 0 END), 0) AS total_units_sold
FROM Products p
LEFT JOIN Order_Items oi ON p.product_id = oi.product_id
LEFT JOIN Orders o ON oi.order_id = o.order_id
GROUP BY p.product_id, p.product_name
ORDER BY total_units_sold DESC, p.product_id ASC;

-- Task 16: Category-wise delivered merchandise revenue (net of discounts & returns)
WITH item_returns AS (
    SELECT
        order_id,
        product_id,
        SUM(return_quantity) AS returned_qty
    FROM Returns
    WHERE return_status IN ('Approved', 'Completed')
    GROUP BY order_id, product_id
),
order_gross AS (
    SELECT
        order_id,
        SUM(quantity * unit_price) AS gross_merchandise
    FROM Order_Items
    GROUP BY order_id
),
net_item_revenue AS (
    SELECT
        oi.product_id,
        o.order_id,
        (
            (oi.quantity * oi.unit_price)
            - CASE
                WHEN og.gross_merchandise > 0
                THEN (o.discount_amount * ((oi.quantity * oi.unit_price) / og.gross_merchandise))
                ELSE 0.00
              END
            - (COALESCE(ir.returned_qty, 0) * oi.unit_price)
        ) AS net_line_revenue
    FROM Order_Items oi
    JOIN Orders o ON oi.order_id = o.order_id
    JOIN order_gross og ON o.order_id = og.order_id
    LEFT JOIN item_returns ir
        ON oi.order_id = ir.order_id AND oi.product_id = ir.product_id
    WHERE o.status = 'Delivered'
)
SELECT
    cat.category_id,
    cat.category_name,
    ROUND(COALESCE(SUM(nir.net_line_revenue), 0.00), 2) AS delivered_merchandise_revenue
FROM Categories cat
LEFT JOIN Products p ON cat.category_id = p.category_id
LEFT JOIN net_item_revenue nir ON p.product_id = nir.product_id
GROUP BY cat.category_id, cat.category_name
ORDER BY delivered_merchandise_revenue DESC, cat.category_id ASC;

-- Task 17: Repeat customers (> 1 order)
SELECT
    c.customer_id,
    c.customer_name,
    c.email,
    COUNT(o.order_id) AS order_count
FROM Customers c
JOIN Orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.customer_name, c.email
HAVING COUNT(o.order_id) > 1
ORDER BY order_count DESC, c.customer_id ASC;

-- ----------------------------------------------------------------------------
-- SECTION D: JOINS AND SUBQUERIES (Tasks 18 - 24)
-- ----------------------------------------------------------------------------

-- Task 18: Orders with customer name, order date, and status
SELECT
    o.order_id,
    c.customer_name,
    o.order_date,
    o.status
FROM Orders o
JOIN Customers c ON o.customer_id = c.customer_id
ORDER BY o.order_date DESC, o.order_id DESC;

-- Task 19: Order items with product name, quantity, and historical unit price
SELECT
    oi.order_id,
    p.product_name,
    oi.quantity,
    oi.unit_price,
    ROUND(oi.quantity * oi.unit_price, 2) AS line_subtotal
FROM Order_Items oi
JOIN Products p ON oi.product_id = p.product_id
ORDER BY oi.order_id ASC, p.product_name ASC;

-- Task 20: Customers who have never placed an order
SELECT
    c.customer_id,
    c.customer_name,
    c.email,
    c.city,
    c.registration_date
FROM Customers c
LEFT JOIN Orders o ON c.customer_id = o.customer_id
WHERE o.order_id IS NULL
ORDER BY c.customer_id ASC;

-- Task 21: Products never ordered
SELECT
    p.product_id,
    p.product_name,
    p.price,
    p.stock,
    p.is_active
FROM Products p
WHERE NOT EXISTS (
    SELECT 1
    FROM Order_Items oi
    WHERE oi.product_id = p.product_id
)
ORDER BY p.product_id ASC;

-- Task 22: Products priced above overall average price
SELECT
    product_id,
    product_name,
    price,
    (SELECT ROUND(AVG(price), 2) FROM Products) AS overall_avg_price
FROM Products
WHERE price > (SELECT AVG(price) FROM Products)
ORDER BY price DESC;

-- Task 23: High-value customers (> 6000.00 qualifying spend, incl. discounts & shipping)
SELECT
    c.customer_id,
    c.customer_name,
    ROUND(SUM(t.qualifying_order_value), 2) AS total_qualifying_spend
FROM Customers c
JOIN (
    SELECT
        o.order_id,
        o.customer_id,
        (SUM(oi.quantity * oi.unit_price) - o.discount_amount + o.shipping_fee) AS qualifying_order_value
    FROM Orders o
    JOIN Order_Items oi ON o.order_id = oi.order_id
    WHERE o.status <> 'Cancelled'
    GROUP BY o.order_id, o.customer_id, o.discount_amount, o.shipping_fee
) t ON c.customer_id = t.customer_id
GROUP BY c.customer_id, c.customer_name
HAVING SUM(t.qualifying_order_value) > 6000.00
ORDER BY total_qualifying_spend DESC;

-- Task 24: Orders with no successful payment attempt
SELECT
    o.order_id,
    o.customer_id,
    o.order_date,
    o.status,
    o.shipping_fee,
    o.discount_amount
FROM Orders o
WHERE NOT EXISTS (
    SELECT 1
    FROM Payments p
    WHERE p.order_id = o.order_id
      AND p.payment_status = 'Successful'
)
ORDER BY o.order_date DESC, o.order_id DESC;

-- ----------------------------------------------------------------------------
-- SECTION E: BUSINESS ANALYSIS AND ADVANCED SQL (Tasks 25 - 30)
-- ----------------------------------------------------------------------------

-- Task 25: Top 5 products by qualifying delivered merchandise revenue
WITH item_returns AS (
    SELECT
        order_id,
        product_id,
        SUM(return_quantity) AS returned_qty
    FROM Returns
    WHERE return_status IN ('Approved', 'Completed')
    GROUP BY order_id, product_id
),
order_gross AS (
    SELECT
        order_id,
        SUM(quantity * unit_price) AS gross_merchandise
    FROM Order_Items
    GROUP BY order_id
)
SELECT
    p.product_id,
    p.product_name,
    ROUND(SUM(
        (oi.quantity * oi.unit_price)
        - CASE
            WHEN og.gross_merchandise > 0
            THEN (o.discount_amount * ((oi.quantity * oi.unit_price) / og.gross_merchandise))
            ELSE 0.00
          END
        - (COALESCE(ir.returned_qty, 0) * oi.unit_price)
    ), 2) AS qualifying_merchandise_revenue
FROM Products p
JOIN Order_Items oi ON p.product_id = oi.product_id
JOIN Orders o ON oi.order_id = o.order_id
JOIN order_gross og ON o.order_id = og.order_id
LEFT JOIN item_returns ir
    ON oi.order_id = ir.order_id AND oi.product_id = ir.product_id
WHERE o.status = 'Delivered'
GROUP BY p.product_id, p.product_name
ORDER BY qualifying_merchandise_revenue DESC, p.product_id ASC
LIMIT 5;

-- Task 26: Monthly delivered merchandise revenue (Jan–Oct 2026)
WITH item_returns AS (
    SELECT
        order_id,
        product_id,
        SUM(return_quantity) AS returned_qty
    FROM Returns
    WHERE return_status IN ('Approved', 'Completed')
    GROUP BY order_id, product_id
),
order_gross AS (
    SELECT
        order_id,
        SUM(quantity * unit_price) AS gross_merchandise
    FROM Order_Items
    GROUP BY order_id
)
SELECT
    DATE_FORMAT(o.order_date, '%Y-%m') AS order_month,
    ROUND(SUM(
        (oi.quantity * oi.unit_price)
        - CASE
            WHEN og.gross_merchandise > 0
            THEN (o.discount_amount * ((oi.quantity * oi.unit_price) / og.gross_merchandise))
            ELSE 0.00
          END
        - (COALESCE(ir.returned_qty, 0) * oi.unit_price)
    ), 2) AS monthly_delivered_merchandise_revenue
FROM Orders o
JOIN Order_Items oi ON o.order_id = oi.order_id
JOIN order_gross og ON o.order_id = og.order_id
LEFT JOIN item_returns ir
    ON oi.order_id = ir.order_id AND oi.product_id = ir.product_id
WHERE o.status = 'Delivered'
  AND o.order_date >= '2026-01-01 00:00:00'
  AND o.order_date <  '2026-11-01 00:00:00'
GROUP BY DATE_FORMAT(o.order_date, '%Y-%m')
ORDER BY order_month ASC;

-- Task 27: Customers ordering in more than one distinct month
SELECT
    c.customer_id,
    c.customer_name,
    COUNT(DISTINCT DATE_FORMAT(o.order_date, '%Y-%m')) AS distinct_order_months,
    COUNT(o.order_id) AS total_orders
FROM Customers c
JOIN Orders o ON c.customer_id = o.customer_id
GROUP BY c.customer_id, c.customer_name
HAVING COUNT(DISTINCT DATE_FORMAT(o.order_date, '%Y-%m')) > 1
ORDER BY distinct_order_months DESC, total_orders DESC;

-- Task 28: Reusable Order Summary View
CREATE OR REPLACE VIEW vw_order_summary AS
SELECT
    o.order_id,
    o.order_date,
    o.status AS order_status,
    c.customer_id,
    c.customer_name,
    c.city,
    COALESCE(oi_agg.total_items_qty, 0) AS total_items_qty,
    COALESCE(oi_agg.merchandise_subtotal, 0.00) AS merchandise_subtotal,
    o.discount_amount,
    o.shipping_fee,
    ROUND(
        COALESCE(oi_agg.merchandise_subtotal, 0.00) - o.discount_amount + o.shipping_fee,
        2
    ) AS net_order_total,
    COALESCE(pay_agg.successful_payment_total, 0.00) AS successful_payment_total
FROM Orders o
JOIN Customers c ON o.customer_id = c.customer_id
LEFT JOIN (
    SELECT
        order_id,
        SUM(quantity) AS total_items_qty,
        SUM(quantity * unit_price) AS merchandise_subtotal
    FROM Order_Items
    GROUP BY order_id
) oi_agg ON o.order_id = oi_agg.order_id
LEFT JOIN (
    SELECT
        order_id,
        SUM(amount) AS successful_payment_total
    FROM Payments
    WHERE payment_status = 'Successful'
    GROUP BY order_id
) pay_agg ON o.order_id = pay_agg.order_id;

SELECT * FROM vw_order_summary ORDER BY order_id ASC LIMIT 15;

-- Task 29: Set Operations (UNION + Relational INTERSECT / MINUS equivalents)
SELECT DISTINCT c.customer_id, c.customer_name, 'Jan_2026' AS activity_window
FROM Customers c
JOIN Orders o ON c.customer_id = o.customer_id
WHERE o.order_date >= '2026-01-01' AND o.order_date < '2026-02-01'
UNION
SELECT DISTINCT c.customer_id, c.customer_name, 'Feb_2026' AS activity_window
FROM Customers c
JOIN Orders o ON c.customer_id = o.customer_id
WHERE o.order_date >= '2026-02-01' AND o.order_date < '2026-03-01'
ORDER BY customer_id, activity_window;

-- Relational equivalent of INTERSECT
SELECT DISTINCT c.customer_id, c.customer_name
FROM Customers c
JOIN Orders o_jan
    ON c.customer_id = o_jan.customer_id
   AND o_jan.order_date >= '2026-01-01' AND o_jan.order_date < '2026-02-01'
JOIN Orders o_feb
    ON c.customer_id = o_feb.customer_id
   AND o_feb.order_date >= '2026-02-01' AND o_feb.order_date < '2026-03-01'
ORDER BY c.customer_id;

-- Relational equivalent of MINUS / EXCEPT
SELECT DISTINCT c.customer_id, c.customer_name
FROM Customers c
JOIN Orders o_jan
    ON c.customer_id = o_jan.customer_id
   AND o_jan.order_date >= '2026-01-01' AND o_jan.order_date < '2026-02-01'
WHERE NOT EXISTS (
    SELECT 1
    FROM Orders o_feb
    WHERE o_feb.customer_id = c.customer_id
      AND o_feb.order_date >= '2026-02-01' AND o_feb.order_date < '2026-03-01'
)
ORDER BY c.customer_id;

-- Task 30: DCL (CREATE USER, GRANT, REVOKE)
DROP USER IF EXISTS 'shopsphere_analyst'@'localhost';
CREATE USER 'shopsphere_analyst'@'localhost' IDENTIFIED BY 'AnalystPass@123';

GRANT SELECT ON shopsphere.vw_order_summary TO 'shopsphere_analyst'@'localhost';
GRANT SELECT ON shopsphere.Products TO 'shopsphere_analyst'@'localhost';
FLUSH PRIVILEGES;

SHOW GRANTS FOR 'shopsphere_analyst'@'localhost';

REVOKE SELECT ON shopsphere.Products FROM 'shopsphere_analyst'@'localhost';
FLUSH PRIVILEGES;

SHOW GRANTS FOR 'shopsphere_analyst'@'localhost';
