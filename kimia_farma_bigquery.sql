-- =====================================================================================
-- KIMIA FARMA - BIG DATA ANALYTICS FINAL TASK
-- Performance Analytics: Analisis Kinerja Bisnis Kimia Farma Tahun 2020-2023
-- Project GCP   : Rakamin_KF_Analytics
-- Dataset       : kimia_farma
-- Author        : Muhammad Hilmi Thabibi
-- =====================================================================================
-- CATATAN IMPORT:
-- Sebelum menjalankan syntax di bawah, 4 file berikut sudah diimport sebagai native
-- table (schema auto-detect) ke dataset `dataset` dengan nama
-- tabel = nama file tanpa ".csv":
--   kf_final_transaction , kf_inventory , kf_kantor_cabang , kf_product
-- =====================================================================================


-- =====================================================================================
-- 1. TABEL ANALISA
-- Menggabungkan kf_final_transaction + kf_kantor_cabang + kf_product, lalu menghitung
-- kolom turunan (persentase_gross_laba, nett_sales, nett_profit) sesuai ketentuan brief.
--
-- Catatan validasi data: kolom `price` pada kf_final_transaction terbukti IDENTIK
-- dengan kolom `price` pada kf_product untuk setiap product_id yang sama (dicek pada
-- 672.458 baris, 0 selisih) -- sehingga actual_price diambil dari harga master produk
-- (kf_product.price) sesuai maksud "harga obat" pada data dictionary.
-- =====================================================================================

CREATE OR REPLACE TABLE `dataset.tabel_analisa` AS

WITH joined AS (
  SELECT
    t.transaction_id,
    t.date,                                    
    t.branch_id,
    c.branch_name,
    c.kota,
    c.provinsi,
    c.rating                         AS rating_cabang,
    t.customer_name,
    t.product_id,
    p.product_name,
    p.price                          AS actual_price,
    t.discount_percentage,
    t.rating                         AS rating_transaksi
  FROM `dataset.kf_final_transaction` AS t
  LEFT JOIN `dataset.kf_kantor_cabang` AS c
    ON t.branch_id = c.branch_id
  LEFT JOIN `dataset.kf_product` AS p
    ON t.product_id = p.product_id
),

with_laba AS (
  SELECT
    *,
    CASE
      WHEN actual_price <= 50000                            THEN 0.10
      WHEN actual_price >  50000  AND actual_price <= 100000 THEN 0.15
      WHEN actual_price >  100000 AND actual_price <= 300000 THEN 0.20
      WHEN actual_price >  300000 AND actual_price <= 500000 THEN 0.25
      WHEN actual_price >  500000                            THEN 0.30
    END AS persentase_gross_laba
  FROM joined
)

SELECT
  transaction_id,
  date,
  branch_id,
  branch_name,
  kota,
  provinsi,
  rating_cabang,
  customer_name,
  product_id,
  product_name,
  actual_price,
  discount_percentage,
  persentase_gross_laba,
  ROUND(actual_price * (1 - discount_percentage), 2)                        AS nett_sales,
  ROUND(actual_price * (1 - discount_percentage) * persentase_gross_laba, 2) AS nett_profit,
  rating_transaksi
FROM with_laba;


-- =====================================================================================
-- 2. QUERY PENDUKUNG DASHBOARD PERFORMANCE ANALYTICS
-- Semua query di bawah dijalankan di atas `tabel_analisa` dan menjadi basis setiap
-- visual pada dashboard Looker Studio.
-- =====================================================================================

-- 2.1 Perbandingan pendapatan Kimia Farma dari tahun ke tahun
SELECT
  EXTRACT(YEAR FROM date)  AS tahun,
  SUM(nett_sales)          AS total_nett_sales,
  SUM(nett_profit)         AS total_nett_profit,
  COUNT(transaction_id)    AS jumlah_transaksi
FROM `dataset.tabel_analisa`
GROUP BY tahun
ORDER BY tahun;

-- 2.2 Top 10 total transaksi per provinsi
SELECT
  provinsi,
  COUNT(transaction_id) AS jumlah_transaksi
FROM `dataset.tabel_analisa`
GROUP BY provinsi
ORDER BY jumlah_transaksi DESC
LIMIT 10;

-- 2.3 Top 10 nett sales per provinsi
SELECT
  provinsi,
  SUM(nett_sales) AS total_nett_sales
FROM `dataset.tabel_analisa`
GROUP BY provinsi
ORDER BY total_nett_sales DESC
LIMIT 10;

-- 2.4 Top 5 cabang dengan rating cabang TERTINGGI namun rata-rata rating transaksi
--     TERENDAH (gap terbesar antara rating_cabang dan avg rating_transaksi)
SELECT
  branch_id,
  branch_name,
  kota,
  provinsi,
  rating_cabang,
  AVG(rating_transaksi)                    AS avg_rating_transaksi,
  COUNT(transaction_id)                    AS jumlah_transaksi,
  rating_cabang - AVG(rating_transaksi)    AS gap
FROM `dataset.tabel_analisa`
GROUP BY branch_id, branch_name, kota, provinsi, rating_cabang
ORDER BY gap DESC
LIMIT 5;

-- 2.5 Total profit per provinsi (basis Indonesia's Geo Map)
SELECT
  provinsi,
  SUM(nett_profit) AS total_nett_profit
FROM `dataset.tabel_analisa`
GROUP BY provinsi
ORDER BY total_nett_profit DESC;

-- 2.6 Performa per kategori produk (dari join ke kf_product.product_category)
SELECT
  p.product_category,
  SUM(a.nett_sales)        AS total_nett_sales,
  SUM(a.nett_profit)       AS total_nett_profit,
  COUNT(a.transaction_id)  AS jumlah_transaksi
FROM `dataset.tabel_analisa` a
LEFT JOIN `dataset.kf_product` p
  ON a.product_id = p.product_id
GROUP BY p.product_category
ORDER BY total_nett_profit DESC;

-- 2.7 Performa per kategori cabang (Apotek / Klinik & Apotek / Klinik-Apotek-Laboratorium)
SELECT
  c.branch_category,
  SUM(a.nett_sales)              AS total_nett_sales,
  SUM(a.nett_profit)             AS total_nett_profit,
  COUNT(a.transaction_id)        AS jumlah_transaksi,
  COUNT(DISTINCT a.branch_id)    AS jumlah_cabang
FROM `dataset.tabel_analisa` a
LEFT JOIN `dataset.kf_kantor_cabang` c
  ON a.branch_id = c.branch_id
GROUP BY c.branch_category
ORDER BY total_nett_profit DESC;

-- 2.8 Snapshot kondisi stok (dari kf_inventory) per kategori cabang
SELECT
  c.branch_category,
  SUM(i.opname_stock)   AS total_stok,
  ROUND(AVG(i.opname_stock), 1) AS rata_rata_stok,
  COUNT(*)              AS jumlah_baris_inventory
FROM `dataset.kf_inventory` i
LEFT JOIN `dataset.kf_kantor_cabang` c
  ON i.branch_id = c.branch_id
GROUP BY c.branch_category
ORDER BY total_stok DESC;
