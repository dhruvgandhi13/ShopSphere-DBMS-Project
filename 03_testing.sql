-- ============================================================================
-- ShopSphere E-Commerce Order & Inventory Management System
-- File 03: Data Integrity & Edge-Case Testing Script (Scenarios 1 - 10)
-- Run after 01_schema_and_data.sql in MySQL Workbench.
-- ============================================================================

USE shopsphere;

-- ----------------------------------------------------------------------------
-- PART A: INVALID OPERATIONS (EXPECTED TO FAIL WITH CONSTRAINT/TRIGGER ERROR)
-- Run each statement individually in MySQL Workbench and capture the error.
-- ----------------------------------------------------------------------------

-- Test 1: Negative product price (Rejected by chk_product_price_nonneg)
INSERT INTO Products (product_name, category_id, price, stock, reorder_level, is_active)
VALUES ('Invalid Negative Price Item', 1, -10.00, 10, 5, TRUE);

-- Test 2: Negative product stock (Rejected by chk_product_stock_nonneg)
INSERT INTO Products (product_name, category_id, price, stock, reorder_level, is_active)
VALUES ('Invalid Negative Stock Item', 1, 500.00, -3, 5, TRUE);

-- Test 3: Order referencing nonexistent customer (Rejected by fk_orders_customer)
INSERT INTO Orders (customer_id, order_date, status, shipping_fee, discount_amount)
VALUES (99999, '2026-11-05 10:00:00', 'Pending', 50.00, 0.00);

-- Test 4: Duplicate non-NULL email (Rejected by UNIQUE constraint on Customers.email)
INSERT INTO Customers (customer_name, email, phone, city, registration_date)
VALUES ('Duplicate Email User', 'aarav.sharma@example.com', '9811199999', 'Delhi', '2026-11-05');

-- Test 5: Order item referencing nonexistent product (Rejected by fk_order_items_product)
INSERT INTO Order_Items (order_id, product_id, quantity, unit_price)
VALUES (1, 99999, 1, 100.00);

-- Test 6: Return for product not in specified order (Rejected by composite FK / trigger)
INSERT INTO Returns (order_id, product_id, return_quantity, return_date, reason, return_status)
VALUES (1, 26, 1, '2026-11-05', 'Product not in order 1', 'Requested');

-- Test 7: Delete customer with existing orders (Rejected by ON DELETE RESTRICT)
DELETE FROM Customers WHERE customer_id = 1;

-- Test 8: Order item with zero quantity (Rejected by chk_order_item_qty_pos)
INSERT INTO Order_Items (order_id, product_id, quantity, unit_price)
VALUES (1, 6, 0, 1299.00);

-- Bonus Trigger Test: Over-return attempt on Order 1, Product 19 (qty=2, 1 already returned)
INSERT INTO Returns (order_id, product_id, return_quantity, return_date, reason, return_status)
VALUES (1, 19, 2, '2026-11-05', 'Over-return attempt', 'Requested');

-- ----------------------------------------------------------------------------
-- PART B: VALID / EDGE-CASE VERIFICATION QUERIES (EXPECTED TO SUCCEED)
-- ----------------------------------------------------------------------------

-- Test 9: Zero-order customers appear in customer report
SELECT
    c.customer_id,
    c.customer_name,
    COUNT(o.order_id) AS order_count
FROM Customers c
LEFT JOIN Orders o ON c.customer_id = o.customer_id
WHERE c.customer_id IN (19, 20, 21, 22)
GROUP BY c.customer_id, c.customer_name
ORDER BY c.customer_id ASC;

-- Test 10: Products where stock equals reorder_level
SELECT
    product_id,
    product_name,
    stock,
    reorder_level
FROM Products
WHERE stock = reorder_level
ORDER BY product_id ASC;
