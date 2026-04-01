create database customers_transactions;
update customers SET Gender=Null where Gender = '';
 
 update customers SET Age=Null where Age = '';
 alter table customers Modify Age int Null;
 
 select * from customers; 
  select * from transactions;
 create table transactions
 (date_new DATE,
 Id_check INT,
 ID_client INT,
 Count_products DECIMAL(10,3),
 Sum_payment decimal(10,2));
 
LOAD DATA INFILE "C:\\ProgramData\\MySQL\\MySQL Server 8.0\\Uploads\\transactions_final.csv.csv"
INTO TABLE TRANSACTIONS
FIELDS TERMINATED BY ','
LINES TERMINATED BY '\n'
IGNORE 1 ROWS;

SHOW variables LIKE 'secure_file_priv';

  select * from transactions;
  
  #1 
  
  -- 1. Создаем временную таблицу для клиентов с покупками каждый месяц
WITH MonthlyActivity AS (
    SELECT 
        ID_client, 
        DATE_FORMAT(date_new, '%Y-%m-01') AS month_start,
        SUM(Sum_payment) AS monthly_revenue,
        COUNT(Id_check) AS monthly_ops,
        COUNT(DISTINCT Id_check) AS monthly_checks
    FROM transactions
    WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01'
    GROUP BY ID_client, month_start
),
-- 2. Фильтруем тех, у кого ровно 12 активных месяцев
LoyalClients AS (
    SELECT ID_client
    FROM MonthlyActivity
    GROUP BY ID_client
    HAVING COUNT(DISTINCT month_start) = 12
)
-- 3. Выводим итоговую статистику по этим клиентам
SELECT 
    m.ID_client,
    m.month_start AS Report_Month,
    m.monthly_revenue,
    m.monthly_ops,
    -- Средний чек (сумма месяца / кол-во уникальных чеков месяца)
    (m.monthly_revenue / m.monthly_checks) AS avg_check_monthly,
    -- Общие показатели за весь год для этого клиента
    SUM(m.monthly_revenue) OVER(PARTITION BY m.ID_client) / 12 AS avg_monthly_payment_year,
    SUM(m.monthly_ops) OVER(PARTITION BY m.ID_client) AS total_ops_year
FROM MonthlyActivity m
JOIN LoyalClients lc ON m.ID_client = lc.ID_client
ORDER BY m.ID_client, m.month_start;
  
  #2 
  # a) средняя сумма чека в месяц;
  
  SELECT 
    DATE_FORMAT(date_new, '%Y-%m') AS Month,
    SUM(Sum_payment) / COUNT(DISTINCT Id_check) AS Avg_Check_Amount
FROM transactions
WHERE date_new >= '2015-06-01' AND date_new <= '2016-06-01'
GROUP BY Month
ORDER BY Month;

# b) среднее количество операций в месяц;

SELECT 
    AVG(monthly_ops) AS avg_operations_per_month
FROM (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS month_report,
        COUNT(DISTINCT Id_check) AS monthly_ops
    FROM transactions
    WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01'
    GROUP BY month_report
) AS subquery;

# c) среднее количество клиентов, которые совершали операции;
SELECT 
    AVG(unique_customers_count) AS avg_active_clients_per_month
FROM (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS report_month,
        COUNT(DISTINCT ID_client) AS unique_customers_count
    FROM transactions
    WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01'
    GROUP BY report_month
) AS monthly_stats;

# d) долю от общего количества операций за год и долю в месяц от общей суммы операций;

WITH MonthlyStats AS (
    SELECT 
        DATE_FORMAT(date_new, '%Y-%m') AS report_month,
        SUM(Sum_payment) AS monthly_sum,
        COUNT(Id_check) AS monthly_ops
    FROM transactions
    WHERE date_new >= '2015-06-01' AND date_new < '2016-06-01'
    GROUP BY report_month
)
SELECT 
    report_month,
    monthly_sum,
    monthly_ops,
    (monthly_sum / SUM(monthly_sum) OVER()) * 100 AS share_of_total_sum_pct,
    (monthly_ops / SUM(monthly_ops) OVER()) * 100 AS share_of_total_ops_pct
FROM MonthlyStats
ORDER BY report_month;
  
  
  # e) вывести % соотношение M/F/NA в каждом месяце с их долей затрат;
  
  WITH CombinedData AS (
    -- 1. Соединяем транзакции с клиентами и готовим базу
    SELECT 
        DATE_FORMAT(t.date_new, '%Y-%m') AS report_month,
        -- Обрабатываем пустые значения пола как 'NA'
        CASE 
            WHEN c.Gender IS NULL OR c.Gender = '' THEN 'NA' 
            ELSE c.Gender 
        END AS gender_group,
        t.Sum_payment,
        t.Id_check
    FROM transactions t
    LEFT JOIN customers c ON t.ID_client = c.Id_client
    WHERE t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
),
MonthlyTotals AS (
    -- 2. Считаем агрегаты по месяцам и полу
    SELECT 
        report_month,
        gender_group,
        COUNT(Id_check) AS ops_count,
        SUM(Sum_payment) AS sum_revenue
    FROM CombinedData
    GROUP BY report_month, gender_group
)
-- 3. Рассчитываем доли внутри каждого месяца
SELECT 
    report_month,
    gender_group,
    -- Доля операций по полу в конкретном месяце
    (ops_count / SUM(ops_count) OVER(PARTITION BY report_month)) * 100 AS pct_operations_in_month,
    -- Доля затрат по полу в конкретном месяце
    (sum_revenue / SUM(sum_revenue) OVER(PARTITION BY report_month)) * 100 AS pct_spending_in_month
FROM MonthlyTotals
ORDER BY report_month, gender_group;

# 3  возрастные группы клиентов с шагом 10 лет и отдельно клиентов, у которых нет данной информации, с параметрами сумма и количество операций за весь период, и поквартально - средние показатели и %.

WITH CustomerSegments AS (
    -- 1. Классифицируем клиентов по возрастным группам с шагом 10 лет
    SELECT 
        Id_client,
        CASE 
            WHEN Age IS NULL OR Age = 0 THEN 'Unknown'
            WHEN Age BETWEEN 0 AND 19 THEN '0-19'
            WHEN Age BETWEEN 20 AND 29 THEN '20-29'
            WHEN Age BETWEEN 30 AND 39 THEN '30-39'
            WHEN Age BETWEEN 40 AND 49 THEN '40-49'
            WHEN Age BETWEEN 50 AND 59 THEN '50-59'
            WHEN Age >= 60 THEN '60+'
            ELSE 'Unknown'
        END AS age_group
    FROM customers
),
TransactionData AS (
    -- 2. Привязываем сегмент к каждой транзакции и определяем квартал
    SELECT 
        t.Id_client,
        cs.age_group,
        t.Sum_payment,
        t.Id_check,
        QUARTER(t.date_new) AS qtr,
        YEAR(t.date_new) AS yr,
        CONCAT(YEAR(t.date_new), '-Q', QUARTER(t.date_new)) AS year_qtr
    FROM transactions t
    LEFT JOIN CustomerSegments cs ON t.Id_client = cs.Id_client
    WHERE t.date_new >= '2015-06-01' AND t.date_new < '2016-06-01'
),
QuarterlyAgg AS (
    -- 3. Считаем агрегаты по кварталам и группам
    SELECT 
        year_qtr,
        age_group,
        SUM(Sum_payment) AS qtr_sum,
        COUNT(Id_check) AS qtr_ops
    FROM TransactionData
    GROUP BY year_qtr, age_group
)
-- 4. Финальный расчет с долями и средними показателями
SELECT 
    year_qtr,
    age_group,
    -- Показатели за квартал
    qtr_sum,
    qtr_ops,
    -- Средние показатели в квартале (на одну операцию)
    qtr_sum / qtr_ops AS avg_check_qtr,
    -- Процентная доля группы внутри квартала (от общей суммы и операций)
    (qtr_sum / SUM(qtr_sum) OVER(PARTITION BY year_qtr)) * 100 AS pct_sum_in_qtr,
    (qtr_ops / SUM(qtr_ops) OVER(PARTITION BY year_qtr)) * 100 AS pct_ops_in_qtr,
    -- Общие показатели за ВЕСЬ период (через оконные функции)
    SUM(qtr_sum) OVER(PARTITION BY age_group) AS total_sum_period,
    SUM(qtr_ops) OVER(PARTITION BY age_group) AS total_ops_period
FROM QuarterlyAgg
ORDER BY year_qtr, age_group;



  
