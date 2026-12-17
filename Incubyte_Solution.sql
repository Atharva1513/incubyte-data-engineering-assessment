CREATE TABLE IF NOT EXISTS raw_member (
  batch_id VARCHAR, source_ts TIMESTAMP_NTZ,
  source_file VARCHAR, row_num NUMBER,
  member_name VARCHAR, member_id VARCHAR,
  enrollment_date VARCHAR, last_flight_date VARCHAR,
  tier_code VARCHAR, agent_name VARCHAR, state VARCHAR,
  country VARCHAR, post_code VARCHAR, dob VARCHAR,
  is_active VARCHAR
);
CREATE TABLE IF NOT EXISTS raw_redemption (
  batch_id VARCHAR, payload VARIANT
);
CREATE TABLE IF NOT EXISTS member_current (
  member_id VARCHAR(18) NOT NULL PRIMARY KEY,
  member_name VARCHAR(255) NOT NULL,
  enroll_dt DATE NOT NULL, flight_dt DATE,
  tier VARCHAR(5), agent_name VARCHAR(255), state VARCHAR(5),
  country VARCHAR(5), post_code VARCHAR(5), dob DATE,
  flag VARCHAR(1), age NUMBER, stale_member BOOLEAN,
  source_ts TIMESTAMP_NTZ
);
CREATE TABLE IF NOT EXISTS member_quarantine (
  batch_id VARCHAR, source_file VARCHAR, row_num NUMBER,
  reason VARCHAR
);

CREATE TABLE IF NOT EXISTS table_india LIKE member_current;

CREATE TABLE IF NOT EXISTS table_usa LIKE member_current;

CREATE TABLE IF NOT EXISTS table_australia LIKE member_current;

CREATE TABLE IF NOT EXISTS table_canada LIKE member_current;

CREATE TABLE IF NOT EXISTS table_philippines LIKE member_current;

SET batch_id = 'demo';
SET as_of = '2024-01-15';
CREATE OR REPLACE TEMP TABLE staging AS
WITH typed AS (
 SELECT TRIM(member_id) member_id, TRIM(member_name) member_name,
  TRY_TO_DATE(enrollment_date,'YYYYMMDD') enroll_dt,
  TRY_TO_DATE(last_flight_date,'YYYYMMDD') flight_dt,
  UPPER(TRIM(tier_code)) tier, NULLIF(TRIM(agent_name),'') agent_name,
  TRIM(state) state,
  CASE UPPER(TRIM(country)) WHEN 'AU' THEN 'AUS'
   WHEN 'PHIL' THEN 'PHL' ELSE UPPER(TRIM(country)) END country,
  NULLIF(TRIM(post_code),'') post_code,
  TRY_TO_DATE(LPAD(dob,8,'0'),'DDMMYYYY') dob,
  UPPER(TRIM(is_active)) flag, source_ts, batch_id,
  source_file, row_num,
  NULLIF(TRIM(raw_member.dob),'') raw_dob,
  NULLIF(TRIM(last_flight_date),'') raw_flight
 FROM raw_member WHERE batch_id = $batch_id
), checked AS (
 SELECT *, CASE
  WHEN NULLIF(member_id,'') IS NULL OR LENGTH(member_id)>18
    THEN 'Invalid member ID'
  WHEN NULLIF(member_name,'') IS NULL OR LENGTH(member_name)>255
    THEN 'Invalid name'
  WHEN enroll_dt IS NULL OR enroll_dt > TO_DATE($as_of)
    THEN 'Invalid enrollment'
  WHEN country IS NULL OR country NOT IN ('IND','USA','AUS','CAN','PHL')
    THEN 'Unsupported country'
  WHEN source_ts IS NULL THEN 'Missing source timestamp'
  WHEN raw_dob IS NOT NULL AND (dob IS NULL OR dob > enroll_dt
    OR LENGTH(raw_dob) NOT IN (7,8)) THEN 'Invalid DOB'
  WHEN raw_flight IS NOT NULL AND (flight_dt IS NULL
    OR flight_dt < enroll_dt OR flight_dt > TO_DATE($as_of))
    THEN 'Invalid flight date'
  WHEN LENGTH(tier)>5 OR LENGTH(agent_name)>255 OR LENGTH(state)>5
    OR LENGTH(flag)>1 THEN 'Invalid field length'
  WHEN post_code IS NOT NULL AND NOT REGEXP_LIKE(post_code,'[0-9]{1,5}')
    THEN 'Invalid post code'
 END reason FROM typed
)
SELECT *, DATEDIFF(year,dob,TO_DATE($as_of)) -
 IFF(TO_CHAR(TO_DATE($as_of),'MMDD') < TO_CHAR(dob,'MMDD'),1,0) age,
 DATEDIFF(day,flight_dt,TO_DATE($as_of)) > 90 stale_member
FROM checked;
INSERT INTO member_quarantine
SELECT batch_id,source_file,row_num,reason FROM staging
WHERE reason IS NOT NULL;

SELECT member_id,source_ts FROM staging WHERE reason IS NULL
GROUP BY member_id,source_ts
HAVING COUNT(DISTINCT HASH(member_name,enroll_dt,flight_dt,tier,
 agent_name,state,country,post_code,dob,flag)) > 1;
CREATE OR REPLACE TEMP TABLE winners AS
SELECT member_id,member_name,enroll_dt,flight_dt,tier,agent_name,
 state,country,post_code,dob,flag,age,stale_member,source_ts
FROM staging WHERE reason IS NULL
QUALIFY ROW_NUMBER() OVER (PARTITION BY member_id
 ORDER BY source_ts DESC,source_file DESC,row_num DESC)=1;
CREATE OR REPLACE TEMP TABLE changes AS
SELECT w.* FROM winners w LEFT JOIN member_current m
 ON w.member_id=m.member_id
WHERE m.member_id IS NULL OR w.source_ts > m.source_ts;
BEGIN TRANSACTION;
DELETE FROM member_current USING changes
WHERE member_current.member_id=changes.member_id;
INSERT INTO member_current SELECT * FROM changes;

DELETE FROM table_india USING changes
WHERE table_india.member_id=changes.member_id;
INSERT INTO table_india SELECT * FROM changes WHERE country='IND';

DELETE FROM table_usa USING changes
WHERE table_usa.member_id=changes.member_id;
INSERT INTO table_usa SELECT * FROM changes WHERE country='USA';

DELETE FROM table_australia USING changes
WHERE table_australia.member_id=changes.member_id;
INSERT INTO table_australia SELECT * FROM changes WHERE country='AUS';

DELETE FROM table_canada USING changes
WHERE table_canada.member_id=changes.member_id;
INSERT INTO table_canada SELECT * FROM changes WHERE country='CAN';

DELETE FROM table_philippines USING changes
WHERE table_philippines.member_id=changes.member_id;
INSERT INTO table_philippines SELECT * FROM changes WHERE country='PHL';

COMMIT;

CREATE TABLE IF NOT EXISTS redemption_current (
 member_id VARCHAR, txn_id VARCHAR, feed_dt DATE, txn_dt DATE,
 partner VARCHAR, miles NUMBER, status VARCHAR,
 PRIMARY KEY(member_id,txn_id)
);
CREATE OR REPLACE TEMP TABLE redemption_stage AS
SELECT r.payload:member_id::VARCHAR member_id,
 f.value:txn_id::VARCHAR txn_id,
 TRY_TO_DATE(r.payload:feed_date::VARCHAR,'YYYYMMDD') feed_dt,
 TRY_TO_DATE(f.value:txn_date::VARCHAR,'YYYYMMDD') txn_dt,
 f.value:partner::VARCHAR partner,
 TRY_TO_NUMBER(f.value:miles_redeemed::VARCHAR) miles,
 f.value:status::VARCHAR status
FROM raw_redemption r, LATERAL FLATTEN(INPUT=>r.payload:redemptions) f
WHERE r.batch_id=$batch_id;
-- Reject invalid rows and conflicting same-date versions before merge.
MERGE INTO redemption_current t USING (
 SELECT * FROM redemption_stage
 WHERE NULLIF(TRIM(member_id),'') IS NOT NULL
 AND NULLIF(TRIM(txn_id),'') IS NOT NULL AND feed_dt IS NOT NULL
 AND txn_dt <= feed_dt AND miles > 0 AND partner IS NOT NULL
 AND status IN ('COMPLETED','PENDING')
 QUALIFY ROW_NUMBER() OVER(PARTITION BY member_id,txn_id
 ORDER BY feed_dt DESC)=1
) s ON t.member_id=s.member_id AND t.txn_id=s.txn_id
WHEN MATCHED AND s.feed_dt>t.feed_dt THEN UPDATE ALL BY NAME
WHEN NOT MATCHED THEN INSERT ALL BY NAME;
SELECT r.*,m.member_name,m.country,m.tier
FROM redemption_current r LEFT JOIN member_current m
 ON r.member_id=m.member_id;

SELECT member_id,COUNT(*) FROM member_current
GROUP BY member_id HAVING COUNT(*)>1;
WITH all_targets AS (
 SELECT member_id FROM table_india UNION ALL
 SELECT member_id FROM table_usa UNION ALL
 SELECT member_id FROM table_australia UNION ALL
 SELECT member_id FROM table_canada UNION ALL
 SELECT member_id FROM table_philippines
)
SELECT member_id,COUNT(*) FROM all_targets
GROUP BY member_id HAVING COUNT(*)>1;