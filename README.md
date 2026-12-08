# ShopSphere — E-Commerce Order & Inventory Management System

**Course:** Database Management System (`24CSE0209`) — Semester-III (Batch-2025)  
**Institution:** Department of Computer Science & Engineering, Chitkara University Institute of Engineering & Technology, Punjab  
**Group:** `G-13`  
**Supervised By:** Mr. Anmol Saxena  

## Team Members
| Name | Roll Number |
|---|---|
| Dhruv Gandhi | `2510990638` |
| Akshay Anand | `2510990557` |
| Saiyam Arora | `2510990599` |
| Soumay Dadwal | `2510990538` |

---

## Project Overview
ShopSphere is a relational MySQL 8.0 database system designed to manage e-commerce **customers, categories, products, orders, order items, payments, shipments, and returns** in a normalized schema (1NF → 2NF → 3NF → BCNF).

![ShopSphere ER Diagram](03_ER_Diagram.png)

## Repository Contents
| File | Description |
|---|---|
| `01_schema_and_data.sql` | Creates `shopsphere` database, all 8 tables, integrity constraints, return-validation triggers, and sample dataset. |
| `02_business_queries.sql` | 30 analytical SQL tasks (`ALTER`, `DML`, `DQL`, `GROUP BY`/`HAVING`, `JOIN`s, CTEs, subqueries, `vw_order_summary`, set operations, and `GRANT`/`REVOKE`). |
| `03_testing.sql` | 10 data integrity & boundary validation test scenarios (`TC-01` to `TC-10` + trigger over-return check). |
| `04_procedural_sql_rubric.sql` | Procedural SQL use cases: Stored Function (`fn_get_order_net_total`), Stored Procedure with transaction & exception handler (`sp_place_order_item`), and Cursor (`sp_generate_reorder_alerts`). |
| `03_ER_Diagram.png` | Conceptual Entity-Relationship diagram for all 8 entities and cardinalities. |
| `ShopSphere_Chitkara_Project_Report.docx` | Editable Word report formatted per Chitkara University documentation guidelines. |
| `ShopSphere_Chitkara_Project_Report.pdf` | PDF version of the Chitkara project report. |
| `ShopSphere_DBMS_Project_Assignment.pdf` | Reference DBMS project assignment specification. |

## How to Run in MySQL Workbench
1. Open **MySQL Workbench 8.0** and connect to your local MySQL server.
2. Execute `01_schema_and_data.sql` completely to create the `shopsphere` database, triggers, and sample rows.
3. Execute `02_business_queries.sql` and `04_procedural_sql_rubric.sql` to run all reporting queries, views, functions, procedures, and cursors.
4. Run statements in `03_testing.sql` individually (Part A statements intentionally trigger constraint/trigger errors to verify data integrity).
