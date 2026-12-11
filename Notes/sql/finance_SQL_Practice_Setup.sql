-- Synthetic PostgreSQL practice schema for actuarial and retirement-plan/fund administration queries.
-- This is educational sample data only. It is not TIAA data and does not model internal TIAA systems.
-- Safe to run repeatedly in a PostgreSQL database: creates a dedicated schema and inserts missing rows.

CREATE SCHEMA IF NOT EXISTS tiaa_sql_practice;
SET search_path TO tiaa_sql_practice, public;

CREATE TABLE IF NOT EXISTS plans (
    plan_id text PRIMARY KEY,
    plan_name text NOT NULL,
    sponsor_sector text NOT NULL
);

CREATE TABLE IF NOT EXISTS participants (
    participant_id text PRIMARY KEY,
    plan_id text NOT NULL REFERENCES plans(plan_id),
    participant_status text NOT NULL CHECK (participant_status IN ('ACTIVE', 'TERMINATED')),
    date_of_birth date,
    enrollment_date date NOT NULL
);

CREATE TABLE IF NOT EXISTS funds (
    fund_id text PRIMARY KEY,
    fund_name text NOT NULL,
    asset_class text NOT NULL,
    is_active boolean NOT NULL DEFAULT true
);

CREATE TABLE IF NOT EXISTS plan_fund_menu (
    plan_id text NOT NULL REFERENCES plans(plan_id),
    fund_id text NOT NULL REFERENCES funds(fund_id),
    effective_from date NOT NULL,
    effective_to date,
    PRIMARY KEY (plan_id, fund_id, effective_from),
    CHECK (effective_to IS NULL OR effective_to > effective_from)
);

CREATE TABLE IF NOT EXISTS allocation_elections (
    participant_id text NOT NULL REFERENCES participants(participant_id),
    fund_id text NOT NULL REFERENCES funds(fund_id),
    allocation_pct numeric(7,4) NOT NULL CHECK (allocation_pct >= 0 AND allocation_pct <= 100),
    effective_from date NOT NULL,
    effective_to date,
    PRIMARY KEY (participant_id, fund_id, effective_from),
    CHECK (effective_to IS NULL OR effective_to > effective_from)
);

CREATE TABLE IF NOT EXISTS fund_prices (
    fund_id text NOT NULL REFERENCES funds(fund_id),
    price_date date NOT NULL,
    unit_value numeric(18,8) NOT NULL CHECK (unit_value > 0),
    PRIMARY KEY (fund_id, price_date)
);

CREATE TABLE IF NOT EXISTS participant_positions (
    plan_id text NOT NULL REFERENCES plans(plan_id),
    participant_id text NOT NULL REFERENCES participants(participant_id),
    fund_id text NOT NULL REFERENCES funds(fund_id),
    valuation_date date NOT NULL,
    units numeric(20,8) NOT NULL,
    account_value numeric(20,2) NOT NULL,
    PRIMARY KEY (plan_id, participant_id, fund_id, valuation_date)
);

CREATE TABLE IF NOT EXISTS omnibus_positions (
    fund_id text NOT NULL REFERENCES funds(fund_id),
    valuation_date date NOT NULL,
    units numeric(20,8) NOT NULL,
    account_value numeric(20,2) NOT NULL,
    PRIMARY KEY (fund_id, valuation_date)
);

-- Transactions intentionally do not have participant/fund foreign keys so invalid inbound
-- records can be represented and detected by the data-quality query bank.
CREATE TABLE IF NOT EXISTS transactions (
    transaction_id text PRIMARY KEY,
    external_reference text,
    plan_id text NOT NULL,
    participant_id text NOT NULL,
    fund_id text NOT NULL,
    transaction_date date NOT NULL,
    posted_at timestamp,
    transaction_type text NOT NULL CHECK (transaction_type IN
        ('CONTRIBUTION', 'TRANSFER_IN', 'TRANSFER_OUT', 'DISTRIBUTION', 'FEE')),
    amount numeric(20,2) NOT NULL CHECK (amount >= 0),
    units numeric(20,8),
    transaction_status text NOT NULL CHECK (transaction_status IN ('PENDING', 'POSTED', 'REJECTED')),
    source_batch_id text NOT NULL
);

CREATE TABLE IF NOT EXISTS policies (
    policy_id text PRIMARY KEY,
    product_code text NOT NULL,
    issue_date date NOT NULL,
    date_of_birth date NOT NULL,
    face_amount numeric(20,2) NOT NULL CHECK (face_amount >= 0),
    coverage_start date NOT NULL,
    coverage_end date,
    current_status text NOT NULL CHECK (current_status IN ('IN_FORCE', 'LAPSED', 'MATURED', 'CLAIMED')),
    underwriting_class text NOT NULL,
    CHECK (coverage_end IS NULL OR coverage_end >= coverage_start)
);

CREATE TABLE IF NOT EXISTS policy_exposure (
    policy_id text NOT NULL REFERENCES policies(policy_id),
    exposure_month date NOT NULL,
    attained_age integer NOT NULL CHECK (attained_age >= 0),
    duration_year integer NOT NULL CHECK (duration_year >= 0),
    exposure_years numeric(12,8) NOT NULL CHECK (exposure_years >= 0),
    face_amount numeric(20,2) NOT NULL CHECK (face_amount >= 0),
    inforce_at_month_start boolean NOT NULL,
    PRIMARY KEY (policy_id, exposure_month)
);

CREATE TABLE IF NOT EXISTS mortality_assumptions (
    product_code text NOT NULL,
    attained_age integer NOT NULL,
    duration_year integer NOT NULL,
    qx numeric(12,10) NOT NULL CHECK (qx >= 0 AND qx <= 1),
    assumption_version text NOT NULL,
    effective_from date NOT NULL,
    effective_to date,
    PRIMARY KEY (product_code, attained_age, duration_year, assumption_version, effective_from)
);

CREATE TABLE IF NOT EXISTS death_claims (
    claim_id text PRIMARY KEY,
    policy_id text NOT NULL REFERENCES policies(policy_id),
    date_of_death date NOT NULL,
    reported_date date NOT NULL,
    benefit_amount numeric(20,2) NOT NULL CHECK (benefit_amount >= 0),
    claim_status text NOT NULL CHECK (claim_status IN ('OPEN', 'APPROVED', 'PAID', 'DENIED'))
);

CREATE TABLE IF NOT EXISTS claim_payments (
    payment_id text PRIMARY KEY,
    claim_id text NOT NULL REFERENCES death_claims(claim_id),
    payment_date date NOT NULL,
    paid_amount numeric(20,2) NOT NULL CHECK (paid_amount >= 0)
);

CREATE TABLE IF NOT EXISTS policy_status_events (
    policy_id text NOT NULL REFERENCES policies(policy_id),
    event_date date NOT NULL,
    event_type text NOT NULL CHECK (event_type IN ('ISSUED', 'LAPSE', 'REINSTATEMENT', 'MATURED', 'CLAIMED')),
    PRIMARY KEY (policy_id, event_date, event_type)
);

CREATE TABLE IF NOT EXISTS reserve_snapshots (
    policy_id text NOT NULL REFERENCES policies(policy_id),
    valuation_date date NOT NULL,
    reserve_amount numeric(20,2) NOT NULL,
    model_version text NOT NULL,
    PRIMARY KEY (policy_id, valuation_date, model_version)
);

CREATE TABLE IF NOT EXISTS reserve_scenarios (
    policy_id text NOT NULL REFERENCES policies(policy_id),
    valuation_date date NOT NULL,
    scenario_name text NOT NULL,
    reserve_amount numeric(20,2) NOT NULL,
    model_version text NOT NULL,
    PRIMARY KEY (policy_id, valuation_date, scenario_name, model_version)
);

CREATE TABLE IF NOT EXISTS model_runs (
    run_id text PRIMARY KEY,
    product_code text NOT NULL,
    valuation_date date NOT NULL,
    model_version text NOT NULL,
    run_status text NOT NULL CHECK (run_status IN ('SUCCEEDED', 'FAILED', 'REVIEW')),
    approved_by text,
    approved_at timestamp
);

CREATE TABLE IF NOT EXISTS annuity_exposure (
    annuity_id text NOT NULL,
    valuation_month date NOT NULL,
    attained_age integer NOT NULL CHECK (attained_age >= 0),
    exposure_years numeric(12,8) NOT NULL CHECK (exposure_years >= 0),
    payout_type text NOT NULL CHECK (payout_type IN ('SINGLE_LIFE', 'JOINT_LIFE')),
    covered_lives smallint NOT NULL DEFAULT 1 CHECK (covered_lives IN (1, 2)),
    annual_benefit numeric(20,2) NOT NULL CHECK (annual_benefit >= 0),
    PRIMARY KEY (annuity_id, valuation_month)
);

CREATE TABLE IF NOT EXISTS annuity_mortality_assumptions (
    attained_age integer PRIMARY KEY,
    qx numeric(12,10) NOT NULL CHECK (qx >= 0 AND qx <= 1),
    assumption_version text NOT NULL
);

CREATE TABLE IF NOT EXISTS annuity_death_events (
    annuity_id text NOT NULL,
    date_of_death date NOT NULL,
    life_number integer NOT NULL DEFAULT 1 CHECK (life_number IN (1, 2)),
    PRIMARY KEY (annuity_id, date_of_death, life_number)
);

CREATE TABLE IF NOT EXISTS sponsor_org_units (
    unit_id text PRIMARY KEY,
    parent_unit_id text REFERENCES sponsor_org_units(unit_id),
    plan_id text NOT NULL REFERENCES plans(plan_id),
    unit_name text NOT NULL
);

-- Table descriptions are stored in PostgreSQL's catalog and can be inspected with \d+ in psql.
COMMENT ON TABLE plans IS 'One row per synthetic employer retirement plan; grain: plan_id.';
COMMENT ON TABLE participants IS 'One row per participant; enrollment and status are simplified for practice.';
COMMENT ON TABLE funds IS 'One row per investment option/fund in the synthetic plan menu.';
COMMENT ON TABLE plan_fund_menu IS 'Effective-dated mapping of which funds are available to each plan.';
COMMENT ON TABLE allocation_elections IS 'Participant target allocation by fund and effective date range; percentages should total 100 per participant.';
COMMENT ON TABLE fund_prices IS 'Daily synthetic unit-value observations; grain: one fund and price date.';
COMMENT ON TABLE participant_positions IS 'Participant-level fund balance snapshot; grain: plan, participant, fund, and valuation date.';
COMMENT ON TABLE omnibus_positions IS 'Custodial/omnibus aggregate balance snapshot; compare with summed participant_positions.';
COMMENT ON TABLE transactions IS 'Synthetic inbound participant transaction ledger; intentionally permits orphan references for exception exercises.';
COMMENT ON TABLE policies IS 'One row per synthetic life policy with product, coverage period, face amount, and status.';
COMMENT ON TABLE policy_exposure IS 'Monthly in-force policy exposure with attained age, duration, and exposure-year fraction.';
COMMENT ON TABLE mortality_assumptions IS 'Effective-dated annual qx assumptions by product, attained age, duration, and version.';
COMMENT ON TABLE death_claims IS 'One record per synthetic death claim with event/report dates, benefit amount, and status.';
COMMENT ON TABLE claim_payments IS 'Individual payment transactions associated with a death claim.';
COMMENT ON TABLE policy_status_events IS 'Dated policy lifecycle events such as issue, lapse, reinstatement, maturity, and claim.';
COMMENT ON TABLE reserve_snapshots IS 'Policy-level reserve output by valuation date and model version.';
COMMENT ON TABLE reserve_scenarios IS 'Policy-level reserve output by valuation date, scenario, and model version.';
COMMENT ON TABLE model_runs IS 'Synthetic actuarial run status and approval evidence by product and valuation date.';
COMMENT ON TABLE annuity_exposure IS 'Monthly life annuity exposure by annuity, age, payout form, covered lives, and annual benefit.';
COMMENT ON TABLE annuity_mortality_assumptions IS 'Synthetic annual qx assumption by attained age for annuity experience exercises.';
COMMENT ON TABLE annuity_death_events IS 'Death events by annuity contract and covered life number.';
COMMENT ON TABLE sponsor_org_units IS 'Example sponsor organizational hierarchy for recursive CTE practice; not a TIAA internal hierarchy.';

INSERT INTO plans (plan_id, plan_name, sponsor_sector) VALUES
('PLN-UNI', 'Example University 403b', 'HIGHER_EDUCATION'),
('PLN-HOSP', 'Example Hospital 401a', 'HEALTHCARE')
ON CONFLICT DO NOTHING;

INSERT INTO participants (participant_id, plan_id, participant_status, date_of_birth, enrollment_date) VALUES
('P-1001', 'PLN-UNI', 'ACTIVE', '1965-05-12', '2010-07-01'),
('P-1002', 'PLN-UNI', 'ACTIVE', '1982-10-02', '2018-01-15'),
('P-1003', 'PLN-UNI', 'TERMINATED', '1970-03-18', '2005-09-01'),
('P-2001', 'PLN-HOSP', 'ACTIVE', '1978-12-06', '2016-04-01')
ON CONFLICT DO NOTHING;

INSERT INTO funds (fund_id, fund_name, asset_class, is_active) VALUES
('F-FIXED', 'Fixed Annuity Option', 'FIXED_ANNUITY', true),
('F-EQUITY', 'Equity Variable Account', 'EQUITY', true),
('F-BOND', 'Bond Variable Account', 'FIXED_INCOME', true),
('F-LEGACY', 'Legacy Balanced Option', 'BALANCED', false)
ON CONFLICT DO NOTHING;

INSERT INTO plan_fund_menu (plan_id, fund_id, effective_from, effective_to) VALUES
('PLN-UNI', 'F-FIXED', '2020-01-01', NULL),
('PLN-UNI', 'F-EQUITY', '2020-01-01', NULL),
('PLN-UNI', 'F-BOND', '2020-01-01', NULL),
('PLN-UNI', 'F-LEGACY', '2015-01-01', '2024-12-31'),
('PLN-HOSP', 'F-FIXED', '2021-01-01', NULL),
('PLN-HOSP', 'F-EQUITY', '2021-01-01', NULL),
('PLN-HOSP', 'F-BOND', '2021-01-01', NULL)
ON CONFLICT DO NOTHING;

INSERT INTO allocation_elections (participant_id, fund_id, allocation_pct, effective_from, effective_to) VALUES
('P-1001', 'F-EQUITY', 60.0000, '2025-01-01', NULL),
('P-1001', 'F-BOND', 35.0000, '2025-01-01', NULL), -- intentionally totals 95% for exception exercise
('P-1002', 'F-FIXED', 25.0000, '2025-01-01', NULL),
('P-1002', 'F-EQUITY', 50.0000, '2025-01-01', NULL),
('P-1002', 'F-BOND', 25.0000, '2025-01-01', NULL),
('P-2001', 'F-EQUITY', 70.0000, '2025-01-01', NULL),
('P-2001', 'F-BOND', 30.0000, '2025-01-01', NULL)
ON CONFLICT DO NOTHING;

INSERT INTO fund_prices (fund_id, price_date, unit_value) VALUES
('F-FIXED', '2026-08-31', 10.00000000), ('F-FIXED', '2026-09-30', 10.05000000),
('F-EQUITY', '2026-08-31', 25.00000000), ('F-EQUITY', '2026-09-30', 26.00000000),
('F-BOND', '2026-08-31', 12.50000000), ('F-BOND', '2026-09-30', 12.40000000),
('F-LEGACY', '2026-08-31', 18.00000000), ('F-LEGACY', '2026-09-30', 18.10000000)
ON CONFLICT DO NOTHING;

INSERT INTO participant_positions (plan_id, participant_id, fund_id, valuation_date, units, account_value) VALUES
('PLN-UNI', 'P-1001', 'F-EQUITY', '2026-09-30', 100.00000000, 2600.00),
('PLN-UNI', 'P-1001', 'F-BOND', '2026-09-30', 80.00000000, 992.00),
('PLN-UNI', 'P-1002', 'F-FIXED', '2026-09-30', 150.00000000, 1507.50),
('PLN-UNI', 'P-1002', 'F-EQUITY', '2026-09-30', 40.00000000, 1040.00),
('PLN-HOSP', 'P-2001', 'F-EQUITY', '2026-09-30', 50.00000000, 1300.00),
('PLN-HOSP', 'P-2001', 'F-BOND', '2026-09-30', 30.00000000, 372.00)
ON CONFLICT DO NOTHING;

INSERT INTO omnibus_positions (fund_id, valuation_date, units, account_value) VALUES
('F-EQUITY', '2026-09-30', 190.00000000, 4940.00),
('F-BOND', '2026-09-30', 109.00000000, 1351.60), -- intentionally 1 unit above participant total
('F-FIXED', '2026-09-30', 150.00000000, 1507.50)
ON CONFLICT DO NOTHING;

INSERT INTO transactions (transaction_id, external_reference, plan_id, participant_id, fund_id,
    transaction_date, posted_at, transaction_type, amount, units, transaction_status, source_batch_id) VALUES
('TX-001', 'EXT-001', 'PLN-UNI', 'P-1001', 'F-EQUITY', '2026-09-05', '2026-09-05 14:01', 'CONTRIBUTION', 500.00, 19.23076923, 'POSTED', 'B-20260905'),
('TX-002', 'EXT-002', 'PLN-UNI', 'P-1001', 'F-BOND', '2026-09-05', '2026-09-05 14:02', 'CONTRIBUTION', 250.00, 20.16129032, 'POSTED', 'B-20260905'),
('TX-003', 'EXT-003', 'PLN-UNI', 'P-1002', 'F-FIXED', '2026-09-06', '2026-09-06 10:12', 'CONTRIBUTION', 300.00, 29.85074627, 'POSTED', 'B-20260906'),
('TX-004', 'EXT-004', 'PLN-UNI', 'P-1001', 'F-EQUITY', '2026-09-10', '2026-09-10 11:15', 'TRANSFER_OUT', 100.00, 3.84615385, 'POSTED', 'B-20260910'),
('TX-005', 'EXT-005', 'PLN-UNI', 'P-1001', 'F-BOND', '2026-09-10', '2026-09-10 11:15', 'TRANSFER_IN', 100.00, 8.06451613, 'POSTED', 'B-20260910'),
('TX-006', 'EXT-006', 'PLN-UNI', 'P-1002', 'F-EQUITY', '2026-09-12', NULL, 'DISTRIBUTION', 1200.00, 46.15384615, 'PENDING', 'B-20260912'),
('TX-007', 'EXT-007', 'PLN-HOSP', 'P-2001', 'F-EQUITY', '2026-09-15', '2026-09-15 09:45', 'CONTRIBUTION', 400.00, 15.38461538, 'POSTED', 'B-20260915'),
('TX-008', 'EXT-008', 'PLN-HOSP', 'P-2001', 'F-BOND', '2026-09-15', '2026-09-15 09:45', 'FEE', 5.00, 0.40322581, 'POSTED', 'B-20260915'),
('TX-009', 'EXT-DUP', 'PLN-UNI', 'P-1002', 'F-EQUITY', '2026-09-16', '2026-09-16 08:01', 'CONTRIBUTION', 75.00, 2.88461538, 'POSTED', 'B-20260916'),
('TX-010', 'EXT-DUP', 'PLN-UNI', 'P-1002', 'F-EQUITY', '2026-09-16', '2026-09-16 08:02', 'CONTRIBUTION', 75.00, 2.88461538, 'POSTED', 'B-20260916'),
('TX-011', 'EXT-011', 'PLN-UNI', 'UNKNOWN', 'F-EQUITY', '2026-09-18', NULL, 'CONTRIBUTION', 120.00, NULL, 'REJECTED', 'B-20260918'),
('TX-012', 'EXT-012', 'PLN-UNI', 'P-1001', 'F-LEGACY', '2026-09-19', NULL, 'CONTRIBUTION', 50.00, NULL, 'REJECTED', 'B-20260919'),
('TX-013', 'EXT-013', 'PLN-UNI', 'P-1001', 'F-EQUITY', '2026-08-18', '2026-08-18 09:00', 'CONTRIBUTION', 150.00, 6.00000000, 'POSTED', 'B-20260818')
ON CONFLICT DO NOTHING;

INSERT INTO policies (policy_id, product_code, issue_date, date_of_birth, face_amount,
    coverage_start, coverage_end, current_status, underwriting_class) VALUES
('L-100', 'TERM', '2018-01-01', '1985-06-10', 250000.00, '2018-01-01', '2048-01-01', 'IN_FORCE', 'PREFERRED'),
('L-101', 'TERM', '2019-06-01', '1984-02-20', 400000.00, '2019-06-01', '2049-06-01', 'CLAIMED', 'STANDARD'),
('L-102', 'UL_CONV', '2020-03-01', '1975-11-02', 300000.00, '2020-03-01', '2026-09-15', 'LAPSED', 'STANDARD'),
('L-103', 'TERM', '2016-07-01', '1966-07-12', 150000.00, '2016-07-01', '2026-07-01', 'LAPSED', 'STANDARD'),
('L-104', 'TERM', '2022-01-01', '1986-09-05', 200000.00, '2022-01-01', '2052-01-01', 'IN_FORCE', 'PREFERRED')
ON CONFLICT DO NOTHING;

INSERT INTO mortality_assumptions (product_code, attained_age, duration_year, qx, assumption_version, effective_from, effective_to) VALUES
('TERM', 39, 8, 0.0010000000, 'MORT-2026.1', '2026-01-01', NULL),
('TERM', 40, 7, 0.0012000000, 'MORT-2026.1', '2026-01-01', NULL),
('TERM', 60, 10, 0.0080000000, 'MORT-2026.1', '2026-01-01', NULL),
('UL_CONV', 50, 6, 0.0030000000, 'MORT-2026.1', '2026-01-01', NULL),
('TERM', 41, 8, 0.0011000000, 'MORT-2026.1', '2026-01-01', NULL),
('TERM', 42, 7, 0.0013000000, 'MORT-2026.1', '2026-01-01', NULL),
('TERM', 40, 4, 0.0009000000, 'MORT-2026.1', '2026-01-01', NULL)
ON CONFLICT DO NOTHING;

INSERT INTO policy_exposure (policy_id, exposure_month, attained_age, duration_year, exposure_years, face_amount, inforce_at_month_start) VALUES
('L-100', '2026-07-01', 41, 8, 0.08333333, 250000.00, true),
('L-100', '2026-08-01', 41, 8, 0.08333333, 250000.00, true),
('L-100', '2026-09-01', 41, 8, 0.08333333, 250000.00, true),
('L-101', '2026-09-01', 42, 7, 0.08333333, 400000.00, true),
('L-102', '2026-09-01', 50, 6, 0.08333333, 300000.00, true),
('L-104', '2026-09-01', 40, 4, 0.08333333, 200000.00, true)
ON CONFLICT DO NOTHING;

INSERT INTO death_claims (claim_id, policy_id, date_of_death, reported_date, benefit_amount, claim_status) VALUES
('CL-900', 'L-101', '2026-09-18', '2026-09-22', 400000.00, 'PAID'),
('CL-901', 'L-104', '2026-10-02', '2026-10-04', 200000.00, 'OPEN'),
('CL-902', 'L-103', '2026-08-15', '2026-08-17', 150000.00, 'DENIED')
ON CONFLICT DO NOTHING;

INSERT INTO claim_payments (payment_id, claim_id, payment_date, paid_amount) VALUES
('PAY-900-A', 'CL-900', '2026-10-05', 400000.00)
ON CONFLICT DO NOTHING;

INSERT INTO policy_status_events (policy_id, event_date, event_type) VALUES
('L-100', '2018-01-01', 'ISSUED'),
('L-101', '2019-06-01', 'ISSUED'),
('L-101', '2026-09-18', 'CLAIMED'),
('L-102', '2020-03-01', 'ISSUED'),
('L-103', '2016-07-01', 'ISSUED'),
('L-103', '2026-07-01', 'LAPSE'),
('L-102', '2026-09-15', 'LAPSE'),
('L-104', '2022-01-01', 'ISSUED')
ON CONFLICT DO NOTHING;

INSERT INTO reserve_snapshots (policy_id, valuation_date, reserve_amount, model_version) VALUES
('L-100', '2025-09-30', 4200.00, 'RES-2025.3'), ('L-100', '2026-09-30', 4550.00, 'RES-2026.3'),
('L-101', '2025-09-30', 7100.00, 'RES-2025.3'), ('L-101', '2026-09-30', 0.00, 'RES-2026.3'),
('L-102', '2025-09-30', 8200.00, 'RES-2025.3'), ('L-102', '2026-09-30', 9000.00, 'RES-2026.3'),
('L-104', '2025-09-30', 1800.00, 'RES-2025.3'), ('L-104', '2026-09-30', 2100.00, 'RES-2026.3')
ON CONFLICT DO NOTHING;

INSERT INTO reserve_scenarios (policy_id, valuation_date, scenario_name, reserve_amount, model_version) VALUES
('L-100', '2026-09-30', 'BASE', 4550.00, 'RES-2026.3'), ('L-100', '2026-09-30', 'MORTALITY_STRESS', 4700.00, 'RES-2026.3'),
('L-102', '2026-09-30', 'BASE', 9000.00, 'RES-2026.3'), ('L-102', '2026-09-30', 'MORTALITY_STRESS', 9300.00, 'RES-2026.3')
ON CONFLICT DO NOTHING;

INSERT INTO model_runs (run_id, product_code, valuation_date, model_version, run_status, approved_by, approved_at) VALUES
('RUN-001', 'TERM', '2026-09-30', 'RES-2026.3', 'SUCCEEDED', 'ACT-01', '2026-10-03 12:00'),
('RUN-002', 'UL_CONV', '2026-09-30', 'RES-2026.3', 'REVIEW', NULL, NULL),
('RUN-003', 'TERM', '2025-09-30', 'RES-2025.3', 'SUCCEEDED', 'ACT-02', '2025-10-04 12:00'),
('RUN-004', 'UL_CONV', '2025-09-30', 'RES-2025.3', 'SUCCEEDED', NULL, NULL)
ON CONFLICT DO NOTHING;

INSERT INTO annuity_exposure (annuity_id, valuation_month, attained_age, exposure_years, payout_type, covered_lives, annual_benefit) VALUES
('A-001', '2026-09-01', 72, 0.08333333, 'SINGLE_LIFE', 1, 18000.00),
('A-002', '2026-09-01', 75, 0.08333333, 'JOINT_LIFE', 2, 24000.00),
('A-003', '2026-09-01', 68, 0.08333333, 'SINGLE_LIFE', 1, 12000.00),
('A-004', '2026-09-01', 81, 0.08333333, 'SINGLE_LIFE', 1, 30000.00)
ON CONFLICT DO NOTHING;

INSERT INTO annuity_mortality_assumptions (attained_age, qx, assumption_version) VALUES
(68, 0.0200000000, 'ANN-MORT-2026.1'),
(72, 0.0300000000, 'ANN-MORT-2026.1'),
(75, 0.0400000000, 'ANN-MORT-2026.1'),
(81, 0.0700000000, 'ANN-MORT-2026.1')
ON CONFLICT DO NOTHING;

INSERT INTO annuity_death_events (annuity_id, date_of_death, life_number) VALUES
('A-004', '2026-09-20', 1)
ON CONFLICT DO NOTHING;

INSERT INTO sponsor_org_units (unit_id, parent_unit_id, plan_id, unit_name) VALUES
('OU-ROOT', NULL, 'PLN-UNI', 'Example University'),
('OU-ACADEMIC', 'OU-ROOT', 'PLN-UNI', 'Academic Division'),
('OU-LIBRARY', 'OU-ACADEMIC', 'PLN-UNI', 'Library'),
('OU-LABS', 'OU-ACADEMIC', 'PLN-UNI', 'Research Labs')
ON CONFLICT DO NOTHING;
