-- ============================================================================
-- ShopSphere E-Commerce Order & Inventory Management System
-- File 04: Procedural SQL Use Cases (Functions, Procedures, Cursors, Handlers)
-- Purpose: Covers Chitkara University Evaluation Rubric (24CSE0209)
--          "Use cases Implemented and Knowledge of Techniques Used (15 Marks)"
-- Run after 01_schema_and_data.sql in MySQL Workbench.
-- ============================================================================

USE shopsphere;

DROP FUNCTION IF EXISTS fn_get_order_net_total;
DROP PROCEDURE IF EXISTS sp_place_order_item;
DROP PROCEDURE IF EXISTS sp_generate_reorder_alerts;

DELIMITER //

-- ----------------------------------------------------------------------------
-- Use Case P1: Stored Function with Control Flow (IF/ELSE)
-- Calculates the net payable total of an order:
--   Merchandise Subtotal - Discount + Shipping Fee (or 0.00 if Cancelled)
-- ----------------------------------------------------------------------------
CREATE FUNCTION fn_get_order_net_total(p_order_id INT)
RETURNS DECIMAL(10,2)
DETERMINISTIC
READS SQL DATA
BEGIN
    DECLARE v_subtotal DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_discount DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_shipping DECIMAL(10,2) DEFAULT 0.00;
    DECLARE v_status VARCHAR(20) DEFAULT '';
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_status = '';

    SELECT status, discount_amount, shipping_fee
    INTO v_status, v_discount, v_shipping
    FROM Orders
    WHERE order_id = p_order_id;

    IF v_status = 'Cancelled' OR v_status = '' THEN
        RETURN 0.00;
    END IF;

    SELECT COALESCE(SUM(quantity * unit_price), 0.00)
    INTO v_subtotal
    FROM Order_Items
    WHERE order_id = p_order_id;

    RETURN ROUND(GREATEST(v_subtotal - v_discount + v_shipping, 0.00), 2);
END//

-- ----------------------------------------------------------------------------
-- Use Case P2: Stored Procedure with IN/OUT Parameters, Exception Handling,
--              Transactions, and Stock Validation
-- Safely adds a line item to an active order, captures historical unit_price,
-- deducts product stock, and rolls back automatically on any SQL error.
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_place_order_item(
    IN p_order_id INT,
    IN p_product_id INT,
    IN p_qty INT,
    OUT p_result_msg VARCHAR(150)
)
BEGIN
    DECLARE v_price DECIMAL(10,2) DEFAULT NULL;
    DECLARE v_stock INT DEFAULT 0;
    DECLARE v_active BOOLEAN DEFAULT FALSE;
    DECLARE v_order_status VARCHAR(20) DEFAULT NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SET p_result_msg = 'Error: Transaction rolled back due to database exception.';
    END;
    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    IF p_qty <= 0 THEN
        SET p_result_msg = 'Rejected: Quantity must be greater than zero.';
    ELSE
        START TRANSACTION;

        SELECT status INTO v_order_status
        FROM Orders
        WHERE order_id = p_order_id;

        SELECT price, stock, is_active
        INTO v_price, v_stock, v_active
        FROM Products
        WHERE product_id = p_product_id
        FOR UPDATE;

        IF v_order_status IS NULL THEN
            ROLLBACK;
            SET p_result_msg = 'Rejected: Specified order_id does not exist.';
        ELSEIF v_order_status IN ('Delivered', 'Cancelled') THEN
            ROLLBACK;
            SET p_result_msg = 'Rejected: Cannot add items to a Delivered or Cancelled order.';
        ELSEIF v_price IS NULL OR v_active = FALSE THEN
            ROLLBACK;
            SET p_result_msg = 'Rejected: Product does not exist or is inactive.';
        ELSEIF v_stock < p_qty THEN
            ROLLBACK;
            SET p_result_msg = 'Rejected: Insufficient product stock available.';
        ELSE
            INSERT INTO Order_Items (order_id, product_id, quantity, unit_price)
            VALUES (p_order_id, p_product_id, p_qty, v_price)
            ON DUPLICATE KEY UPDATE
                quantity = quantity + p_qty,
                unit_price = v_price;

            UPDATE Products
            SET stock = stock - p_qty
            WHERE product_id = p_product_id;

            COMMIT;
            SET p_result_msg = 'Success: Order item recorded and stock updated.';
        END IF;
    END IF;
END//

-- ----------------------------------------------------------------------------
-- Use Case P3: Cursor, Loop, CONTINUE HANDLER FOR NOT FOUND & IF/ELSEIF
-- Scans all active products whose stock <= reorder_level, classifies urgency,
-- and outputs a structured replenishment alert report.
-- ----------------------------------------------------------------------------
CREATE PROCEDURE sp_generate_reorder_alerts()
BEGIN
    DECLARE v_done BOOLEAN DEFAULT FALSE;
    DECLARE v_pid INT;
    DECLARE v_pname VARCHAR(150);
    DECLARE v_stock INT;
    DECLARE v_reorder INT;
    DECLARE v_priority VARCHAR(30);

    DECLARE cur_low_stock CURSOR FOR
        SELECT product_id, product_name, stock, reorder_level
        FROM Products
        WHERE is_active = TRUE AND stock <= reorder_level
        ORDER BY stock ASC, product_id ASC;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = TRUE;

    DROP TEMPORARY TABLE IF EXISTS tmp_reorder_alerts;
    CREATE TEMPORARY TABLE tmp_reorder_alerts (
        product_id INT,
        product_name VARCHAR(150),
        current_stock INT,
        reorder_level INT,
        alert_priority VARCHAR(30)
    );

    OPEN cur_low_stock;

    read_loop: LOOP
        FETCH cur_low_stock INTO v_pid, v_pname, v_stock, v_reorder;
        IF v_done THEN
            LEAVE read_loop;
        END IF;

        IF v_stock = 0 THEN
            SET v_priority = 'CRITICAL - OUT OF STOCK';
        ELSEIF v_stock < v_reorder THEN
            SET v_priority = 'HIGH - BELOW THRESHOLD';
        ELSE
            SET v_priority = 'MEDIUM - AT THRESHOLD';
        END IF;

        INSERT INTO tmp_reorder_alerts
        VALUES (v_pid, v_pname, v_stock, v_reorder, v_priority);
    END LOOP;

    CLOSE cur_low_stock;

    SELECT * FROM tmp_reorder_alerts;
    DROP TEMPORARY TABLE IF EXISTS tmp_reorder_alerts;
END//

DELIMITER ;

-- ----------------------------------------------------------------------------
-- Demonstration Calls (Run in MySQL Workbench to capture output screenshots)
-- ----------------------------------------------------------------------------

-- 1. Test Stored Function
SELECT
    o.order_id,
    o.status,
    o.discount_amount,
    o.shipping_fee,
    fn_get_order_net_total(o.order_id) AS computed_net_total
FROM Orders o
WHERE o.order_id IN (1, 5, 19, 42)
ORDER BY o.order_id;

-- 2. Test Stored Procedure (Valid addition + Insufficient stock check)
CALL sp_place_order_item(11, 32, 2, @status_ok);
SELECT @status_ok AS valid_call_outcome;

CALL sp_place_order_item(11, 26, 50, @status_fail);
SELECT @status_fail AS insufficient_stock_outcome;

-- 3. Test Cursor Procedure for Low-Stock Alerts
CALL sp_generate_reorder_alerts();
