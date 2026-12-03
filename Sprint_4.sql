-- Nivel 1

-- Ejercicio 1

SELECT t.*, c.country
FROM `sprint3-analytics-bmancini.sprint3_silver.companies_clean` AS c
JOIN `sprint3-analytics-bmancini.sprint3_silver.transactions_clean` AS t
ON c.company_id=t.business_id
WHERE c.country="Germany" AND DATE(t.timestamp)='2022-03-12';

-- Ejercicio 2

CREATE OR REPLACE TABLE `sprint3-analytics-bmancini.sprint3_silver.transactions_recent` AS
SELECT 
  * EXCEPT(timestamp), 
  TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL CAST(RAND() * 50 AS INT64) DAY) AS timestamp
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean`;

CREATE OR REPLACE TABLE `sprint3-analytics-bmancini.sprint3_gold.fact_transactions_optimized`
PARTITION BY DATE(timestamp)
CLUSTER BY business_id
AS
SELECT *
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_recent`;

-- Ejercicio 3

SELECT *
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_recent`
WHERE DATE(timestamp) >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY);

SELECT *
FROM `sprint3-analytics-bmancini.sprint3_gold.fact_transactions_optimized`
WHERE DATE(timestamp) >= DATE_SUB(CURRENT_DATE(), INTERVAL 30 DAY);

-- Ejercicio 4

CREATE MATERIALIZED VIEW `sprint3-analytics-bmancini.sprint3_gold.mv_daily_sales` AS
SELECT DATE(timestamp) AS sale_date, SUM(amount) AS total_sales
FROM `sprint3-analytics-bmancini.sprint3_gold.fact_transactions_optimized`
WHERE declined=0
GROUP BY sale_date;

SELECT *
FROM `sprint3-analytics-bmancini.sprint3_gold.mv_daily_sales`
ORDER BY sale_date;

-- Nivel 2

-- Ejercicio 1

WITH VIP_Stats AS (
SELECT user_id, SUM(amount) AS total_gastat, COUNT(transaction_id) AS num_compres, ROUND(AVG(amount), 2) AS tiquet_mig, MAX(amount) AS max_compra
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean`
WHERE declined=0
GROUP BY user_id
HAVING SUM(amount)>500
)
SELECT v.user_id, CONCAT(uc.name, ' ' , uc.surname) AS nom_complet, uc.email, v.num_compres, v.tiquet_mig, v.max_compra, v.total_gastat
FROM VIP_Stats AS v
JOIN `sprint3-analytics-bmancini.sprint3_silver.users_combined` AS uc
ON v.user_id=uc.user_id
ORDER BY v.total_gastat DESC;

-- Ejercicio 2

WITH velocidad_ventas_diarias AS (
SELECT 
	sale_date AS Data,
  ROUND(total_sales, 2) AS Vendes_Avui,
  ROUND(LAG(total_sales) OVER (ORDER BY sale_date), 2) AS Vendes_Ahir 
FROM `sprint3-analytics-bmancini.sprint3_gold.mv_daily_sales`
)
SELECT Data, Vendes_Avui, Vendes_Ahir, ROUND(SAFE_DIVIDE(Vendes_Ahir - Vendes_Avui, Vendes_Ahir) * 100, 2) AS Diff_Percentual 
FROM velocidad_ventas_diarias
ORDER BY Data;

-- Ejercicio 3

SELECT 
	sale_date AS Data, 
	ROUND(total_sales, 2) AS Vendes_Avui,
	ROUND(
		SUM(total_sales) OVER (
        PARTITION BY EXTRACT (YEAR FROM sale_date) 
        ORDER BY sale_date
		    ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
	, 2) AS Vendes_Acumulades_YTD
FROM `sprint3-analytics-bmancini.sprint3_gold.mv_daily_sales`
ORDER BY Data;

-- Ejercicio 4

WITH regalo_premium AS (
	SELECT 
		user_id,   
		timestamp AS Data, 
		ROW_NUMBER() OVER (PARTITION BY user_id ORDER BY timestamp) AS rn,
		ROUND(AVG(amount) OVER (PARTITION BY user_id ORDER BY timestamp ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 2) AS media_compras, 
		amount AS amount_tercera
	FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean`
	WHERE declined=0
	QUALIFY rn = 3)
SELECT rp.user_id, CONCAT(uc.name, ' ', uc.surname) AS nom_complet, uc.email, rp.Data, rp.amount_tercera, rp.media_compras
FROM regalo_premium AS rp
JOIN `sprint3-analytics-bmancini.sprint3_silver.users_combined` AS uc
ON rp.user_id=uc.user_id
ORDER BY Data;

-- Nivel 3

-- Ejercicio 1

CREATE OR REPLACE TABLE `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat` AS
SELECT 
	t.transaction_id, 
	t.timestamp AS Data, 
	t.amount AS total_ticket, 
	up AS product_sku, 
	p.name AS product_name, 
	p.price AS product_price, 
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean` AS t
CROSS JOIN UNNEST(t.product_ids) AS up
JOIN `sprint3-analytics-bmancini.sprint3_silver.products_clean` AS p
ON up=p.product_id
WHERE declined = 0
ORDER BY Data DESC;

SELECT * FROM `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat` LIMIT 20;

-- Ejercicio 2

SELECT product_name, COUNT(*) AS unidades_vendidas
FROM `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat`
GROUP BY product_name
ORDER BY unidades_vendidas DESC
LIMIT 5;

-- Ejercicio 3

-- se crea la función
CREATE OR REPLACE FUNCTION sprint3_gold.calculate_tax(amount FLOAT64, tax_rate FLOAT64)
RETURNS FLOAT64
AS (ROUND(amount * (1 + tax_rate), 2));

-- aplicación directa IVA 0.21

CREATE OR REPLACE TABLE `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat` AS
SELECT 
	t.transaction_id, 
	t.timestamp AS Data, 
	t.amount AS total_ticket, 
	up AS product_sku, 
	p.name AS product_name, 
	p.price AS product_price, 
    sprint3_gold.calculate_tax(p.price, 0.21) AS product_price_tax_inc
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean` AS t
CROSS JOIN UNNEST(t.product_ids) AS up
JOIN `sprint3-analytics-bmancini.sprint3_silver.products_clean` AS p
ON up=p.product_id
WHERE declined = 0
ORDER BY Data DESC;

SELECT * FROM `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat` LIMIT 20;

-- solución dinámica

-- combinaciones únicas de país y año

SELECT DISTINCT c.country, EXTRACT(YEAR FROM t.timestamp) AS year
FROM `sprint3-analytics-bmancini.sprint3_silver.companies_clean` AS c
JOIN `sprint3-analytics-bmancini.sprint3_silver.transactions_clean` AS t
ON c.company_id = t.business_id
ORDER BY c.country, year;

-- compruebo

SELECT * FROM sprint3_gold.tax_rates ORDER BY country, year;

-- creación de una nueva tabla dim_transactions_flat_taxrates_dinamica 

CREATE OR REPLACE TABLE `sprint3-analytics-bmancini.sprint3_gold.dim_transactions_flat_taxrates_dinamica` AS
SELECT 
	t.transaction_id, 
	t.timestamp AS Data, 
	t.amount AS total_ticket, 
	up AS product_sku, 
	p.name AS product_name, 
	p.price AS product_price, 
    sprint3_gold.calculate_tax(p.price, r.tax_rate) AS product_price_tax_inc
FROM `sprint3-analytics-bmancini.sprint3_silver.transactions_clean` AS t
CROSS JOIN UNNEST(t.product_ids) AS up
JOIN `sprint3-analytics-bmancini.sprint3_silver.products_clean` AS p
ON up=p.product_id
JOIN `sprint3-analytics-bmancini.sprint3_silver.companies_clean` AS c
ON t.business_id=c.company_id 
JOIN `sprint3-analytics-bmancini.sprint3_gold.tax_rates` AS r
ON c.country=r.country AND EXTRACT(YEAR FROM t.timestamp) = r.year
WHERE declined=0
ORDER BY Data DESC;

