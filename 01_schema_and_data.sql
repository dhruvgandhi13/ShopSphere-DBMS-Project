-- ============================================================================
-- ShopSphere E-Commerce Order & Inventory Management System
-- File 01: Database Schema, Integrity Triggers, and Sample Data
-- Target DBMS: MySQL 8.0+ (MySQL Workbench)
-- ============================================================================

DROP DATABASE IF EXISTS shopsphere;
CREATE DATABASE shopsphere
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_unicode_ci;

USE shopsphere;

-- ----------------------------------------------------------------------------
-- 1. Customers Table
-- ----------------------------------------------------------------------------
CREATE TABLE Customers (
    customer_id INT AUTO_INCREMENT PRIMARY KEY,
    customer_name VARCHAR(100) NOT NULL,
    email VARCHAR(150) NULL UNIQUE,
    phone VARCHAR(20) NULL,
    city VARCHAR(60) NULL,
    registration_date DATE NOT NULL,
    CONSTRAINT chk_customer_name_not_blank CHECK (CHAR_LENGTH(TRIM(customer_name)) > 0)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 2. Categories Table
-- ----------------------------------------------------------------------------
CREATE TABLE Categories (
    category_id INT AUTO_INCREMENT PRIMARY KEY,
    category_name VARCHAR(100) NOT NULL UNIQUE,
    description VARCHAR(255) NULL,
    CONSTRAINT chk_category_name_not_blank CHECK (CHAR_LENGTH(TRIM(category_name)) > 0)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 3. Products Table
-- ----------------------------------------------------------------------------
CREATE TABLE Products (
    product_id INT AUTO_INCREMENT PRIMARY KEY,
    product_name VARCHAR(150) NOT NULL,
    category_id INT NOT NULL,
    price DECIMAL(10,2) NOT NULL,
    stock INT NOT NULL DEFAULT 0,
    reorder_level INT NOT NULL DEFAULT 10,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_products_category
        FOREIGN KEY (category_id) REFERENCES Categories(category_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_product_name_not_blank CHECK (CHAR_LENGTH(TRIM(product_name)) > 0),
    CONSTRAINT chk_product_price_nonneg CHECK (price >= 0.00),
    CONSTRAINT chk_product_stock_nonneg CHECK (stock >= 0),
    CONSTRAINT chk_product_reorder_nonneg CHECK (reorder_level >= 0)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 4. Orders Table
-- ----------------------------------------------------------------------------
CREATE TABLE Orders (
    order_id INT AUTO_INCREMENT PRIMARY KEY,
    customer_id INT NOT NULL,
    order_date DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(20) NOT NULL DEFAULT 'Pending',
    shipping_fee DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    discount_amount DECIMAL(10,2) NOT NULL DEFAULT 0.00,
    CONSTRAINT fk_orders_customer
        FOREIGN KEY (customer_id) REFERENCES Customers(customer_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_order_status_valid CHECK (status IN ('Pending', 'Confirmed', 'Shipped', 'Delivered', 'Cancelled')),
    CONSTRAINT chk_order_shipping_nonneg CHECK (shipping_fee >= 0.00),
    CONSTRAINT chk_order_discount_nonneg CHECK (discount_amount >= 0.00)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 5. Order_Items Table
-- Composite PK (order_id, product_id) prevents duplicate product lines in one order
-- and allows Returns to reference (order_id, product_id) via composite FK.
-- ----------------------------------------------------------------------------
CREATE TABLE Order_Items (
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    unit_price DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, product_id),
    CONSTRAINT fk_order_items_order
        FOREIGN KEY (order_id) REFERENCES Orders(order_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT fk_order_items_product
        FOREIGN KEY (product_id) REFERENCES Products(product_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_order_item_qty_pos CHECK (quantity > 0),
    CONSTRAINT chk_order_item_price_nonneg CHECK (unit_price >= 0.00)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 6. Payments Table
-- ----------------------------------------------------------------------------
CREATE TABLE Payments (
    payment_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    payment_date DATETIME NULL,
    amount DECIMAL(10,2) NOT NULL,
    payment_method VARCHAR(30) NOT NULL,
    payment_status VARCHAR(20) NOT NULL DEFAULT 'Pending',
    transaction_reference VARCHAR(100) NULL UNIQUE,
    CONSTRAINT fk_payments_order
        FOREIGN KEY (order_id) REFERENCES Orders(order_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_payment_amount_pos CHECK (amount > 0.00),
    CONSTRAINT chk_payment_status_valid CHECK (payment_status IN ('Pending', 'Successful', 'Failed', 'Refunded')),
    CONSTRAINT chk_payment_method_not_blank CHECK (CHAR_LENGTH(TRIM(payment_method)) > 0)
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 7. Shipments Table
-- ----------------------------------------------------------------------------
CREATE TABLE Shipments (
    shipment_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    courier_name VARCHAR(100) NULL,
    tracking_number VARCHAR(100) NULL UNIQUE,
    shipped_at DATETIME NULL,
    delivered_at DATETIME NULL,
    shipment_status VARCHAR(30) NOT NULL DEFAULT 'Pending',
    CONSTRAINT fk_shipments_order
        FOREIGN KEY (order_id) REFERENCES Orders(order_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_shipment_status_valid CHECK (shipment_status IN ('Pending', 'Shipped', 'In Transit', 'Delivered', 'Returned')),
    CONSTRAINT chk_shipment_dates_order CHECK (
        delivered_at IS NULL OR shipped_at IS NULL OR delivered_at >= shipped_at
    )
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- 8. Returns Table
-- Linked to Order_Items via composite foreign key (order_id, product_id).
-- ----------------------------------------------------------------------------
CREATE TABLE Returns (
    return_id INT AUTO_INCREMENT PRIMARY KEY,
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    return_quantity INT NOT NULL,
    return_date DATE NOT NULL,
    reason VARCHAR(255) NOT NULL,
    return_status VARCHAR(30) NOT NULL DEFAULT 'Requested',
    CONSTRAINT fk_returns_order_item
        FOREIGN KEY (order_id, product_id) REFERENCES Order_Items(order_id, product_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT,
    CONSTRAINT chk_return_qty_pos CHECK (return_quantity > 0),
    CONSTRAINT chk_return_reason_not_blank CHECK (CHAR_LENGTH(TRIM(reason)) > 0),
    CONSTRAINT chk_return_status_valid CHECK (return_status IN ('Requested', 'Approved', 'Rejected', 'Completed'))
) ENGINE=InnoDB;

-- ----------------------------------------------------------------------------
-- Triggers for Cumulative Return Quantity Validation & Non-Rejected Return Cap
-- Enforces Business Rule 13: total non-rejected returned quantity cannot exceed
-- originally purchased quantity in Order_Items.
-- ----------------------------------------------------------------------------
DELIMITER //

CREATE TRIGGER trg_returns_before_insert
BEFORE INSERT ON Returns
FOR EACH ROW
BEGIN
    DECLARE v_purchased_qty INT DEFAULT NULL;
    DECLARE v_existing_return_qty INT DEFAULT 0;

    SELECT quantity INTO v_purchased_qty
    FROM Order_Items
    WHERE order_id = NEW.order_id AND product_id = NEW.product_id;

    IF v_purchased_qty IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot return product that does not belong to the specified order.';
    END IF;

    IF NEW.return_status <> 'Rejected' THEN
        SELECT COALESCE(SUM(return_quantity), 0) INTO v_existing_return_qty
        FROM Returns
        WHERE order_id = NEW.order_id
          AND product_id = NEW.product_id
          AND return_status <> 'Rejected';

        IF (v_existing_return_qty + NEW.return_quantity) > v_purchased_qty THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Cumulative return quantity exceeds originally purchased quantity.';
        END IF;
    END IF;
END//

CREATE TRIGGER trg_returns_before_update
BEFORE UPDATE ON Returns
FOR EACH ROW
BEGIN
    DECLARE v_purchased_qty INT DEFAULT NULL;
    DECLARE v_existing_return_qty INT DEFAULT 0;

    SELECT quantity INTO v_purchased_qty
    FROM Order_Items
    WHERE order_id = NEW.order_id AND product_id = NEW.product_id;

    IF v_purchased_qty IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot return product that does not belong to the specified order.';
    END IF;

    IF NEW.return_status <> 'Rejected' THEN
        SELECT COALESCE(SUM(return_quantity), 0) INTO v_existing_return_qty
        FROM Returns
        WHERE order_id = NEW.order_id
          AND product_id = NEW.product_id
          AND return_id <> NEW.return_id
          AND return_status <> 'Rejected';

        IF (v_existing_return_qty + NEW.return_quantity) > v_purchased_qty THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Updated cumulative return quantity exceeds originally purchased quantity.';
        END IF;
    END IF;
END//

DELIMITER ;

-- ============================================================================
-- SAMPLE DATA POPULATION
-- Counts:
--   Customers: 22 (>= 20)
--   Categories: 6 (>= 5)
--   Products: 32 (>= 30)
--   Orders: 42 (>= 40)
--   Order_Items: 68 (>= 60)
--   Payments: 44 (>= 40)
--   Shipments: 28 (>= 25)
--   Returns: 12 (>= 10)
-- ============================================================================

INSERT INTO Customers (customer_name, email, phone, city, registration_date) VALUES
('Aarav Sharma', 'aarav.sharma@example.com', '9811100001', 'Delhi', '2025-11-05'),
('Priya Verma', 'priya.verma@example.com', '9811100002', 'Chandigarh', '2025-11-12'),
('Rohan Mehta', 'rohan.mehta@example.com', '9811100003', 'Mumbai', '2025-12-01'),
('Ananya Nair', 'ananya.nair@example.com', '9811100004', 'Bengaluru', '2025-12-14'),
('Vikram Singh', 'vikram.singh@example.com', '9811100005', 'Jaipur', '2026-01-08'),
('Sneha Kulkarni', 'sneha.kulkarni@example.com', '9811100006', 'Pune', '2026-01-19'),
('Karan Malhotra', 'karan.malhotra@example.com', '9811100007', 'Patiala', '2026-02-03'),
('Divya Iyer', 'divya.iyer@example.com', '9811100008', 'Chennai', '2026-02-15'),
('Siddharth Joshi', 'siddharth.joshi@example.com', '9811100009', 'Amritsar', '2026-03-02'),
('Meera Chatterjee', 'meera.chatterjee@example.com', '9811100010', 'Kolkata', '2026-03-18'),
('Arjun Kapoor', 'arjun.kapoor@example.com', '9811100011', 'Hyderabad', '2026-04-04'),
('Neha Gupta', 'neha.gupta@example.com', '9811100012', 'Lucknow', '2026-04-21'),
('Aditya Rao', 'aditya.rao@example.com', '9811100013', 'Ahmedabad', '2026-05-09'),
('Pooja Deshmukh', 'pooja.deshmukh@example.com', '9811100014', 'Nagpur', '2026-05-27'),
('Harshvardhan Roy', 'harsh.roy@example.com', '9811100015', 'Darbhanga', '2026-06-11'),
('Kavita Menon', 'kavita.menon@example.com', '9811100016', 'Kochi', '2026-06-28'),
('Nikhil Bansal', 'nikhil.bansal@example.com', '9811100017', 'Roorkee', '2026-07-15'),
('Ritu Saxena', 'ritu.saxena@example.com', '9811100018', 'Ayodhya', '2026-08-02'),
('Manish Tiwari', 'manish.tiwari@example.com', '9811100019', 'Varanasi', '2026-08-20'),
('Swati Pillai', NULL, '9811100020', 'Mysuru', '2026-09-05'),
('Deepak Yadav', 'deepak.yadav@example.com', '9811100021', 'Gurugram', '2026-09-18'),
('Tanvi Jain', NULL, '9811100022', 'Indore', '2026-10-01');

INSERT INTO Categories (category_name, description) VALUES
('Electronics', 'Smartphones, audio gear, peripherals, and smart devices'),
('Books', 'Technical, fiction, business, and academic titles'),
('Accessories', 'Backpacks, cables, sleeves, and everyday carry gear'),
('Home Appliances', 'Kitchen appliances, air purifiers, and home utility devices'),
('Fitness & Sports', 'Training accessories, bottles, mats, and sports gear'),
('Stationery & Desk', 'Notebooks, desk organizers, lamps, and workspace essentials');

INSERT INTO Products (product_name, category_id, price, stock, reorder_level, is_active) VALUES
('Wireless Noise-Canceling Headphones', 1, 4499.00, 28, 10, TRUE),
('USB-C GaN 65W Fast Charger', 1, 1799.00, 4, 10, TRUE),
('Mechanical Tactile Keyboard', 1, 3299.00, 19, 8, TRUE),
('Portable Bluetooth Speaker', 1, 2199.00, 10, 10, TRUE),
('1080p Webcam with Autofocus', 1, 2599.00, 15, 6, TRUE),
('Ergonomic Wireless Mouse', 1, 1299.00, 34, 12, TRUE),
('Smart LED Desk Lamp', 1, 1899.00, 3, 12, TRUE),
('20000mAh Power Bank', 1, 2299.00, 22, 10, TRUE),
('Legacy MP3 Mini Player', 1, 999.00, 0, 5, FALSE),
('Database Systems Concepts (Hardcover)', 2, 1150.00, 25, 8, TRUE),
('Clean Code & Architecture Guide', 2, 899.00, 2, 8, TRUE),
('The Pragmatic Programmer Notes', 2, 950.00, 18, 6, TRUE),
('Modern Operating Systems Edition', 2, 1250.00, 14, 5, TRUE),
('Sci-Fi Anthology Box Set', 2, 1499.00, 8, 8, TRUE),
('Everyday Algorithms Pocketbook', 2, 699.00, 27, 10, TRUE),
('World History Illustrated', 2, 1099.00, 12, 5, TRUE),
('Out-of-Print Finance Almanac', 2, 799.00, 0, 5, FALSE),
('Waterproof 15.6-inch Laptop Backpack', 3, 1699.00, 30, 10, TRUE),
('Braided USB-C to C Cable (2m)', 3, 499.00, 45, 15, TRUE),
('Padded Tech Organizer Pouch', 3, 899.00, 5, 10, TRUE),
('Minimalist Leather Card Wallet', 3, 749.00, 20, 8, TRUE),
('Aluminum Laptop Stand Riser', 3, 1399.00, 16, 7, TRUE),
('Magnetic Cable Clips (Set of 6)', 3, 349.00, 38, 12, TRUE),
('Discontinued Canvas Messenger Bag', 3, 1899.00, 11, 5, FALSE),
('Electric Gooseneck Kettle 1.2L', 4, 2499.00, 17, 6, TRUE),
('Compact Countertop Air Fryer', 4, 4999.00, 1, 6, TRUE),
('Handheld Garment Steamer', 4, 1999.00, 13, 5, TRUE),
('Digital Kitchen Weighing Scale', 4, 699.00, 24, 8, TRUE),
('Old Model Drip Coffee Maker', 4, 2799.00, 0, 4, FALSE),
('Insulated Stainless Flask 1L', 5, 999.00, 29, 10, TRUE),
('Non-Slip Yoga Exercise Mat', 5, 1199.00, 16, 6, TRUE),
('A5 Dotted Hardcover Notebook', 6, 399.00, 40, 12, TRUE);

INSERT INTO Orders (customer_id, order_date, status, shipping_fee, discount_amount) VALUES
(1, '2026-01-15 10:20:00', 'Delivered', 0.00, 200.00),
(1, '2026-02-18 14:05:00', 'Delivered', 79.00, 0.00),
(1, '2026-04-10 16:40:00', 'Delivered', 0.00, 300.00),
(2, '2026-01-22 11:15:00', 'Delivered', 59.00, 100.00),
(2, '2026-03-14 09:50:00', 'Cancelled', 0.00, 0.00),
(3, '2026-01-29 18:10:00', 'Delivered', 0.00, 500.00),
(3, '2026-03-25 13:30:00', 'Delivered', 79.00, 150.00),
(4, '2026-02-05 15:00:00', 'Delivered', 0.00, 250.00),
(4, '2026-05-12 12:25:00', 'Shipped', 79.00, 0.00),
(5, '2026-02-14 17:45:00', 'Delivered', 59.00, 100.00),
(5, '2026-06-03 10:10:00', 'Pending', 79.00, 0.00),
(6, '2026-02-26 09:30:00', 'Delivered', 0.00, 150.00),
(6, '2026-04-19 19:20:00', 'Delivered', 0.00, 200.00),
(7, '2026-03-07 14:15:00', 'Delivered', 79.00, 0.00),
(7, '2026-07-11 11:40:00', 'Cancelled', 0.00, 0.00),
(8, '2026-03-19 16:05:00', 'Delivered', 0.00, 400.00),
(8, '2026-08-22 15:50:00', 'Delivered', 59.00, 100.00),
(9, '2026-04-02 10:00:00', 'Delivered', 0.00, 100.00),
(9, '2026-09-09 13:15:00', 'Confirmed', 79.00, 0.00),
(10, '2026-04-15 18:35:00', 'Delivered', 59.00, 0.00),
(10, '2026-06-21 09:45:00', 'Delivered', 0.00, 250.00),
(11, '2026-05-03 11:20:00', 'Delivered', 0.00, 300.00),
(11, '2026-07-28 17:10:00', 'Delivered', 79.00, 100.00),
(12, '2026-05-18 14:50:00', 'Cancelled', 0.00, 0.00),
(12, '2026-08-05 12:05:00', 'Delivered', 0.00, 150.00),
(13, '2026-06-09 16:30:00', 'Delivered', 59.00, 0.00),
(13, '2026-09-14 10:25:00', 'Delivered', 0.00, 200.00),
(14, '2026-06-27 19:00:00', 'Shipped', 79.00, 50.00),
(14, '2026-10-02 11:55:00', 'Delivered', 0.00, 100.00),
(15, '2026-07-04 15:40:00', 'Delivered', 0.00, 250.00),
(15, '2026-08-19 09:15:00', 'Delivered', 59.00, 0.00),
(16, '2026-07-19 13:20:00', 'Pending', 79.00, 0.00),
(16, '2026-09-25 17:05:00', 'Delivered', 0.00, 150.00),
(17, '2026-08-11 10:45:00', 'Delivered', 0.00, 200.00),
(17, '2026-10-14 16:15:00', 'Cancelled', 0.00, 0.00),
(18, '2026-08-29 12:30:00', 'Delivered', 59.00, 0.00),
(18, '2026-10-27 14:45:00', 'Delivered', 0.00, 300.00),
(1, '2026-09-30 18:10:00', 'Confirmed', 79.00, 100.00),
(3, '2026-10-08 09:50:00', 'Delivered', 0.00, 250.00),
(6, '2026-10-19 15:25:00', 'Delivered', 59.00, 100.00),
(8, '2026-10-29 11:05:00', 'Pending', 79.00, 0.00),
(10, '2026-11-02 16:50:00', 'Delivered', 0.00, 200.00);

INSERT INTO Order_Items (order_id, product_id, quantity, unit_price) VALUES
(1, 1, 1, 4499.00),
(1, 19, 2, 499.00),
(2, 10, 1, 1150.00),
(3, 3, 1, 3299.00),
(3, 6, 1, 1299.00),
(3, 22, 1, 1399.00),
(4, 18, 1, 1699.00),
(4, 21, 1, 749.00),
(5, 2, 1, 1799.00),
(6, 26, 1, 4999.00),
(6, 25, 1, 2499.00),
(7, 11, 2, 899.00),
(7, 15, 1, 699.00),
(8, 4, 1, 2199.00),
(8, 20, 2, 899.00),
(9, 5, 1, 2599.00),
(10, 12, 1, 950.00),
(10, 23, 2, 349.00),
(11, 8, 1, 2299.00),
(12, 13, 1, 1250.00),
(12, 16, 1, 1099.00),
(13, 1, 1, 4499.00),
(13, 18, 1, 1699.00),
(14, 27, 1, 1999.00),
(15, 7, 1, 1899.00),
(16, 3, 1, 3299.00),
(16, 19, 3, 499.00),
(17, 14, 1, 1499.00),
(17, 21, 1, 749.00),
(18, 6, 2, 1299.00),
(19, 2, 1, 1799.00),
(19, 22, 1, 1399.00),
(20, 28, 2, 699.00),
(21, 5, 1, 2599.00),
(21, 8, 1, 2299.00),
(22, 26, 1, 4999.00),
(22, 20, 1, 899.00),
(23, 10, 2, 1150.00),
(23, 12, 1, 950.00),
(24, 4, 1, 2199.00),
(25, 25, 1, 2499.00),
(25, 23, 2, 349.00),
(26, 15, 2, 699.00),
(27, 1, 1, 4499.00),
(27, 6, 1, 1299.00),
(28, 13, 1, 1250.00),
(28, 19, 2, 499.00),
(29, 27, 1, 1999.00),
(29, 28, 1, 699.00),
(30, 3, 1, 3299.00),
(30, 18, 1, 1699.00),
(31, 11, 1, 899.00),
(31, 16, 1, 1099.00),
(32, 7, 1, 1899.00),
(33, 8, 1, 2299.00),
(33, 21, 1, 749.00),
(34, 14, 1, 1499.00),
(34, 22, 1, 1399.00),
(35, 20, 1, 899.00),
(36, 10, 1, 1150.00),
(36, 15, 2, 699.00),
(37, 26, 1, 4999.00),
(38, 5, 1, 2599.00),
(39, 1, 1, 4499.00),
(40, 12, 2, 950.00),
(41, 2, 1, 1799.00),
(42, 25, 1, 2499.00),
(42, 18, 1, 1699.00);

INSERT INTO Payments (order_id, payment_date, amount, payment_method, payment_status, transaction_reference) VALUES
(1, '2026-01-15 10:22:00', 5297.00, 'UPI', 'Successful', 'TXN-1001-A'),
(2, '2026-02-18 14:08:00', 1229.00, 'Credit Card', 'Successful', 'TXN-1002-A'),
(3, '2026-04-10 16:42:00', 5697.00, 'UPI', 'Successful', 'TXN-1003-A'),
(4, '2026-01-22 11:18:00', 2407.00, 'Debit Card', 'Successful', 'TXN-1004-A'),
(5, '2026-03-14 09:52:00', 1799.00, 'UPI', 'Failed', 'TXN-1005-A'),
(6, '2026-01-29 18:12:00', 6998.00, 'Credit Card', 'Successful', 'TXN-1006-A'),
(7, '2026-03-25 13:32:00', 2425.00, 'UPI', 'Successful', 'TXN-1007-A'),
(8, '2026-02-05 15:03:00', 3747.00, 'Net Banking', 'Successful', 'TXN-1008-A'),
(9, '2026-05-12 12:28:00', 2678.00, 'UPI', 'Successful', 'TXN-1009-A'),
(10, '2026-02-14 17:48:00', 1707.00, 'Debit Card', 'Successful', 'TXN-1010-A'),
(11, NULL, 2378.00, 'UPI', 'Pending', 'TXN-1011-A'),
(12, '2026-02-26 09:33:00', 2199.00, 'Credit Card', 'Successful', 'TXN-1012-A'),
(13, '2026-04-19 19:22:00', 5998.00, 'UPI', 'Successful', 'TXN-1013-A'),
(14, '2026-03-07 14:18:00', 2078.00, 'UPI', 'Successful', 'TXN-1014-A'),
(15, '2026-07-11 11:42:00', 1899.00, 'Credit Card', 'Failed', 'TXN-1015-A'),
(16, '2026-03-19 16:08:00', 4396.00, 'UPI', 'Successful', 'TXN-1016-A'),
(17, '2026-08-22 15:52:00', 2207.00, 'Debit Card', 'Successful', 'TXN-1017-A'),
(18, '2026-04-02 10:03:00', 2498.00, 'UPI', 'Successful', 'TXN-1018-A'),
(19, '2026-09-09 13:16:00', 3277.00, 'Credit Card', 'Failed', 'TXN-1019-A'),
(19, '2026-09-09 13:20:00', 3277.00, 'UPI', 'Successful', 'TXN-1019-B'),
(20, '2026-04-15 18:38:00', 1457.00, 'Cash on Delivery', 'Successful', 'TXN-1020-A'),
(21, '2026-06-21 09:48:00', 4648.00, 'Credit Card', 'Successful', 'TXN-1021-A'),
(22, '2026-05-03 11:24:00', 5598.00, 'UPI', 'Successful', 'TXN-1022-A'),
(23, '2026-07-28 17:13:00', 3229.00, 'Debit Card', 'Successful', 'TXN-1023-A'),
(24, '2026-05-18 14:52:00', 2199.00, 'UPI', 'Failed', 'TXN-1024-A'),
(24, NULL, 2199.00, 'UPI', 'Pending', 'TXN-1024-B'),
(25, '2026-08-05 12:08:00', 3047.00, 'UPI', 'Successful', 'TXN-1025-A'),
(26, '2026-06-09 16:33:00', 1457.00, 'Credit Card', 'Successful', 'TXN-1026-A'),
(27, '2026-09-14 10:28:00', 5598.00, 'UPI', 'Successful', 'TXN-1027-A'),
(28, '2026-06-27 19:03:00', 2277.00, 'Net Banking', 'Successful', 'TXN-1028-A'),
(29, '2026-10-02 11:58:00', 2598.00, 'UPI', 'Successful', 'TXN-1029-A'),
(30, '2026-07-04 15:43:00', 4748.00, 'Credit Card', 'Successful', 'TXN-1030-A'),
(31, '2026-08-19 09:18:00', 2057.00, 'UPI', 'Successful', 'TXN-1031-A'),
(32, NULL, 1978.00, 'Credit Card', 'Pending', 'TXN-1032-A'),
(33, '2026-09-25 17:08:00', 2898.00, 'UPI', 'Successful', 'TXN-1033-A'),
(34, '2026-08-11 10:48:00', 2698.00, 'Debit Card', 'Successful', 'TXN-1034-A'),
(35, '2026-10-14 16:18:00', 899.00, 'UPI', 'Refunded', 'TXN-1035-A'),
(36, '2026-08-29 12:33:00', 2607.00, 'UPI', 'Successful', 'TXN-1036-A'),
(37, '2026-10-27 14:48:00', 4699.00, 'Credit Card', 'Successful', 'TXN-1037-A'),
(38, '2026-09-30 18:12:00', 2578.00, 'UPI', 'Failed', 'TXN-1038-A'),
(38, NULL, 2578.00, 'UPI', 'Pending', 'TXN-1038-B'),
(39, '2026-10-08 09:53:00', 4249.00, 'UPI', 'Successful', 'TXN-1039-A'),
(40, '2026-10-19 15:28:00', 1859.00, 'Credit Card', 'Successful', 'TXN-1040-A'),
(42, '2026-11-02 16:53:00', 3998.00, 'UPI', 'Successful', 'TXN-1042-A');

INSERT INTO Shipments (order_id, courier_name, tracking_number, shipped_at, delivered_at, shipment_status) VALUES
(1, 'BlueDart', 'TRK-SHP-001', '2026-01-16 09:00:00', '2026-01-19 16:30:00', 'Delivered'),
(2, 'Delhivery', 'TRK-SHP-002', '2026-02-19 10:15:00', '2026-02-22 14:20:00', 'Delivered'),
(3, 'BlueDart', 'TRK-SHP-003', '2026-04-11 08:45:00', '2026-04-14 17:10:00', 'Delivered'),
(4, 'DTDC', 'TRK-SHP-004', '2026-01-23 11:00:00', '2026-01-27 15:00:00', 'Delivered'),
(6, 'BlueDart', 'TRK-SHP-006', '2026-01-30 09:30:00', '2026-02-03 18:00:00', 'Delivered'),
(7, 'Delhivery', 'TRK-SHP-007', '2026-03-26 12:00:00', '2026-03-29 13:45:00', 'Delivered'),
(8, 'Ecom Express', 'TRK-SHP-008', '2026-02-06 10:20:00', '2026-02-09 16:10:00', 'Delivered'),
(9, 'BlueDart', 'TRK-SHP-009', '2026-05-13 14:00:00', NULL, 'In Transit'),
(10, 'DTDC', 'TRK-SHP-010', '2026-02-15 09:40:00', '2026-02-18 12:50:00', 'Delivered'),
(12, 'Delhivery', 'TRK-SHP-012', '2026-02-27 11:10:00', '2026-03-02 17:25:00', 'Delivered'),
(13, 'BlueDart', 'TRK-SHP-013', '2026-04-20 10:00:00', '2026-04-23 15:30:00', 'Delivered'),
(14, 'Ecom Express', 'TRK-SHP-014', '2026-03-08 13:20:00', '2026-03-11 16:40:00', 'Delivered'),
(16, 'BlueDart', 'TRK-SHP-016', '2026-03-20 09:15:00', '2026-03-23 14:05:00', 'Delivered'),
(17, 'Delhivery', 'TRK-SHP-017', '2026-08-23 10:45:00', '2026-08-26 18:15:00', 'Delivered'),
(18, 'DTDC', 'TRK-SHP-018', '2026-04-03 11:30:00', '2026-04-06 15:20:00', 'Delivered'),
(20, 'Ecom Express', 'TRK-SHP-020', '2026-04-16 09:50:00', '2026-04-19 12:10:00', 'Delivered'),
(21, 'BlueDart', 'TRK-SHP-021', '2026-06-22 10:10:00', '2026-06-25 16:00:00', 'Delivered'),
(22, 'Delhivery', 'TRK-SHP-022', '2026-05-04 14:30:00', '2026-05-07 17:45:00', 'Delivered'),
(23, 'BlueDart', 'TRK-SHP-023', '2026-07-29 09:20:00', '2026-08-01 13:50:00', 'Delivered'),
(25, 'DTDC', 'TRK-SHP-025', '2026-08-06 11:05:00', '2026-08-09 16:35:00', 'Delivered'),
(26, 'Delhivery', 'TRK-SHP-026', '2026-06-10 10:40:00', '2026-06-13 15:15:00', 'Delivered'),
(27, 'BlueDart', 'TRK-SHP-027', '2026-09-15 12:15:00', '2026-09-18 14:30:00', 'Delivered'),
(28, 'Ecom Express', 'TRK-SHP-028', '2026-06-28 09:35:00', NULL, 'Shipped'),
(29, 'BlueDart', 'TRK-SHP-029', '2026-10-03 10:00:00', '2026-10-06 17:00:00', 'Returned'),
(30, 'Delhivery', 'TRK-SHP-030', '2026-07-05 11:25:00', '2026-07-08 16:20:00', 'Delivered'),
(31, 'DTDC', 'TRK-SHP-031', '2026-08-20 09:10:00', '2026-08-23 13:40:00', 'Delivered'),
(33, 'BlueDart', 'TRK-SHP-033', '2026-09-26 14:20:00', '2026-09-29 18:10:00', 'Delivered'),
(11, 'Delhivery', 'TRK-SHP-011', NULL, NULL, 'Pending');

INSERT INTO Returns (order_id, product_id, return_quantity, return_date, reason, return_status) VALUES
(1, 19, 1, '2026-01-22', 'Cable length shorter than expected', 'Completed'),
(3, 6, 1, '2026-04-17', 'Prefer different ergonomic grip', 'Completed'),
(4, 21, 1, '2026-01-30', 'Minor stitching defect', 'Approved'),
(6, 25, 1, '2026-02-06', 'Duplicate gift purchase', 'Completed'),
(7, 11, 1, '2026-04-02', 'Damaged corner during transit', 'Completed'),
(8, 20, 1, '2026-02-12', 'Zipper stiff on pouch', 'Requested'),
(10, 23, 1, '2026-02-21', 'Changed mind after setup', 'Rejected'),
(12, 16, 1, '2026-03-05', 'Received wrong edition cover', 'Completed'),
(13, 18, 1, '2026-04-26', 'Size too large for laptop', 'Approved'),
(16, 19, 1, '2026-03-26', 'Extra cable not needed', 'Requested'),
(18, 6, 1, '2026-04-09', 'Scroll wheel noise', 'Completed'),
(22, 20, 1, '2026-05-10', 'Color shade mismatch', 'Completed');
