-- =====================================================================
-- HỆ THỐNG QUẢN LÝ DỰ ÁN, CHẤM CÔNG & TÍNH LƯƠNG  (PostgreSQL 14+)
-- Tên bảng giữ theo đề bài; tên thuộc tính: tiếng Việt không dấu, snake_case
-- Quy ước: tiền NUMERIC(18,2), giờ NUMERIC(6,2), đơn giá/hệ số NUMERIC(18,4)
-- =====================================================================

-- ---------- ENUM ----------
CREATE TYPE vai_tro_he_thong   AS ENUM ('ADMIN','PM','NHAN_VIEN','KE_TOAN');
CREATE TYPE trang_thai_du_an   AS ENUM ('LAP_KE_HOACH','DANG_CHAY','TAM_DUNG','HOAN_THANH','HUY');
CREATE TYPE trang_thai_cong_viec AS ENUM ('CAN_LAM','DANG_LAM','CHO_REVIEW','HOAN_THANH','BI_CHAN');
CREATE TYPE muc_uu_tien        AS ENUM ('THAP','TRUNG_BINH','CAO','KHAN_CAP');
CREATE TYPE trang_thai_duyet   AS ENUM ('NHAP','DA_NOP','DA_DUYET','TU_CHOI','DA_KHOA');
CREATE TYPE loai_ngay          AS ENUM ('NGAY_THUONG','CUOI_TUAN','NGAY_LE');
CREATE TYPE kieu_lam_tron      AS ENUM ('NUA_LEN','NUA_CHAN','LEN','XUONG');
CREATE TYPE trang_thai_luong   AS ENUM ('NHAP','DA_TINH','DA_DUYET','DA_TRA','HUY');

-- =====================================================================
-- 1. NGƯỜI DÙNG & PHÂN QUYỀN
-- =====================================================================
CREATE TABLE departments (
  id              BIGSERIAL PRIMARY KEY,
  ma_phong_ban    VARCHAR(20) UNIQUE NOT NULL,
  ten_phong_ban   VARCHAR(150) NOT NULL
);

CREATE TABLE users (
  id              BIGSERIAL PRIMARY KEY,
  ma_nhan_vien    VARCHAR(20) UNIQUE NOT NULL,
  ho_ten          VARCHAR(150) NOT NULL,
  email           VARCHAR(150) UNIQUE NOT NULL,
  mat_khau_hash   VARCHAR(255) NOT NULL,
  phong_ban_id    BIGINT REFERENCES departments(id),
  quan_ly_id      BIGINT REFERENCES users(id),          -- người duyệt mặc định
  ngay_vao_lam    DATE,
  dang_hoat_dong  BOOLEAN NOT NULL DEFAULT TRUE,
  ngay_tao        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE user_roles (
  nguoi_dung_id   BIGINT REFERENCES users(id) ON DELETE CASCADE,
  vai_tro         vai_tro_he_thong NOT NULL,
  PRIMARY KEY (nguoi_dung_id, vai_tro)
);

-- Quyền chi tiết (vd: luong.xem_tat_ca, luong.duyet, bang_cong.duyet)
CREATE TABLE permissions (
  ma_quyen        VARCHAR(60) PRIMARY KEY,
  mo_ta           VARCHAR(255)
);
CREATE TABLE role_permissions (
  vai_tro         vai_tro_he_thong,
  ma_quyen        VARCHAR(60) REFERENCES permissions(ma_quyen),
  PRIMARY KEY (vai_tro, ma_quyen)
);

-- =====================================================================
-- 2. DỰ ÁN, GÓI VIỆC, CÔNG VIỆC, PHÂN CÔNG
-- =====================================================================
CREATE TABLE projects (
  id                 BIGSERIAL PRIMARY KEY,
  ma_du_an           VARCHAR(30) UNIQUE NOT NULL,
  ten_du_an          VARCHAR(200) NOT NULL,
  ten_khach_hang     VARCHAR(200),
  quan_ly_du_an_id   BIGINT NOT NULL REFERENCES users(id),
  trang_thai         trang_thai_du_an NOT NULL DEFAULT 'LAP_KE_HOACH',
  ngay_bat_dau       DATE,
  ngay_ket_thuc      DATE,
  ngan_sach_gio      NUMERIC(10,2),
  ngan_sach_tien     NUMERIC(18,2),
  ngay_tao           TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (ngay_ket_thuc IS NULL OR ngay_ket_thuc >= ngay_bat_dau)
);

CREATE TABLE project_members (
  du_an_id        BIGINT REFERENCES projects(id) ON DELETE CASCADE,
  nguoi_dung_id   BIGINT REFERENCES users(id),
  vai_tro_du_an   VARCHAR(50),                   -- Dev, QA, BA...
  ngay_tham_gia   DATE NOT NULL DEFAULT CURRENT_DATE,
  ngay_roi        DATE,
  PRIMARY KEY (du_an_id, nguoi_dung_id)
);

CREATE TABLE work_packages (
  id              BIGSERIAL PRIMARY KEY,
  du_an_id        BIGINT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  ma_goi_viec     VARCHAR(30) NOT NULL,
  ten_goi_viec    VARCHAR(200) NOT NULL,
  ngan_sach_gio   NUMERIC(10,2),
  ngay_bat_dau    DATE,
  ngay_ket_thuc   DATE,
  UNIQUE (du_an_id, ma_goi_viec)
);

CREATE TABLE tasks (
  id                BIGSERIAL PRIMARY KEY,
  du_an_id          BIGINT NOT NULL REFERENCES projects(id) ON DELETE CASCADE,
  goi_viec_id       BIGINT REFERENCES work_packages(id),
  cong_viec_cha_id  BIGINT REFERENCES tasks(id),
  tieu_de           VARCHAR(255) NOT NULL,
  mo_ta             TEXT,
  trang_thai        trang_thai_cong_viec NOT NULL DEFAULT 'CAN_LAM',
  do_uu_tien        muc_uu_tien NOT NULL DEFAULT 'TRUNG_BINH',
  vi_tri_kanban     NUMERIC(20,10) NOT NULL DEFAULT 0,   -- thứ tự kéo-thả
  gio_uoc_tinh      NUMERIC(8,2),
  gio_con_lai       NUMERIC(8,2),                        -- dùng cho burn-down
  han_hoan_thanh    DATE,
  nguoi_tao_id      BIGINT REFERENCES users(id),
  ngay_tao          TIMESTAMPTZ NOT NULL DEFAULT now(),
  ngay_hoan_thanh   TIMESTAMPTZ
);
CREATE INDEX idx_tasks_kanban ON tasks(du_an_id, trang_thai, vi_tri_kanban);

CREATE TABLE task_assignments (
  cong_viec_id    BIGINT REFERENCES tasks(id) ON DELETE CASCADE,
  nguoi_dung_id   BIGINT REFERENCES users(id),
  gio_ke_hoach    NUMERIC(8,2),
  nguoi_giao_id   BIGINT REFERENCES users(id),
  ngay_giao       TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (cong_viec_id, nguoi_dung_id)
);

-- Lịch sử đổi trạng thái / giờ còn lại
CREATE TABLE task_history (
  id                  BIGSERIAL PRIMARY KEY,
  cong_viec_id        BIGINT NOT NULL REFERENCES tasks(id) ON DELETE CASCADE,
  nguoi_thay_doi_id   BIGINT REFERENCES users(id),
  trang_thai_cu       trang_thai_cong_viec,
  trang_thai_moi      trang_thai_cong_viec,
  gio_con_lai         NUMERIC(8,2),
  thoi_diem_thay_doi  TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Ảnh chụp cuối ngày (job chạy đêm) cho báo cáo burn-down
CREATE TABLE burndown_snapshots (
  du_an_id            BIGINT REFERENCES projects(id) ON DELETE CASCADE,
  ngay_chup           DATE,
  tong_gio_uoc_tinh   NUMERIC(10,2) NOT NULL,
  gio_con_lai         NUMERIC(10,2) NOT NULL,
  gio_da_ghi          NUMERIC(10,2) NOT NULL,
  so_viec_chua_xong   INT NOT NULL,
  PRIMARY KEY (du_an_id, ngay_chup)
);

-- =====================================================================
-- 3. TIMESHEET (BẢNG CÔNG) & PHÊ DUYỆT
-- =====================================================================
CREATE TABLE holidays (
  ngay_le         DATE PRIMARY KEY,
  ten_ngay_le     VARCHAR(150) NOT NULL
);

-- Một bảng công = một nhân viên trong một kỳ (ngày hoặc tuần)
CREATE TABLE timesheets (
  id               BIGSERIAL PRIMARY KEY,
  nguoi_dung_id    BIGINT NOT NULL REFERENCES users(id),
  ky_bat_dau       DATE NOT NULL,
  ky_ket_thuc      DATE NOT NULL,
  trang_thai       trang_thai_duyet NOT NULL DEFAULT 'NHAP',
  tong_gio         NUMERIC(6,2) NOT NULL DEFAULT 0,
  ngay_nop         TIMESTAMPTZ,
  nguoi_duyet_id   BIGINT REFERENCES users(id),
  ngay_duyet       TIMESTAMPTZ,
  ly_do_tu_choi    TEXT,
  phien_ban        INT NOT NULL DEFAULT 1,           -- chống ghi đè đồng thời
  UNIQUE (nguoi_dung_id, ky_bat_dau),
  CHECK (ky_ket_thuc >= ky_bat_dau)
);

CREATE TABLE timesheet_entries (
  id              BIGSERIAL PRIMARY KEY,
  bang_cong_id    BIGINT NOT NULL REFERENCES timesheets(id) ON DELETE CASCADE,
  ngay_lam        DATE NOT NULL,
  du_an_id        BIGINT NOT NULL REFERENCES projects(id),
  cong_viec_id    BIGINT REFERENCES tasks(id),
  so_gio          NUMERIC(5,2) NOT NULL CHECK (so_gio > 0 AND so_gio <= 24),
  la_tang_ca      BOOLEAN NOT NULL DEFAULT FALSE,
  loai_ngay       loai_ngay NOT NULL DEFAULT 'NGAY_THUONG',
  la_ca_dem       BOOLEAN NOT NULL DEFAULT FALSE,
  ghi_chu         VARCHAR(500),
  lo_nhap_id      BIGINT,                            -- nếu nhập từ file
  ngay_tao        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_chi_tiet_cong_ngay  ON timesheet_entries(ngay_lam);
CREATE INDEX idx_chi_tiet_cong_du_an ON timesheet_entries(du_an_id, ngay_lam);

-- Nhật ký phê duyệt dùng chung: bảng công, nghỉ phép, tăng ca, bảng lương
CREATE TABLE approval_logs (
  id                   BIGSERIAL PRIMARY KEY,
  loai_doi_tuong       VARCHAR(30) NOT NULL,   -- BANG_CONG | NGHI_PHEP | TANG_CA | BANG_LUONG
  doi_tuong_id         BIGINT NOT NULL,
  trang_thai_tu        trang_thai_duyet,
  trang_thai_den       trang_thai_duyet NOT NULL,
  nguoi_thuc_hien_id   BIGINT NOT NULL REFERENCES users(id),
  nhan_xet             TEXT,
  thoi_diem            TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX idx_nhat_ky_duyet ON approval_logs(loai_doi_tuong, doi_tuong_id);

-- =====================================================================
-- 4. NGHỈ PHÉP & TĂNG CA
-- =====================================================================
CREATE TABLE leave_types (
  id                  SERIAL PRIMARY KEY,
  ma_loai             VARCHAR(20) UNIQUE NOT NULL,   -- PHEP_NAM, OM, KHONG_LUONG...
  ten_loai            VARCHAR(100) NOT NULL,
  co_huong_luong      BOOLEAN NOT NULL DEFAULT TRUE,
  ty_le_huong_luong   NUMERIC(5,4) NOT NULL DEFAULT 1.0000,  -- vd nghỉ ốm 0.75
  so_ngay_mac_dinh    NUMERIC(5,2)
);

CREATE TABLE leave_balances (
  nguoi_dung_id        BIGINT REFERENCES users(id),
  loai_nghi_id         INT REFERENCES leave_types(id),
  nam                  SMALLINT,
  so_ngay_duoc_huong   NUMERIC(5,2) NOT NULL,
  so_ngay_chuyen_sang  NUMERIC(5,2) NOT NULL DEFAULT 0,
  so_ngay_da_dung      NUMERIC(5,2) NOT NULL DEFAULT 0,
  PRIMARY KEY (nguoi_dung_id, loai_nghi_id, nam)
);

CREATE TABLE leaves (
  id               BIGSERIAL PRIMARY KEY,
  nguoi_dung_id    BIGINT NOT NULL REFERENCES users(id),
  loai_nghi_id     INT NOT NULL REFERENCES leave_types(id),
  tu_ngay          DATE NOT NULL,
  den_ngay         DATE NOT NULL,
  so_gio           NUMERIC(6,2) NOT NULL,           -- hỗ trợ nghỉ nửa ngày
  ly_do            TEXT,
  trang_thai       trang_thai_duyet NOT NULL DEFAULT 'DA_NOP',
  nguoi_duyet_id   BIGINT REFERENCES users(id),
  ngay_duyet       TIMESTAMPTZ,
  CHECK (den_ngay >= tu_ngay)
);

-- Đăng ký tăng ca trước (tuỳ chọn); giờ thực tế vẫn ghi ở timesheet_entries
CREATE TABLE overtime_requests (
  id               BIGSERIAL PRIMARY KEY,
  nguoi_dung_id    BIGINT NOT NULL REFERENCES users(id),
  du_an_id         BIGINT REFERENCES projects(id),
  ngay_tang_ca     DATE NOT NULL,
  so_gio_du_kien   NUMERIC(5,2) NOT NULL,
  ly_do            TEXT,
  trang_thai       trang_thai_duyet NOT NULL DEFAULT 'DA_NOP',
  nguoi_duyet_id   BIGINT REFERENCES users(id)
);

-- =====================================================================
-- 5. CHÍNH SÁCH LƯƠNG
-- =====================================================================
CREATE TABLE payroll_policies (
  id                   SERIAL PRIMARY KEY,
  ten_chinh_sach       VARCHAR(150) NOT NULL,
  don_vi_tien_te       CHAR(3) NOT NULL DEFAULT 'VND',
  so_gio_chuan_ngay    NUMERIC(4,2) NOT NULL DEFAULT 8,
  lam_tron_phut        SMALLINT NOT NULL DEFAULT 15,        -- làm tròn giờ theo 15'
  kieu_lam_tron_gio    kieu_lam_tron NOT NULL DEFAULT 'XUONG',
  so_chu_so_thap_phan  SMALLINT NOT NULL DEFAULT 0,         -- VND: 0 số lẻ
  kieu_lam_tron_tien   kieu_lam_tron NOT NULL DEFAULT 'NUA_LEN',
  hieu_luc_tu          DATE NOT NULL,
  hieu_luc_den         DATE,
  dang_ap_dung         BOOLEAN NOT NULL DEFAULT TRUE
);

-- Hệ số tăng ca / ca đêm / ngày lễ
CREATE TABLE payroll_policy_rules (
  id               SERIAL PRIMARY KEY,
  chinh_sach_id    INT NOT NULL REFERENCES payroll_policies(id) ON DELETE CASCADE,
  ma_quy_tac       VARCHAR(30) NOT NULL,   -- TC_NGAY_THUONG, TC_CUOI_TUAN, TC_NGAY_LE, CA_DEM
  he_so            NUMERIC(6,4) NOT NULL,  -- 1.5000, 2.0000, 3.0000, 0.3000
  UNIQUE (chinh_sach_id, ma_quy_tac)
);

-- Đơn giá giờ & hệ số lương theo thời gian hiệu lực (giữ lịch sử)
CREATE TABLE employee_pay_rates (
  id                BIGSERIAL PRIMARY KEY,
  nguoi_dung_id     BIGINT NOT NULL REFERENCES users(id),
  chinh_sach_id     INT NOT NULL REFERENCES payroll_policies(id),
  don_gia_gio       NUMERIC(18,4) NOT NULL CHECK (don_gia_gio >= 0),
  he_so_luong       NUMERIC(6,4) NOT NULL DEFAULT 1.0000,
  phu_cap_co_dinh   NUMERIC(18,2) NOT NULL DEFAULT 0,
  hieu_luc_tu       DATE NOT NULL,
  hieu_luc_den      DATE,
  UNIQUE (nguoi_dung_id, hieu_luc_tu)
);

-- =====================================================================
-- 6. KỲ LƯƠNG, BẢNG LƯƠNG, PHIẾU LƯƠNG
-- =====================================================================
CREATE TABLE payroll_periods (
  id              SERIAL PRIMARY KEY,
  ma_ky           VARCHAR(20) UNIQUE NOT NULL,   -- 2026-12
  ngay_bat_dau    DATE NOT NULL,
  ngay_ket_thuc   DATE NOT NULL,
  da_khoa         BOOLEAN NOT NULL DEFAULT FALSE, -- khoá: không sửa bảng công trong kỳ
  UNIQUE (ngay_bat_dau, ngay_ket_thuc)
);

CREATE TABLE payroll_runs (
  id                    BIGSERIAL PRIMARY KEY,
  ky_luong_id           INT NOT NULL REFERENCES payroll_periods(id),
  lan_chay              SMALLINT NOT NULL DEFAULT 1,  -- tính lại -> lần chạy mới
  trang_thai            trang_thai_luong NOT NULL DEFAULT 'NHAP',
  anh_chup_chinh_sach   JSONB NOT NULL,               -- chụp chính sách lúc tính
  tong_thu_nhap         NUMERIC(18,2) NOT NULL DEFAULT 0,
  tong_thuc_linh        NUMERIC(18,2) NOT NULL DEFAULT 0,
  nguoi_tinh_id         BIGINT REFERENCES users(id),
  thoi_diem_tinh        TIMESTAMPTZ,
  nguoi_duyet_id        BIGINT REFERENCES users(id),
  ngay_duyet            TIMESTAMPTZ,
  UNIQUE (ky_luong_id, lan_chay)
);

CREATE TABLE payslips (
  id                  BIGSERIAL PRIMARY KEY,
  lan_tinh_luong_id   BIGINT NOT NULL REFERENCES payroll_runs(id) ON DELETE CASCADE,
  nguoi_dung_id       BIGINT NOT NULL REFERENCES users(id),
  don_gia_gio         NUMERIC(18,4) NOT NULL,   -- chụp lại tại lúc tính
  he_so_luong         NUMERIC(6,4)  NOT NULL,   -- chụp lại tại lúc tính
  gio_thuong          NUMERIC(8,2) NOT NULL DEFAULT 0,
  gio_tang_ca         NUMERIC(8,2) NOT NULL DEFAULT 0,
  gio_nghi_co_luong   NUMERIC(8,2) NOT NULL DEFAULT 0,
  tong_thu_nhap       NUMERIC(18,2) NOT NULL DEFAULT 0,
  tong_khau_tru       NUMERIC(18,2) NOT NULL DEFAULT 0,
  thuc_linh           NUMERIC(18,2) NOT NULL DEFAULT 0,
  duong_dan_pdf       VARCHAR(500),
  ngay_tao_pdf        TIMESTAMPTZ,
  UNIQUE (lan_tinh_luong_id, nguoi_dung_id)
);

-- Dòng chi tiết phiếu lương; có du_an_id -> tính chi phí theo dự án
CREATE TABLE payslip_lines (
  id                      BIGSERIAL PRIMARY KEY,
  phieu_luong_id          BIGINT NOT NULL REFERENCES payslips(id) ON DELETE CASCADE,
  loai_dong               VARCHAR(30) NOT NULL,  -- GIO_THUONG, TC_NGAY_THUONG, NGHI_CO_LUONG, PHU_CAP, KHAU_TRU
  du_an_id                BIGINT REFERENCES projects(id),
  so_gio                  NUMERIC(8,2),
  don_gia                 NUMERIC(18,4),
  he_so                   NUMERIC(6,4) NOT NULL DEFAULT 1,
  so_tien_chua_lam_tron   NUMERIC(20,6) NOT NULL,   -- để đối soát
  so_tien                 NUMERIC(18,2) NOT NULL,   -- sau làm tròn
  dien_giai               VARCHAR(255)
);
CREATE INDEX idx_dong_luong_du_an ON payslip_lines(du_an_id);

-- =====================================================================
-- 7. NHẬP / XUẤT FILE & NHẬT KÝ
-- =====================================================================
CREATE TABLE import_batches (
  id                   BIGSERIAL PRIMARY KEY,
  loai_nhap            VARCHAR(30) NOT NULL,   -- BANG_CONG, NHAN_VIEN, CONG_VIEC, DON_GIA
  ten_file             VARCHAR(255) NOT NULL,
  nguoi_tai_len_id     BIGINT NOT NULL REFERENCES users(id),
  tong_so_dong         INT,
  so_dong_thanh_cong   INT,
  so_dong_loi          INT,
  trang_thai           VARCHAR(20) NOT NULL DEFAULT 'CHO_XU_LY', -- CHO_XU_LY, DA_KIEM_TRA, DA_GHI, THAT_BAI
  ngay_tao             TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE import_errors (
  id            BIGSERIAL PRIMARY KEY,
  lo_nhap_id    BIGINT NOT NULL REFERENCES import_batches(id) ON DELETE CASCADE,
  so_dong       INT NOT NULL,
  ten_cot       VARCHAR(60),
  thong_bao     VARCHAR(500) NOT NULL,
  du_lieu_goc   JSONB
);
ALTER TABLE timesheet_entries
  ADD CONSTRAINT fk_chi_tiet_lo_nhap FOREIGN KEY (lo_nhap_id) REFERENCES import_batches(id);

CREATE TABLE export_logs (
  id                  BIGSERIAL PRIMARY KEY,
  loai_xuat           VARCHAR(30) NOT NULL,   -- BANG_LUONG_CSV, BANG_CONG_CSV
  lan_tinh_luong_id   BIGINT REFERENCES payroll_runs(id),
  nguoi_xuat_id       BIGINT NOT NULL REFERENCES users(id),
  ten_file            VARCHAR(255),
  ma_kiem_tra         VARCHAR(64),            -- SHA-256 để kế toán đối chiếu
  thoi_diem_xuat      TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE audit_logs (
  id                   BIGSERIAL PRIMARY KEY,
  ten_bang             VARCHAR(60) NOT NULL,
  ban_ghi_id           BIGINT NOT NULL,
  hanh_dong            VARCHAR(10) NOT NULL,   -- THEM/SUA/XOA
  du_lieu_cu           JSONB,
  du_lieu_moi          JSONB,
  nguoi_thuc_hien_id   BIGINT REFERENCES users(id),
  thoi_diem            TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- =====================================================================
-- 8. RÀNG BUỘC NGHIỆP VỤ (TRIGGER)
-- =====================================================================
CREATE OR REPLACE FUNCTION trg_kiem_tra_chi_tiet_cong() RETURNS TRIGGER AS $$
DECLARE v_nguoi_dung BIGINT; v_trang_thai trang_thai_duyet; v_tong NUMERIC;
BEGIN
  SELECT nguoi_dung_id, trang_thai INTO v_nguoi_dung, v_trang_thai
    FROM timesheets WHERE id = NEW.bang_cong_id;
  IF v_trang_thai IN ('DA_DUYET','DA_KHOA') THEN
    RAISE EXCEPTION 'Bảng công đã duyệt/khoá, không được sửa';
  END IF;
  IF EXISTS (SELECT 1 FROM payroll_periods p
             WHERE p.da_khoa AND NEW.ngay_lam BETWEEN p.ngay_bat_dau AND p.ngay_ket_thuc) THEN
    RAISE EXCEPTION 'Kỳ lương đã khoá';
  END IF;
  SELECT COALESCE(SUM(e.so_gio),0) INTO v_tong
    FROM timesheet_entries e JOIN timesheets t ON t.id = e.bang_cong_id
   WHERE t.nguoi_dung_id = v_nguoi_dung AND e.ngay_lam = NEW.ngay_lam
     AND e.id <> COALESCE(NEW.id,0);
  IF v_tong + NEW.so_gio > 24 THEN
    RAISE EXCEPTION 'Tổng giờ ngày % vượt 24h', NEW.ngay_lam;
  END IF;
  RETURN NEW;
END; $$ LANGUAGE plpgsql;

CREATE TRIGGER kiem_tra_chi_tiet_cong BEFORE INSERT OR UPDATE ON timesheet_entries
  FOR EACH ROW EXECUTE FUNCTION trg_kiem_tra_chi_tiet_cong();

-- =====================================================================
-- 9. PHÂN QUYỀN LƯƠNG (Row Level Security)
-- Ứng dụng đặt: SET app.nguoi_dung_id = '12'; SET app.vai_tro = 'NHAN_VIEN,PM';
-- =====================================================================
ALTER TABLE payslips ENABLE ROW LEVEL SECURITY;
CREATE POLICY phieu_luong_xem ON payslips FOR SELECT USING (
  nguoi_dung_id = current_setting('app.nguoi_dung_id')::BIGINT
  OR current_setting('app.vai_tro') ~ '(ADMIN|KE_TOAN)'
);
CREATE POLICY phieu_luong_ghi ON payslips FOR ALL USING (
  current_setting('app.vai_tro') ~ 'KE_TOAN'
);

ALTER TABLE employee_pay_rates ENABLE ROW LEVEL SECURITY;
CREATE POLICY don_gia_truy_cap ON employee_pay_rates USING (
  current_setting('app.vai_tro') ~ '(ADMIN|KE_TOAN)'
);

-- =====================================================================
-- 10. VIEW BÁO CÁO
-- =====================================================================
-- Chi phí nhân công theo dự án (từ bảng lương đã duyệt)
CREATE VIEW v_chi_phi_du_an AS
SELECT pr.id AS du_an_id, pr.ma_du_an, pr.ten_du_an, kl.ma_ky AS ky_luong,
       SUM(d.so_gio) AS tong_gio, SUM(d.so_tien) AS chi_phi_nhan_cong, pr.ngan_sach_tien
FROM payslip_lines d
JOIN payslips pl        ON pl.id = d.phieu_luong_id
JOIN payroll_runs r     ON r.id = pl.lan_tinh_luong_id AND r.trang_thai IN ('DA_DUYET','DA_TRA')
JOIN payroll_periods kl ON kl.id = r.ky_luong_id
JOIN projects pr        ON pr.id = d.du_an_id
GROUP BY pr.id, pr.ma_du_an, pr.ten_du_an, kl.ma_ky, pr.ngan_sach_tien;

-- Năng suất: giờ ghi nhận, giờ tăng ca, số việc theo người/tuần
CREATE VIEW v_nang_suat AS
SELECT t.nguoi_dung_id, date_trunc('week', e.ngay_lam)::date AS tuan,
       SUM(e.so_gio) AS gio_ghi_nhan,
       SUM(e.so_gio) FILTER (WHERE e.la_tang_ca) AS gio_tang_ca,
       COUNT(DISTINCT e.cong_viec_id) AS so_viec_tham_gia
FROM timesheet_entries e JOIN timesheets t ON t.id = e.bang_cong_id
WHERE t.trang_thai = 'DA_DUYET'
GROUP BY t.nguoi_dung_id, date_trunc('week', e.ngay_lam);

-- Xuất CSV cho kế toán: COPY (SELECT * FROM v_xuat_bang_luong WHERE ...) TO STDOUT WITH CSV HEADER
CREATE VIEW v_xuat_bang_luong AS
SELECT kl.ma_ky AS ky_luong, u.ma_nhan_vien, u.ho_ten, pb.ten_phong_ban,
       pl.gio_thuong, pl.gio_tang_ca, pl.gio_nghi_co_luong,
       pl.tong_thu_nhap, pl.tong_khau_tru, pl.thuc_linh, r.id AS lan_tinh_luong_id
FROM payslips pl
JOIN payroll_runs r     ON r.id = pl.lan_tinh_luong_id
JOIN payroll_periods kl ON kl.id = r.ky_luong_id
JOIN users u            ON u.id = pl.nguoi_dung_id
LEFT JOIN departments pb ON pb.id = u.phong_ban_id;
