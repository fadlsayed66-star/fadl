
-- ============================================================
-- نظام ERP للمقاولات - Contractors ERP System
-- ============================================================
-- إنشاء قاعدة البيانات
CREATE DATABASE contractors_erp;

-- ============================================================
-- 1. جدول الشركات والمستخدمين
-- ============================================================
CREATE TABLE companies (
    id SERIAL PRIMARY KEY,
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    commercial_reg_no VARCHAR(50),
    tax_number VARCHAR(50),
    address TEXT,
    phone VARCHAR(50),
    email VARCHAR(100),
    logo_url TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE users (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    full_name VARCHAR(255) NOT NULL,
    email VARCHAR(100) UNIQUE NOT NULL,
    password_hash VARCHAR(255) NOT NULL,
    role VARCHAR(50) CHECK (role IN ('admin', 'manager', 'engineer', 'accountant', 'warehouse', 'procurement')),
    department VARCHAR(100),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 2. جدول العملاء (Owners)
-- ============================================================
CREATE TABLE clients (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    type VARCHAR(50) CHECK (type IN ('government', 'private', 'individual')),
    commercial_reg_no VARCHAR(50),
    tax_number VARCHAR(50),
    contact_person VARCHAR(255),
    phone VARCHAR(50),
    email VARCHAR(100),
    address TEXT,
    credit_limit DECIMAL(15,2) DEFAULT 0,
    balance DECIMAL(15,2) DEFAULT 0,
    status VARCHAR(20) DEFAULT 'active',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 3. جدول المشاريع
-- ============================================================
CREATE TABLE projects (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    client_id INTEGER REFERENCES clients(id),
    project_code VARCHAR(50) UNIQUE NOT NULL,
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    description TEXT,
    location TEXT,
    contract_value DECIMAL(15,2) NOT NULL,
    currency VARCHAR(10) DEFAULT 'EGP',
    exchange_rate DECIMAL(10,4) DEFAULT 1,
    start_date DATE,
    end_date DATE,
    actual_start_date DATE,
    actual_end_date DATE,
    status VARCHAR(50) DEFAULT 'pending' CHECK (status IN ('pending', 'active', 'on_hold', 'completed', 'cancelled')),
    progress_percent DECIMAL(5,2) DEFAULT 0,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 4. جدول العقود (Contracts)
-- ============================================================
CREATE TABLE contracts (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    contract_number VARCHAR(100) UNIQUE NOT NULL,
    contract_type VARCHAR(50) CHECK (contract_type IN ('lump_sum', 'unit_price', 'cost_plus', 'design_build')),
    contract_value DECIMAL(15,2) NOT NULL,
    original_value DECIMAL(15,2) NOT NULL,
    variations_value DECIMAL(15,2) DEFAULT 0,
    currency VARCHAR(10) DEFAULT 'EGP',
    signing_date DATE,
    commencement_date DATE,
    completion_date DATE,
    maintenance_period_months INTEGER DEFAULT 12,
    retention_percent DECIMAL(5,2) DEFAULT 10,
    advance_payment_percent DECIMAL(5,2) DEFAULT 0,
    advance_payment_amount DECIMAL(15,2) DEFAULT 0,
    advance_deducted DECIMAL(15,2) DEFAULT 0,
    status VARCHAR(50) DEFAULT 'active',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 5. جدول بنود العقد (BOQ - Bill of Quantities)
-- ============================================================
CREATE TABLE boq_items (
    id SERIAL PRIMARY KEY,
    contract_id INTEGER REFERENCES contracts(id),
    item_code VARCHAR(50),
    description_ar TEXT NOT NULL,
    description_en TEXT,
    unit VARCHAR(50),
    quantity DECIMAL(15,3) NOT NULL,
    executed_quantity DECIMAL(15,3) DEFAULT 0,
    remaining_quantity DECIMAL(15,3) DEFAULT 0,
    unit_price DECIMAL(15,2) NOT NULL,
    total_price DECIMAL(15,2) GENERATED ALWAYS AS (quantity * unit_price) STORED,
    category VARCHAR(100),
    parent_id INTEGER REFERENCES boq_items(id),
    sort_order INTEGER DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 6. جدول خطابات الضمان (Bank Guarantees)
-- ============================================================
CREATE TABLE bank_guarantees (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    contract_id INTEGER REFERENCES contracts(id),
    guarantee_number VARCHAR(100) NOT NULL,
    guarantee_type VARCHAR(50) CHECK (guarantee_type IN ('bid_bond', 'performance', 'advance_payment', 'maintenance', 'retention')),
    bank_name VARCHAR(255),
    bank_branch VARCHAR(255),
    beneficiary VARCHAR(255),
    amount DECIMAL(15,2) NOT NULL,
    currency VARCHAR(10) DEFAULT 'EGP',
    issue_date DATE,
    expiry_date DATE,
    claim_period_days INTEGER DEFAULT 30,
    status VARCHAR(50) DEFAULT 'active' CHECK (status IN ('active', 'claimed', 'returned', 'expired', 'extended')),
    document_url TEXT,
    notes TEXT,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 7. جدول المستخلصات (Interim Payment Certificates)
-- ============================================================
CREATE TABLE interim_payments (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    contract_id INTEGER REFERENCES contracts(id),
    ipc_number VARCHAR(50) NOT NULL,
    ipc_period_from DATE,
    ipc_period_to DATE,
    submission_date DATE,
    approval_date DATE,

    -- القيم
    gross_amount DECIMAL(15,2) DEFAULT 0,
    previous_ipc_amount DECIMAL(15,2) DEFAULT 0,
    this_ipc_amount DECIMAL(15,2) DEFAULT 0,

    -- الاستقطاعات
    retention_amount DECIMAL(15,2) DEFAULT 0,
    advance_deduction DECIMAL(15,2) DEFAULT 0,
    penalties DECIMAL(15,2) DEFAULT 0,
    other_deductions DECIMAL(15,2) DEFAULT 0,
    total_deductions DECIMAL(15,2) DEFAULT 0,

    -- الصافي
    net_amount DECIMAL(15,2) DEFAULT 0,

    status VARCHAR(50) DEFAULT 'draft' CHECK (status IN ('draft', 'submitted', 'engineer_review', 'approved', 'rejected', 'paid')),

    approved_by INTEGER REFERENCES users(id),
    paid_amount DECIMAL(15,2) DEFAULT 0,
    paid_date DATE,
    payment_reference VARCHAR(100),

    notes TEXT,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 8. تفاصيل بنود المستخلص
-- ============================================================
CREATE TABLE interim_payment_items (
    id SERIAL PRIMARY KEY,
    interim_payment_id INTEGER REFERENCES interim_payments(id),
    boq_item_id INTEGER REFERENCES boq_items(id),
    previous_quantity DECIMAL(15,3) DEFAULT 0,
    current_quantity DECIMAL(15,3) DEFAULT 0,
    total_executed DECIMAL(15,3) DEFAULT 0,
    unit_price DECIMAL(15,2),
    current_amount DECIMAL(15,2) DEFAULT 0,
    previous_amount DECIMAL(15,2) DEFAULT 0,
    total_amount DECIMAL(15,2) DEFAULT 0,
    percent_complete DECIMAL(5,2) DEFAULT 0
);

-- ============================================================
-- 9. جدول الموردين
-- ============================================================
CREATE TABLE suppliers (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    type VARCHAR(50) CHECK (type IN ('material', 'subcontractor', 'equipment', 'service')),
    commercial_reg_no VARCHAR(50),
    tax_number VARCHAR(50),
    contact_person VARCHAR(255),
    phone VARCHAR(50),
    email VARCHAR(100),
    address TEXT,
    credit_limit DECIMAL(15,2) DEFAULT 0,
    balance DECIMAL(15,2) DEFAULT 0,
    evaluation_score DECIMAL(5,2),
    status VARCHAR(20) DEFAULT 'active',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 10. جدول طلبات الشراء (Purchase Requisitions)
-- ============================================================
CREATE TABLE purchase_requisitions (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    pr_number VARCHAR(50) UNIQUE NOT NULL,
    request_date DATE DEFAULT CURRENT_DATE,
    required_date DATE,
    department VARCHAR(100),
    requester_id INTEGER REFERENCES users(id),
    priority VARCHAR(20) DEFAULT 'normal' CHECK (priority IN ('low', 'normal', 'high', 'urgent')),
    status VARCHAR(50) DEFAULT 'draft' CHECK (status IN ('draft', 'pending_approval', 'approved', 'rejected', 'ordered', 'partially_received', 'completed')),
    total_estimated DECIMAL(15,2) DEFAULT 0,
    notes TEXT,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE purchase_requisition_items (
    id SERIAL PRIMARY KEY,
    pr_id INTEGER REFERENCES purchase_requisitions(id),
    boq_item_id INTEGER REFERENCES boq_items(id),
    item_description TEXT,
    unit VARCHAR(50),
    quantity DECIMAL(15,3) NOT NULL,
    estimated_unit_price DECIMAL(15,2),
    estimated_total DECIMAL(15,2),
    purpose TEXT,
    notes TEXT
);

-- ============================================================
-- 11. جدول أوامر الشراء (Purchase Orders)
-- ============================================================
CREATE TABLE purchase_orders (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    supplier_id INTEGER REFERENCES suppliers(id),
    pr_id INTEGER REFERENCES purchase_requisitions(id),
    po_number VARCHAR(50) UNIQUE NOT NULL,
    order_date DATE DEFAULT CURRENT_DATE,
    delivery_date DATE,
    delivery_location TEXT,
    subtotal DECIMAL(15,2) DEFAULT 0,
    tax_amount DECIMAL(15,2) DEFAULT 0,
    discount_amount DECIMAL(15,2) DEFAULT 0,
    total_amount DECIMAL(15,2) DEFAULT 0,
    currency VARCHAR(10) DEFAULT 'EGP',
    payment_terms VARCHAR(255),
    status VARCHAR(50) DEFAULT 'draft' CHECK (status IN ('draft', 'sent', 'confirmed', 'partially_received', 'received', 'cancelled')),
    notes TEXT,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE purchase_order_items (
    id SERIAL PRIMARY KEY,
    po_id INTEGER REFERENCES purchase_orders(id),
    pri_id INTEGER REFERENCES purchase_requisition_items(id),
    item_description TEXT,
    unit VARCHAR(50),
    quantity DECIMAL(15,3) NOT NULL,
    unit_price DECIMAL(15,2) NOT NULL,
    total_price DECIMAL(15,2) GENERATED ALWAYS AS (quantity * unit_price) STORED,
    received_quantity DECIMAL(15,3) DEFAULT 0,
    notes TEXT
);

-- ============================================================
-- 12. جدول المخازن (Warehouse/WMS)
-- ============================================================
CREATE TABLE warehouses (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    code VARCHAR(50) UNIQUE NOT NULL,
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    location TEXT,
    manager_id INTEGER REFERENCES users(id),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE inventory_items (
    id SERIAL PRIMARY KEY,
    warehouse_id INTEGER REFERENCES warehouses(id),
    item_code VARCHAR(50),
    name_ar VARCHAR(255) NOT NULL,
    name_en VARCHAR(255),
    category VARCHAR(100),
    unit VARCHAR(50),
    min_stock DECIMAL(15,3) DEFAULT 0,
    max_stock DECIMAL(15,3),
    current_stock DECIMAL(15,3) DEFAULT 0,
    reserved_stock DECIMAL(15,3) DEFAULT 0,
    available_stock DECIMAL(15,3) GENERATED ALWAYS AS (current_stock - reserved_stock) STORED,
    avg_unit_cost DECIMAL(15,2) DEFAULT 0,
    last_purchase_price DECIMAL(15,2),
    location_in_warehouse VARCHAR(100),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE stock_movements (
    id SERIAL PRIMARY KEY,
    warehouse_id INTEGER REFERENCES warehouses(id),
    inventory_item_id INTEGER REFERENCES inventory_items(id),
    po_id INTEGER REFERENCES purchase_orders(id),
    project_id INTEGER REFERENCES projects(id),
    movement_type VARCHAR(50) CHECK (movement_type IN ('receipt', 'issue', 'transfer_in', 'transfer_out', 'adjustment', 'return')),
    reference_no VARCHAR(100),
    quantity DECIMAL(15,3) NOT NULL,
    unit_cost DECIMAL(15,2),
    total_cost DECIMAL(15,2),
    notes TEXT,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- 13. جدول الحسابات (Chart of Accounts)
-- ============================================================
CREATE TABLE chart_of_accounts (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    account_code VARCHAR(50) NOT NULL,
    account_name_ar VARCHAR(255) NOT NULL,
    account_name_en VARCHAR(255),
    account_type VARCHAR(50) CHECK (account_type IN ('asset', 'liability', 'equity', 'revenue', 'expense')),
    parent_id INTEGER REFERENCES chart_of_accounts(id),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE journal_entries (
    id SERIAL PRIMARY KEY,
    company_id INTEGER REFERENCES companies(id),
    entry_number VARCHAR(50) UNIQUE NOT NULL,
    entry_date DATE NOT NULL,
    reference_type VARCHAR(50), -- 'ipc', 'po', 'payment', etc.
    reference_id INTEGER,
    description TEXT,
    total_debit DECIMAL(15,2) DEFAULT 0,
    total_credit DECIMAL(15,2) DEFAULT 0,
    is_posted BOOLEAN DEFAULT FALSE,
    posted_by INTEGER REFERENCES users(id),
    posted_at TIMESTAMP,
    created_by INTEGER REFERENCES users(id),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE journal_entry_lines (
    id SERIAL PRIMARY KEY,
    journal_entry_id INTEGER REFERENCES journal_entries(id),
    account_id INTEGER REFERENCES chart_of_accounts(id),
    debit DECIMAL(15,2) DEFAULT 0,
    credit DECIMAL(15,2) DEFAULT 0,
    description TEXT,
    cost_center VARCHAR(100),
    project_id INTEGER REFERENCES projects(id)
);

-- ============================================================
-- 14. جدول التنفيذ (Daily Reports / Site Execution)
-- ============================================================
CREATE TABLE daily_reports (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    report_date DATE NOT NULL,
    report_number VARCHAR(50),
    weather_condition VARCHAR(100),
    temperature DECIMAL(5,2),
    manpower_count INTEGER DEFAULT 0,
    equipment_count INTEGER DEFAULT 0,
    work_description TEXT,
    issues TEXT,
    photos_urls TEXT[],
    prepared_by INTEGER REFERENCES users(id),
    approved_by INTEGER REFERENCES users(id),
    status VARCHAR(20) DEFAULT 'draft',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE daily_report_items (
    id SERIAL PRIMARY KEY,
    daily_report_id INTEGER REFERENCES daily_reports(id),
    boq_item_id INTEGER REFERENCES boq_items(id),
    description TEXT,
    unit VARCHAR(50),
    planned_quantity DECIMAL(15,3),
    actual_quantity DECIMAL(15,3),
    percent_complete DECIMAL(5,2),
    notes TEXT
);

-- ============================================================
-- 15. جدول الملاحظات والمهام
-- ============================================================
CREATE TABLE tasks (
    id SERIAL PRIMARY KEY,
    project_id INTEGER REFERENCES projects(id),
    title VARCHAR(255) NOT NULL,
    description TEXT,
    assigned_to INTEGER REFERENCES users(id),
    created_by INTEGER REFERENCES users(id),
    priority VARCHAR(20) DEFAULT 'medium',
    status VARCHAR(20) DEFAULT 'pending',
    due_date DATE,
    completed_at TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

-- ============================================================
-- Indexes للأداء
-- ============================================================
CREATE INDEX idx_projects_client ON projects(client_id);
CREATE INDEX idx_contracts_project ON contracts(project_id);
CREATE INDEX idx_boq_contract ON boq_items(contract_id);
CREATE INDEX idx_ipc_contract ON interim_payments(contract_id);
CREATE INDEX idx_ipc_status ON interim_payments(status);
CREATE INDEX idx_guarantees_project ON bank_guarantees(project_id);
CREATE INDEX idx_guarantees_expiry ON bank_guarantees(expiry_date);
CREATE INDEX idx_po_project ON purchase_orders(project_id);
CREATE INDEX idx_po_supplier ON purchase_orders(supplier_id);
CREATE INDEX idx_stock_item ON stock_movements(inventory_item_id);
CREATE INDEX idx_journal_date ON journal_entries(entry_date);
CREATE INDEX idx_daily_report_project ON daily_reports(project_id);
CREATE INDEX idx_daily_report_date ON daily_reports(report_date);
