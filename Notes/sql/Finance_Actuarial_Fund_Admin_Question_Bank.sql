-- Actuarial and Fund Administration SQL Question Bank
-- PostgreSQL 14+ | Synthetic educational examples; not TIAA internal data or procedures.
-- Run TIAA_SQL_Practice_Setup.sql first to create and seed schema tiaa_sql_practice.
-- SQL category map (existing question numbers):
-- Basics/filters: Q2, Q9, Q13, Q20, Q22; joins/anti-joins: Q2, Q6, Q9, Q10, Q11-Q14, Q19, Q21.
-- Aggregation/conditional aggregation: Q1, Q3-Q7, Q11-Q14, Q16, Q18, Q21.
-- Subqueries/CTEs/set operations: Q11-Q12, Q14, Q16, Q19, Q21, Q23-Q24, Q29.
-- Window functions/ranking: Q8, Q15, Q17, Q25-Q26; date/time series: Q1, Q8, Q13-Q15, Q18, Q27.
-- Gaps and islands: Q28; data quality/reconciliation: Q2, Q4, Q6, Q9, Q13, Q19-Q20.
-- DML/transactions: Q30 (wrapped in BEGIN/ROLLBACK); query plans: Q31; string functions: Q32.
SET search_path TO tiaa_sql_practice, public;

-- Q1. Monthly posted contributions by plan and investment
-- Show contribution volume and number of contributing participants for each plan, fund, and month.
SELECT DATE_TRUNC('month', t.transaction_date)::date AS contribution_month,
       t.plan_id,
       t.fund_id,
       COUNT(*) AS contribution_count,
       COUNT(DISTINCT t.participant_id) AS participant_count,
       SUM(t.amount) AS contribution_amount
FROM transactions AS t
WHERE t.transaction_status = 'POSTED'
  AND t.transaction_type = 'CONTRIBUTION'
GROUP BY 1, 2, 3
ORDER BY 1, 2, 3;

-- Q2. Find transaction records that should be investigated
-- Flag rejected/pending rows, unknown participants, plan mismatches, or investments not on the plan menu on the transaction date.
SELECT t.transaction_id,
       t.external_reference,
       t.plan_id,
       t.participant_id,
       t.fund_id,
       t.transaction_date,
       t.transaction_status,
       CASE
         WHEN t.transaction_status <> 'POSTED' THEN 'NOT_POSTED'
         WHEN p.participant_id IS NULL THEN 'UNKNOWN_OR_WRONG_PLAN_PARTICIPANT'
         WHEN m.plan_id IS NULL THEN 'FUND_NOT_ON_MENU'
       END AS exception_reason
FROM transactions AS t
LEFT JOIN participants AS p
  ON p.participant_id = t.participant_id
 AND p.plan_id = t.plan_id
LEFT JOIN plan_fund_menu AS m
  ON m.plan_id = t.plan_id
 AND m.fund_id = t.fund_id
 AND t.transaction_date >= m.effective_from
 AND (m.effective_to IS NULL OR t.transaction_date < m.effective_to)
WHERE t.transaction_status <> 'POSTED'
   OR p.participant_id IS NULL
   OR m.plan_id IS NULL
ORDER BY t.transaction_date, t.transaction_id;

-- Q3. Find participant investment elections that do not total 100%
-- Use the election rows effective on the selected date. This assumes there are no overlapping effective periods for the same participant/fund.
SELECT participant_id,
       SUM(allocation_pct) AS total_allocation_pct
FROM allocation_elections
WHERE DATE '2026-09-30' >= effective_from
  AND (effective_to IS NULL OR DATE '2026-09-30' < effective_to)
GROUP BY participant_id
HAVING ABS(SUM(allocation_pct) - 100.0) > 0.01
ORDER BY participant_id;

-- Q4. Detect duplicate external transaction references
SELECT external_reference,
       COUNT(*) AS row_count,
       ARRAY_AGG(transaction_id ORDER BY transaction_id) AS transaction_ids
FROM transactions
WHERE external_reference IS NOT NULL
GROUP BY external_reference
HAVING COUNT(*) > 1
ORDER BY row_count DESC, external_reference;

-- Q5. Participant account values by plan at a valuation date
SELECT pp.plan_id,
       pp.participant_id,
       SUM(pp.account_value) AS total_account_value
FROM participant_positions AS pp
WHERE pp.valuation_date = DATE '2026-09-30'
GROUP BY pp.plan_id, pp.participant_id
ORDER BY pp.plan_id, pp.participant_id;

-- Q6. Reconcile participant-level units to omnibus units
-- Report fund/date differences. Tolerances should be agreed with the accounting and custody control owners.
WITH participant_totals AS (
    SELECT fund_id, valuation_date,
           SUM(units) AS participant_units,
           SUM(account_value) AS participant_value
    FROM participant_positions
    GROUP BY fund_id, valuation_date
)
SELECT COALESCE(p.fund_id, o.fund_id) AS fund_id,
       COALESCE(p.valuation_date, o.valuation_date) AS valuation_date,
       COALESCE(p.participant_units, 0) AS participant_units,
       COALESCE(o.units, 0) AS omnibus_units,
       COALESCE(p.participant_units, 0) - COALESCE(o.units, 0) AS unit_difference,
       COALESCE(p.participant_value, 0) - COALESCE(o.account_value, 0) AS value_difference
FROM participant_totals AS p
FULL OUTER JOIN omnibus_positions AS o
  USING (fund_id, valuation_date)
WHERE ABS(COALESCE(p.participant_units, 0) - COALESCE(o.units, 0)) > 0.000001
   OR ABS(COALESCE(p.participant_value, 0) - COALESCE(o.account_value, 0)) > 0.01
ORDER BY valuation_date, fund_id;

-- Q7. Monthly net cash flow by investment
-- Treat contributions and transfers in as positive; transfers out, distributions, and fees as negative.
SELECT DATE_TRUNC('month', transaction_date)::date AS activity_month,
       fund_id,
       SUM(CASE
             WHEN transaction_type IN ('CONTRIBUTION', 'TRANSFER_IN') THEN amount
             WHEN transaction_type IN ('TRANSFER_OUT', 'DISTRIBUTION', 'FEE') THEN -amount
             ELSE 0
           END) AS net_flow
FROM transactions
WHERE transaction_status = 'POSTED'
GROUP BY 1, 2
ORDER BY 1, 2;

-- Q8. Calculate monthly unit-value returns by fund
-- This calculates a simple period return from the available price observations; it does not include distributions or fees.
WITH price_changes AS (
    SELECT fund_id,
           price_date,
           unit_value,
           LAG(unit_value) OVER (PARTITION BY fund_id ORDER BY price_date) AS prior_unit_value
    FROM fund_prices
)
SELECT fund_id,
       price_date,
       unit_value,
       prior_unit_value,
       (unit_value / NULLIF(prior_unit_value, 0) - 1) * 100 AS period_return_pct
FROM price_changes
ORDER BY fund_id, price_date;

-- Q9. Flag pending distributions larger than the recorded account value
-- This is an exception queue, not a complete eligibility or benefit determination.
SELECT t.transaction_id,
       t.plan_id,
       t.participant_id,
       t.fund_id,
       t.amount AS requested_amount,
       pp.account_value AS recorded_fund_value
FROM transactions AS t
JOIN participant_positions AS pp
  ON pp.plan_id = t.plan_id
 AND pp.participant_id = t.participant_id
 AND pp.fund_id = t.fund_id
 AND pp.valuation_date = DATE '2026-09-30'
WHERE t.transaction_type = 'DISTRIBUTION'
  AND t.transaction_status = 'PENDING'
  AND t.amount > pp.account_value
ORDER BY t.amount - pp.account_value DESC;

-- Q10. Find plan-menu investments with no participant positions
SELECT m.plan_id, m.fund_id, f.fund_name
FROM plan_fund_menu AS m
JOIN funds AS f ON f.fund_id = m.fund_id
LEFT JOIN participant_positions AS pp
  ON pp.plan_id = m.plan_id
 AND pp.fund_id = m.fund_id
 AND pp.valuation_date = DATE '2026-09-30'
WHERE DATE '2026-09-30' >= m.effective_from
  AND (m.effective_to IS NULL OR DATE '2026-09-30' < m.effective_to)
  AND pp.participant_id IS NULL
ORDER BY m.plan_id, m.fund_id;

-- Q11. Mortality actual-to-expected deaths by product, age, and duration
-- Expected deaths are approximated as exposure-years multiplied by qx. Actual claims are counted when approved or paid. Use actuarially selected assumptions and appropriate credibility in real work.
WITH expected AS (
    SELECT p.product_code, e.attained_age, e.duration_year,
           SUM(e.exposure_years * m.qx) AS expected_deaths
    FROM policy_exposure AS e
    JOIN policies AS p ON p.policy_id = e.policy_id
    JOIN mortality_assumptions AS m
      ON m.product_code = p.product_code
     AND m.attained_age = e.attained_age
     AND m.duration_year = e.duration_year
     AND e.exposure_month >= m.effective_from
     AND (m.effective_to IS NULL OR e.exposure_month < m.effective_to)
    WHERE e.exposure_month >= DATE '2026-09-01'
      AND e.exposure_month < DATE '2026-10-01'
    GROUP BY p.product_code, e.attained_age, e.duration_year
), actual AS (
    SELECT p.product_code, e.attained_age, e.duration_year,
           COUNT(DISTINCT c.claim_id) AS observed_deaths
    FROM death_claims AS c
    JOIN policies AS p ON p.policy_id = c.policy_id
    JOIN policy_exposure AS e
      ON e.policy_id = c.policy_id
     AND e.exposure_month = DATE_TRUNC('month', c.date_of_death)::date
    WHERE c.claim_status IN ('APPROVED', 'PAID')
      AND c.date_of_death >= DATE '2026-09-01'
      AND c.date_of_death < DATE '2026-10-01'
    GROUP BY p.product_code, e.attained_age, e.duration_year
)
SELECT e.product_code, e.attained_age, e.duration_year,
       COALESCE(a.observed_deaths, 0) AS observed_deaths,
       e.expected_deaths,
       COALESCE(a.observed_deaths, 0) / NULLIF(e.expected_deaths, 0) AS ae_ratio
FROM expected AS e
LEFT JOIN actual AS a
  USING (product_code, attained_age, duration_year)
ORDER BY e.product_code, e.attained_age, e.duration_year;

-- Q12. Calculate benefit-weighted mortality actual-to-expected
-- This compares observed benefit amounts with expected death benefit amounts. It is not the same as a count-based mortality ratio.
WITH expected AS (
    SELECT p.product_code,
           SUM(e.exposure_years * m.qx * e.face_amount) AS expected_benefits
    FROM policy_exposure AS e
    JOIN policies AS p ON p.policy_id = e.policy_id
    JOIN mortality_assumptions AS m
      ON m.product_code = p.product_code
     AND m.attained_age = e.attained_age
     AND m.duration_year = e.duration_year
     AND e.exposure_month >= m.effective_from
     AND (m.effective_to IS NULL OR e.exposure_month < m.effective_to)
    WHERE e.exposure_month >= DATE '2026-09-01'
      AND e.exposure_month < DATE '2026-10-01'
    GROUP BY p.product_code
), actual AS (
    SELECT p.product_code, SUM(c.benefit_amount) AS observed_benefits
    FROM death_claims AS c
    JOIN policies AS p ON p.policy_id = c.policy_id
    WHERE c.claim_status IN ('APPROVED', 'PAID')
      AND c.date_of_death >= DATE '2026-09-01'
      AND c.date_of_death < DATE '2026-10-01'
    GROUP BY p.product_code
)
SELECT e.product_code,
       COALESCE(a.observed_benefits, 0) AS observed_benefits,
       e.expected_benefits,
       COALESCE(a.observed_benefits, 0) / NULLIF(e.expected_benefits, 0) AS amount_ae_ratio
FROM expected AS e
LEFT JOIN actual AS a USING (product_code)
ORDER BY e.product_code;

-- Q13. Find death claims outside the recorded coverage period
-- This example treats coverage_end as inclusive. Confirm the contract's date convention before applying this check.
SELECT c.claim_id, c.policy_id, c.date_of_death,
       p.coverage_start, p.coverage_end, c.claim_status
FROM death_claims AS c
JOIN policies AS p ON p.policy_id = c.policy_id
WHERE c.date_of_death < p.coverage_start
   OR (p.coverage_end IS NOT NULL AND c.date_of_death > p.coverage_end)
ORDER BY c.date_of_death, c.claim_id;

-- Q14. Annualized lapse rate by product and policy duration
-- The denominator is exposed policy-years. Small cohorts need credibility review before interpretation.
WITH exposure AS (
    SELECT p.product_code, e.duration_year,
           SUM(e.exposure_years) AS policy_years
    FROM policy_exposure AS e
    JOIN policies AS p ON p.policy_id = e.policy_id
    WHERE e.inforce_at_month_start
      AND e.exposure_month >= DATE '2026-09-01'
      AND e.exposure_month < DATE '2026-10-01'
    GROUP BY p.product_code, e.duration_year
), lapses AS (
    SELECT p.product_code, e.duration_year,
           COUNT(DISTINCT s.policy_id) AS lapse_count
    FROM policy_status_events AS s
    JOIN policies AS p ON p.policy_id = s.policy_id
    JOIN policy_exposure AS e
      ON e.policy_id = s.policy_id
     AND e.exposure_month = DATE_TRUNC('month', s.event_date)::date
    WHERE s.event_type = 'LAPSE'
      AND s.event_date >= DATE '2026-09-01'
      AND s.event_date < DATE '2026-10-01'
    GROUP BY p.product_code, e.duration_year
)
SELECT x.product_code, x.duration_year,
       COALESCE(l.lapse_count, 0) AS lapse_count,
       x.policy_years,
       COALESCE(l.lapse_count, 0) / NULLIF(x.policy_years, 0) AS annualized_lapse_rate
FROM exposure AS x
LEFT JOIN lapses AS l USING (product_code, duration_year)
ORDER BY x.product_code, x.duration_year;

-- Q15. Reserve balance and movement by product between valuation dates
WITH policy_changes AS (
    SELECT p.product_code, r.policy_id, r.valuation_date,
           r.reserve_amount,
           LAG(r.reserve_amount) OVER (
               PARTITION BY r.policy_id ORDER BY r.valuation_date
           ) AS prior_reserve
    FROM reserve_snapshots AS r
    JOIN policies AS p ON p.policy_id = r.policy_id
)
SELECT product_code, valuation_date,
       SUM(reserve_amount) AS reserve_total,
       SUM(reserve_amount - prior_reserve) AS movement_from_prior_snapshot
FROM policy_changes
GROUP BY product_code, valuation_date
ORDER BY product_code, valuation_date;

-- Q16. Compare base reserves with a mortality stress scenario
SELECT product_code,
       SUM(base_reserve) AS base_reserve,
       SUM(stress_reserve) AS mortality_stress_reserve,
       SUM(stress_reserve - base_reserve) AS dollar_impact,
       SUM(stress_reserve - base_reserve)
         / NULLIF(SUM(base_reserve), 0) AS percentage_impact
FROM (
    SELECT p.product_code, s.policy_id,
           MAX(s.reserve_amount) FILTER (WHERE s.scenario_name = 'BASE') AS base_reserve,
           MAX(s.reserve_amount) FILTER (WHERE s.scenario_name = 'MORTALITY_STRESS') AS stress_reserve
    FROM reserve_scenarios AS s
    JOIN policies AS p ON p.policy_id = s.policy_id
    WHERE s.valuation_date = DATE '2026-09-30'
      AND s.model_version = 'RES-2026.3'
      AND s.scenario_name IN ('BASE', 'MORTALITY_STRESS')
    GROUP BY p.product_code, s.policy_id
) AS by_policy
WHERE base_reserve IS NOT NULL AND stress_reserve IS NOT NULL
GROUP BY product_code
ORDER BY product_code;

-- Q17. Flag policy reserves that moved more than 10% year over year
-- This is a review flag. Materiality and movement thresholds should be approved for the actual valuation process.
WITH changes AS (
    SELECT r.policy_id, p.product_code, r.valuation_date,
           r.reserve_amount,
           LAG(r.reserve_amount) OVER (
               PARTITION BY r.policy_id ORDER BY r.valuation_date
           ) AS prior_reserve
    FROM reserve_snapshots AS r
    JOIN policies AS p ON p.policy_id = r.policy_id
)
SELECT policy_id, product_code, valuation_date,
       prior_reserve, reserve_amount,
       (reserve_amount - prior_reserve) / NULLIF(ABS(prior_reserve), 0) AS relative_change
FROM changes
WHERE prior_reserve IS NOT NULL
  AND ABS(reserve_amount - prior_reserve) / NULLIF(ABS(prior_reserve), 0) > 0.10
ORDER BY ABS(reserve_amount - prior_reserve) DESC;

-- Q18. Build a paid-claim development summary by accident year and development year
-- This is a simple calendar-year development view. Production triangles need agreed accident, report, and valuation-period definitions.
SELECT EXTRACT(YEAR FROM c.date_of_death)::integer AS accident_year,
       EXTRACT(YEAR FROM cp.payment_date)::integer AS payment_year,
       EXTRACT(YEAR FROM cp.payment_date)::integer
         - EXTRACT(YEAR FROM c.date_of_death)::integer AS development_year,
       SUM(cp.paid_amount) AS paid_amount
FROM death_claims AS c
JOIN claim_payments AS cp ON cp.claim_id = c.claim_id
GROUP BY 1, 2, 3
ORDER BY 1, 3;

-- Q19. Find policy exposure rows without an applicable mortality assumption
SELECT e.policy_id, p.product_code, e.exposure_month,
       e.attained_age, e.duration_year
FROM policy_exposure AS e
JOIN policies AS p ON p.policy_id = e.policy_id
WHERE NOT EXISTS (
    SELECT 1
    FROM mortality_assumptions AS m
    WHERE m.product_code = p.product_code
      AND m.attained_age = e.attained_age
      AND m.duration_year = e.duration_year
      AND e.exposure_month >= m.effective_from
      AND (m.effective_to IS NULL OR e.exposure_month < m.effective_to)
)
ORDER BY e.exposure_month, p.product_code, e.policy_id;

-- Q20. Find successful actuarial model runs missing approval evidence
SELECT run_id, product_code, valuation_date, model_version,
       run_status, approved_by, approved_at
FROM model_runs
WHERE run_status = 'SUCCEEDED'
  AND (approved_by IS NULL OR approved_at IS NULL)
ORDER BY valuation_date, product_code;

-- Q21. Annuity mortality actual-to-expected by payout type and age
-- Expected deaths use exposure_years covered_lives qx. For joint-life contracts, interpret a death event per covered life; one life ending does not necessarily end the income stream. Mortality experience is only one input to annuity liability valuation.
WITH expected AS (
    SELECT e.payout_type, e.attained_age,
           SUM(e.exposure_years * e.covered_lives * m.qx) AS expected_deaths
    FROM annuity_exposure AS e
    JOIN annuity_mortality_assumptions AS m
      ON m.attained_age = e.attained_age
    WHERE e.valuation_month = DATE '2026-09-01'
    GROUP BY e.payout_type, e.attained_age
), actual AS (
    SELECT e.payout_type, e.attained_age,
           COUNT(*) AS observed_deaths
    FROM annuity_death_events AS d
    JOIN annuity_exposure AS e
      ON e.annuity_id = d.annuity_id
     AND e.valuation_month = DATE_TRUNC('month', d.date_of_death)::date
    WHERE d.date_of_death >= DATE '2026-09-01'
      AND d.date_of_death < DATE '2026-10-01'
    GROUP BY e.payout_type, e.attained_age
)
SELECT e.payout_type, e.attained_age,
       COALESCE(a.observed_deaths, 0) AS observed_deaths,
       e.expected_deaths,
       COALESCE(a.observed_deaths, 0) / NULLIF(e.expected_deaths, 0) AS ae_ratio
FROM expected AS e
LEFT JOIN actual AS a USING (payout_type, attained_age)
ORDER BY e.payout_type, e.attained_age;

-- Q22. Fundamentals: classify posted and unposted transactions
-- Use WHERE, CASE, and ORDER BY to create a simple exception-review list.
SELECT transaction_id,
       participant_id,
       fund_id,
       transaction_date,
       transaction_type,
       amount,
       CASE transaction_status
           WHEN 'POSTED' THEN 'READY'
           WHEN 'PENDING' THEN 'AWAITING_REVIEW'
           ELSE 'REJECTED'
       END AS review_bucket
FROM transactions
WHERE transaction_date >= DATE '2026-08-01'
  AND transaction_date < DATE '2026-10-01'
ORDER BY transaction_date DESC, transaction_id;

-- Q23. Scalar subquery: participants above their plan's average account value
-- First aggregate participant positions, then compare each participant to the plan average.
WITH participant_balances AS (
    SELECT plan_id, participant_id, SUM(account_value) AS total_value
    FROM participant_positions
    WHERE valuation_date = DATE '2026-09-30'
    GROUP BY plan_id, participant_id
)
SELECT b.plan_id, b.participant_id, b.total_value
FROM participant_balances AS b
WHERE b.total_value > (
    SELECT AVG(peer.total_value)
    FROM participant_balances AS peer
    WHERE peer.plan_id = b.plan_id
)
ORDER BY b.plan_id, b.total_value DESC;

-- Q24. Set operation: participants with posted contributions in both August and September
SELECT participant_id
FROM transactions
WHERE transaction_status = 'POSTED'
  AND transaction_type = 'CONTRIBUTION'
  AND transaction_date >= DATE '2026-08-01'
  AND transaction_date < DATE '2026-09-01'
INTERSECT
SELECT participant_id
FROM transactions
WHERE transaction_status = 'POSTED'
  AND transaction_type = 'CONTRIBUTION'
  AND transaction_date >= DATE '2026-09-01'
  AND transaction_date < DATE '2026-10-01'
ORDER BY participant_id;

-- Q25. Ranking: top two funds by August-to-September unit-value return
WITH period_returns AS (
    SELECT current_price.fund_id,
           current_price.unit_value / NULLIF(prior_price.unit_value, 0) - 1 AS return_rate
    FROM fund_prices AS current_price
    JOIN fund_prices AS prior_price
      ON prior_price.fund_id = current_price.fund_id
     AND prior_price.price_date = DATE '2026-08-31'
    WHERE current_price.price_date = DATE '2026-09-30'
), ranked AS (
    SELECT fund_id, return_rate,
           DENSE_RANK() OVER (ORDER BY return_rate DESC) AS return_rank
    FROM period_returns
)
SELECT fund_id, return_rate, return_rank
FROM ranked
WHERE return_rank <= 2
ORDER BY return_rank, fund_id;

-- Q26. Window frame: cumulative net transactions by participant
SELECT participant_id,
       transaction_date,
       transaction_id,
       transaction_type,
       amount,
       SUM(CASE
               WHEN transaction_type IN ('CONTRIBUTION', 'TRANSFER_IN') THEN amount
               WHEN transaction_type IN ('TRANSFER_OUT', 'DISTRIBUTION', 'FEE') THEN -amount
               ELSE 0
           END) OVER (
               PARTITION BY participant_id
               ORDER BY transaction_date, transaction_id
               ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
           ) AS cumulative_net_flow
FROM transactions
WHERE transaction_status = 'POSTED'
ORDER BY participant_id, transaction_date, transaction_id;

-- Q27. Date series: show monthly posted contributions including zero-activity months
WITH months AS (
    SELECT generate_series(
        DATE '2026-07-01', DATE '2026-09-01', INTERVAL '1 month'
    )::date AS month_start
), monthly_contributions AS (
    SELECT DATE_TRUNC('month', transaction_date)::date AS month_start,
           SUM(amount) AS contribution_amount
    FROM transactions
    WHERE transaction_status = 'POSTED'
      AND transaction_type = 'CONTRIBUTION'
      AND transaction_date >= DATE '2026-07-01'
      AND transaction_date < DATE '2026-10-01'
    GROUP BY 1
)
SELECT m.month_start,
       COALESCE(c.contribution_amount, 0) AS contribution_amount
FROM months AS m
LEFT JOIN monthly_contributions AS c USING (month_start)
ORDER BY m.month_start;

-- Q28. Gaps and islands: find continuous monthly in-force exposure periods per policy
WITH active_months AS (
    SELECT DISTINCT policy_id, DATE_TRUNC('month', exposure_month)::date AS exposure_month
    FROM policy_exposure
    WHERE inforce_at_month_start
), numbered AS (
    SELECT policy_id,
           exposure_month,
           (EXTRACT(YEAR FROM exposure_month)::integer * 12
             + EXTRACT(MONTH FROM exposure_month)::integer
             - ROW_NUMBER() OVER (PARTITION BY policy_id ORDER BY exposure_month)::integer) AS island_key
    FROM active_months
)
SELECT policy_id,
       MIN(exposure_month) AS streak_start_month,
       MAX(exposure_month) AS streak_end_month,
       COUNT(*) AS consecutive_months
FROM numbered
GROUP BY policy_id, island_key
HAVING COUNT(*) > 1
ORDER BY policy_id, streak_start_month;

-- Q29. Recursive CTE: list a sponsor organizational subtree with cycle protection
-- This is a generic sponsor-reporting example, not a TIAA internal hierarchy.
WITH RECURSIVE unit_tree AS (
    SELECT unit_id, parent_unit_id, plan_id, unit_name,
           0 AS depth,
           ARRAY[unit_id]::text[] AS path
    FROM sponsor_org_units
    WHERE unit_id = 'OU-ROOT'
    UNION ALL
    SELECT child.unit_id, child.parent_unit_id, child.plan_id, child.unit_name,
           parent.depth + 1,
           parent.path || child.unit_id
    FROM sponsor_org_units AS child
    JOIN unit_tree AS parent ON child.parent_unit_id = parent.unit_id
    WHERE NOT child.unit_id = ANY(parent.path)
)
SELECT unit_id, parent_unit_id, plan_id, unit_name, depth, path
FROM unit_tree
ORDER BY path;

-- Q30. DML and transactions: demonstrate a safe upsert, then undo it
-- Run this block by itself in a practice database. ROLLBACK preserves the seed dataset.
BEGIN;
INSERT INTO transactions (
    transaction_id, external_reference, plan_id, participant_id, fund_id,
    transaction_date, posted_at, transaction_type, amount, units,
    transaction_status, source_batch_id
)
VALUES (
    'TX-013', 'EXT-013', 'PLN-UNI', 'P-1001', 'F-EQUITY',
    DATE '2026-08-18', TIMESTAMP '2026-08-18 09:00', 'CONTRIBUTION',
    175.00, 7.00000000, 'POSTED', 'B-20260818'
)
ON CONFLICT (transaction_id) DO UPDATE
SET amount = EXCLUDED.amount,
    units = EXCLUDED.units,
    posted_at = EXCLUDED.posted_at;

SELECT transaction_id, amount, units, transaction_status
FROM transactions
WHERE transaction_id = 'TX-013';
ROLLBACK;

-- Q31. Performance: inspect a selective transaction-history query plan
-- EXPLAIN shows the planner's estimate without executing or modifying the query.
EXPLAIN (COSTS, VERBOSE)
SELECT transaction_id, transaction_date, transaction_type, amount
FROM transactions
WHERE plan_id = 'PLN-UNI'
  AND participant_id = 'P-1001'
  AND transaction_date >= DATE '2026-08-01'
  AND transaction_date < DATE '2026-10-01'
ORDER BY transaction_date, transaction_id;

-- Q32. String functions: normalize and split an external reference
SELECT transaction_id,
       LOWER(BTRIM(external_reference)) AS normalized_reference,
       SPLIT_PART(BTRIM(external_reference), '-', 1) AS reference_prefix,
       SPLIT_PART(BTRIM(external_reference), '-', 2) AS reference_suffix
FROM transactions
WHERE external_reference IS NOT NULL
ORDER BY transaction_id;
