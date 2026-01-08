-- Создаем схему для Data Vault объектов
CREATE SCHEMA IF NOT EXISTS dv_schema;
COMMENT ON SCHEMA dv_schema IS 'Схема Data Vault для участка предпродажной подготовки автосалона';

-- Устанавливаем поиск по схеме
SET search_path TO dv_schema, public;

-- ============================================
-- 1. ТЕХНИЧЕСКИЕ ТАБЛИЦЫ (МЕТАДАННЫЕ И НАСТРОЙКИ)
-- ============================================

-- Таблица для отслеживания загрузки данных
CREATE TABLE dv_schema.load_audit (
    load_id SERIAL PRIMARY KEY,
    load_timestamp TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    source_system VARCHAR(100) NOT NULL,
    entity_type VARCHAR(50) NOT NULL,
    records_loaded INTEGER NOT NULL,
    load_status VARCHAR(20) NOT NULL CHECK (load_status IN ('SUCCESS', 'PARTIAL', 'FAILED')),
    error_message TEXT,
    load_duration INTERVAL
);
COMMENT ON TABLE dv_schema.load_audit IS 'Аудит загрузки данных в Data Vault';

-- ============================================
-- 2. ХАБЫ (HUBS) - УНИКАЛЬНЫЕ БИЗНЕС-СУЩНОСТИ
-- ============================================

-- HUB_CAR - Автомобили (бизнес-ключ: VIN)
CREATE TABLE dv_schema.hub_car (
    car_hashkey CHAR(32) PRIMARY KEY,
    vin VARCHAR(17) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_car_vin UNIQUE (vin)
);
COMMENT ON TABLE dv_schema.hub_car IS 'Хаб автомобилей. Бизнес-ключ: VIN';
COMMENT ON COLUMN dv_schema.hub_car.car_hashkey IS 'Хэш-ключ автомобиля (MD5 от VIN)';
COMMENT ON COLUMN dv_schema.hub_car.vin IS 'Бизнес-ключ: VIN номер автомобиля';

-- HUB_CLIENT - Клиенты (бизнес-ключ: CLIENT_CODE)
CREATE TABLE dv_schema.hub_client (
    client_hashkey CHAR(32) PRIMARY KEY,
    client_code VARCHAR(20) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_client_code UNIQUE (client_code)
);
COMMENT ON TABLE dv_schema.hub_client IS 'Хаб клиентов. Бизнес-ключ: CLIENT_CODE';

-- HUB_EMPLOYEE - Сотрудники участка (бизнес-ключ: PERSONAL_NUMBER)
CREATE TABLE dv_schema.hub_employee (
    employee_hashkey CHAR(32) PRIMARY KEY,
    personal_number VARCHAR(20) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_employee_personal UNIQUE (personal_number)
);
COMMENT ON TABLE dv_schema.hub_employee IS 'Хаб сотрудников участка подготовки. Бизнес-ключ: PERSONAL_NUMBER';

-- HUB_MANAGER - Менеджеры продаж (бизнес-ключ: PERSONAL_NUMBER)
CREATE TABLE dv_schema.hub_manager (
    manager_hashkey CHAR(32) PRIMARY KEY,
    personal_number VARCHAR(20) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_manager_personal UNIQUE (personal_number)
);
COMMENT ON TABLE dv_schema.hub_manager IS 'Хаб менеджеров отдела продаж. Бизнес-ключ: PERSONAL_NUMBER';

-- HUB_SERVICE_TYPE - Типы услуг (бизнес-ключ: SERVICE_CODE)
CREATE TABLE dv_schema.hub_service_type (
    service_type_hashkey CHAR(32) PRIMARY KEY,
    service_code VARCHAR(20) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_service_code UNIQUE (service_code)
);
COMMENT ON TABLE dv_schema.hub_service_type IS 'Хаб типов услуг. Бизнес-ключ: SERVICE_CODE';

-- HUB_SALE - Продажи (бизнес-ключ: CONTRACT_NUMBER)
CREATE TABLE dv_schema.hub_sale (
    sale_hashkey CHAR(32) PRIMARY KEY,
    contract_number VARCHAR(50) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_sale_contract UNIQUE (contract_number)
);
COMMENT ON TABLE dv_schema.hub_sale IS 'Хаб продаж. Бизнес-ключ: CONTRACT_NUMBER';

-- HUB_WORK_ORDER - Рабочие задания (бизнес-ключ: ORDER_NUMBER)
CREATE TABLE dv_schema.hub_work_order (
    work_order_hashkey CHAR(32) PRIMARY KEY,
    order_number VARCHAR(50) NOT NULL UNIQUE,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT uk_hub_work_order_number UNIQUE (order_number)
);
COMMENT ON TABLE dv_schema.hub_work_order IS 'Хаб рабочих заданий. Бизнес-ключ: ORDER_NUMBER';

-- ============================================
-- 3. СПУТНИКИ (SATELLITES) - АТРИБУТЫ С ИСТОРИЕЙ
-- ============================================

-- SAT_CAR_DETAILS - Детали автомобиля (медленно меняющиеся атрибуты)
CREATE TABLE dv_schema.sat_car_details (
    car_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    hash_diff CHAR(32) NOT NULL,
    brand VARCHAR(50) NOT NULL,
    model VARCHAR(50) NOT NULL,
    trim_level VARCHAR(100),
    color VARCHAR(50),
    production_year INTEGER,
    engine_volume DECIMAL(3,1),
    transmission_type VARCHAR(30),
    arrival_date DATE,
    initial_mileage INTEGER,
    record_source VARCHAR(100) NOT NULL,
    effective_from TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    effective_to TIMESTAMP,
    is_current BOOLEAN DEFAULT TRUE,
    PRIMARY KEY (car_hashkey, load_date),
    CONSTRAINT fk_sat_car_details_hub FOREIGN KEY (car_hashkey)
        REFERENCES dv_schema.hub_car(car_hashkey)
);
COMMENT ON TABLE dv_schema.sat_car_details IS 'Спутник деталей автомобиля (SCD Type 2)';
COMMENT ON COLUMN dv_schema.sat_car_details.hash_diff IS 'Хэш всех атрибутов для обнаружения изменений';
COMMENT ON COLUMN dv_schema.sat_car_details.effective_to IS 'Дата окончания действия версии (NULL для текущей)';

-- SAT_CAR_STATUS - Статусы автомобиля (быстро меняющиеся)
CREATE TABLE dv_schema.sat_car_status (
    car_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    status VARCHAR(30) NOT NULL,
    warehouse_location VARCHAR(50),
    status_change_reason TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (car_hashkey, load_date),
    CONSTRAINT fk_sat_car_status_hub FOREIGN KEY (car_hashkey)
        REFERENCES dv_schema.hub_car(car_hashkey)
);
COMMENT ON TABLE dv_schema.sat_car_status IS 'Спутник статусов автомобиля (SCD Type 1)';

-- SAT_CLIENT_DETAILS - Данные клиентов
CREATE TABLE dv_schema.sat_client_details (
    client_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    hash_diff CHAR(32) NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    phone VARCHAR(20) NOT NULL,
    email VARCHAR(100),
    passport_series VARCHAR(4),
    passport_number VARCHAR(6),
    registration_address TEXT,
    record_source VARCHAR(100) NOT NULL,
    effective_from TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    effective_to TIMESTAMP,
    is_current BOOLEAN DEFAULT TRUE,
    PRIMARY KEY (client_hashkey, load_date),
    CONSTRAINT fk_sat_client_details_hub FOREIGN KEY (client_hashkey)
        REFERENCES dv_schema.hub_client(client_hashkey)
);
COMMENT ON TABLE dv_schema.sat_client_details IS 'Спутник данных клиентов (SCD Type 2)';

-- SAT_EMPLOYEE_DETAILS - Данные сотрудников
CREATE TABLE dv_schema.sat_employee_details (
    employee_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    hash_diff CHAR(32) NOT NULL,
    full_name VARCHAR(200) NOT NULL,
    position VARCHAR(100) NOT NULL,
    specialization VARCHAR(200),
    hire_date DATE NOT NULL,
    phone VARCHAR(20),
    email VARCHAR(100),
    qualification_level VARCHAR(50),
    hourly_rate DECIMAL(10,2),
    is_active BOOLEAN DEFAULT TRUE,
    record_source VARCHAR(100) NOT NULL,
    effective_from TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    effective_to TIMESTAMP,
    is_current BOOLEAN DEFAULT TRUE,
    PRIMARY KEY (employee_hashkey, load_date),
    CONSTRAINT fk_sat_employee_details_hub FOREIGN KEY (employee_hashkey)
        REFERENCES dv_schema.hub_employee(employee_hashkey)
);
COMMENT ON TABLE dv_schema.sat_employee_details IS 'Спутник данных сотрудников (SCD Type 2)';

-- SAT_SERVICE_DETAILS - Описание услуг
CREATE TABLE dv_schema.sat_service_details (
    service_type_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    hash_diff CHAR(32) NOT NULL,
    service_name VARCHAR(200) NOT NULL,
    description TEXT,
    category VARCHAR(100),
    standard_duration INTERVAL,
    complexity_level INTEGER,
    is_mandatory BOOLEAN,
    base_cost DECIMAL(10,2),
    record_source VARCHAR(100) NOT NULL,
    effective_from TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    effective_to TIMESTAMP,
    is_current BOOLEAN DEFAULT TRUE,
    PRIMARY KEY (service_type_hashkey, load_date),
    CONSTRAINT fk_sat_service_details_hub FOREIGN KEY (service_type_hashkey)
        REFERENCES dv_schema.hub_service_type(service_type_hashkey)
);
COMMENT ON TABLE dv_schema.sat_service_details IS 'Спутник описания услуг (SCD Type 2)';

-- SAT_SALE_DETAILS - Детали продажи
CREATE TABLE dv_schema.sat_sale_details (
    sale_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sale_date DATE NOT NULL,
    sale_price DECIMAL(12,2) NOT NULL,
    payment_method VARCHAR(50),
    prepayment_amount DECIMAL(12,2),
    prepayment_date DATE,
    sale_status VARCHAR(30),
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (sale_hashkey, load_date),
    CONSTRAINT fk_sat_sale_details_hub FOREIGN KEY (sale_hashkey)
        REFERENCES dv_schema.hub_sale(sale_hashkey)
);
COMMENT ON TABLE dv_schema.sat_sale_details IS 'Спутник деталей продажи (SCD Type 1)';

-- SAT_WORK_ORDER_DETAILS - Детали рабочего задания
CREATE TABLE dv_schema.sat_work_order_details (
    work_order_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    created_at TIMESTAMP NOT NULL,
    planned_start_date DATE,
    planned_completion_date DATE,
    actual_start_date DATE,
    actual_completion_date DATE,
    priority_level INTEGER,
    status VARCHAR(30),
    total_estimated_hours DECIMAL(5,2),
    total_actual_hours DECIMAL(5,2),
    notes TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (work_order_hashkey, load_date),
    CONSTRAINT fk_sat_work_order_details_hub FOREIGN KEY (work_order_hashkey)
        REFERENCES dv_schema.hub_work_order(work_order_hashkey)
);
COMMENT ON TABLE dv_schema.sat_work_order_details IS 'Спутник деталей рабочего задания (SCD Type 1)';

-- ============================================
-- 4. СВЯЗИ (LINKS) - ОТНОШЕНИЯ МНОГО-КО-МНОГИМ
-- ============================================

-- LINK_SALE - Связь: Клиент + Менеджер + Автомобиль = Продажа
CREATE TABLE dv_schema.link_sale (
    link_sale_hashkey CHAR(32) PRIMARY KEY,
    client_hashkey CHAR(32) NOT NULL,
    manager_hashkey CHAR(32) NOT NULL,
    car_hashkey CHAR(32) NOT NULL,
    sale_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT fk_link_sale_client FOREIGN KEY (client_hashkey)
        REFERENCES dv_schema.hub_client(client_hashkey),
    CONSTRAINT fk_link_sale_manager FOREIGN KEY (manager_hashkey)
        REFERENCES dv_schema.hub_manager(manager_hashkey),
    CONSTRAINT fk_link_sale_car FOREIGN KEY (car_hashkey)
        REFERENCES dv_schema.hub_car(car_hashkey),
    CONSTRAINT fk_link_sale_sale FOREIGN KEY (sale_hashkey)
        REFERENCES dv_schema.hub_sale(sale_hashkey),
    CONSTRAINT uk_link_sale_combination UNIQUE (client_hashkey, manager_hashkey, car_hashkey, sale_hashkey)
);
COMMENT ON TABLE dv_schema.link_sale IS 'Связь продажи: соединяет клиента, менеджера, автомобиль и продажу';

-- LINK_WORK_ORDER - Связь: Продажа + Автомобиль = Рабочее задание
CREATE TABLE dv_schema.link_work_order (
    link_work_order_hashkey CHAR(32) PRIMARY KEY,
    sale_hashkey CHAR(32) NOT NULL,
    car_hashkey CHAR(32) NOT NULL,
    work_order_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT fk_link_work_order_sale FOREIGN KEY (sale_hashkey)
        REFERENCES dv_schema.hub_sale(sale_hashkey),
    CONSTRAINT fk_link_work_order_car FOREIGN KEY (car_hashkey)
        REFERENCES dv_schema.hub_car(car_hashkey),
    CONSTRAINT fk_link_work_order_work_order FOREIGN KEY (work_order_hashkey)
        REFERENCES dv_schema.hub_work_order(work_order_hashkey),
    CONSTRAINT uk_link_work_order_combination UNIQUE (sale_hashkey, car_hashkey, work_order_hashkey)
);
COMMENT ON TABLE dv_schema.link_work_order IS 'Связь рабочего задания: соединяет продажу, автомобиль и задание';

-- LINK_PERFORMED_SERVICE - Связь: Задание + Услуга + Сотрудник = Выполненная работа
CREATE TABLE dv_schema.link_performed_service (
    link_performed_service_hashkey CHAR(32) PRIMARY KEY,
    work_order_hashkey CHAR(32) NOT NULL,
    service_type_hashkey CHAR(32) NOT NULL,
    employee_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    record_source VARCHAR(100) NOT NULL,
    CONSTRAINT fk_link_perf_service_work_order FOREIGN KEY (work_order_hashkey)
        REFERENCES dv_schema.hub_work_order(work_order_hashkey),
    CONSTRAINT fk_link_perf_service_service FOREIGN KEY (service_type_hashkey)
        REFERENCES dv_schema.hub_service_type(service_type_hashkey),
    CONSTRAINT fk_link_perf_service_employee FOREIGN KEY (employee_hashkey)
        REFERENCES dv_schema.hub_employee(employee_hashkey),
    CONSTRAINT uk_link_perf_service_combination UNIQUE (work_order_hashkey, service_type_hashkey, employee_hashkey)
);
COMMENT ON TABLE dv_schema.link_performed_service IS 'Связь выполненной услуги: соединяет задание, тип услуги и сотрудника';

-- ============================================
-- 5. ТРАНЗАКЦИОННЫЕ СПУТНИКИ (TRANSACTIONAL SATELLITES)
-- ============================================

-- SAT_PERFORMED_SERVICE_DETAILS - Детали выполнения услуги
CREATE TABLE dv_schema.sat_performed_service_details (
    link_performed_service_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    sequence_number INTEGER NOT NULL,
    scheduled_date DATE NOT NULL,
    actual_start_time TIMESTAMP,
    actual_end_time TIMESTAMP,
    status VARCHAR(30) NOT NULL,
    quality_rating INTEGER,
    materials_used TEXT,
    notes TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (link_performed_service_hashkey, load_date),
    CONSTRAINT fk_sat_perf_service_link FOREIGN KEY (link_performed_service_hashkey)
        REFERENCES dv_schema.link_performed_service(link_performed_service_hashkey)
);
COMMENT ON TABLE dv_schema.sat_performed_service_details IS 'Спутник деталей выполнения услуги';

-- SAT_CERTIFICATE_DETAILS - Детали акта готовности
CREATE TABLE dv_schema.sat_certificate_details (
    work_order_hashkey CHAR(32) NOT NULL,
    employee_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    certificate_number VARCHAR(50) NOT NULL,
    issued_date TIMESTAMP NOT NULL,
    client_accepted BOOLEAN DEFAULT FALSE,
    client_signature_date TIMESTAMP,
    odometer_reading INTEGER NOT NULL,
    fuel_level_percent INTEGER,
    exterior_condition_rating INTEGER,
    interior_condition_rating INTEGER,
    client_comments TEXT,
    manager_comments TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (work_order_hashkey, employee_hashkey, load_date),
    CONSTRAINT fk_sat_certificate_work_order FOREIGN KEY (work_order_hashkey)
        REFERENCES dv_schema.hub_work_order(work_order_hashkey),
    CONSTRAINT fk_sat_certificate_employee FOREIGN KEY (employee_hashkey)
        REFERENCES dv_schema.hub_employee(employee_hashkey)
);
COMMENT ON TABLE dv_schema.sat_certificate_details IS 'Спутник деталей акта готовности (связь задание-мастер)';

-- SAT_QUALITY_CONTROL_DETAILS - Результаты контроля качества
CREATE TABLE dv_schema.sat_quality_control_details (
    work_order_hashkey CHAR(32) NOT NULL,
    employee_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    control_date TIMESTAMP NOT NULL,
    control_type VARCHAR(50) NOT NULL,
    exterior_check_passed BOOLEAN,
    interior_check_passed BOOLEAN,
    mechanical_check_passed BOOLEAN,
    electrical_check_passed BOOLEAN,
    overall_rating INTEGER,
    defects_found TEXT,
    corrective_actions TEXT,
    recheck_required BOOLEAN DEFAULT FALSE,
    recheck_date DATE,
    notes TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (work_order_hashkey, employee_hashkey, load_date),
    CONSTRAINT fk_sat_quality_work_order FOREIGN KEY (work_order_hashkey)
        REFERENCES dv_schema.hub_work_order(work_order_hashkey),
    CONSTRAINT fk_sat_quality_employee FOREIGN KEY (employee_hashkey)
        REFERENCES dv_schema.hub_employee(employee_hashkey)
);
COMMENT ON TABLE dv_schema.sat_quality_control_details IS 'Спутник результатов контроля качества (связь задание-контролер)';

-- SAT_WAREHOUSE_OPERATION - Операции со складом
CREATE TABLE dv_schema.sat_warehouse_operation (
    car_hashkey CHAR(32) NOT NULL,
    employee_hashkey CHAR(32) NOT NULL,
    load_date TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
    operation_type VARCHAR(50) NOT NULL,
    item_name VARCHAR(200) NOT NULL,
    item_type VARCHAR(100) NOT NULL,
    quantity INTEGER NOT NULL,
    unit VARCHAR(20) DEFAULT 'шт.',
    operation_date TIMESTAMP NOT NULL,
    notes TEXT,
    record_source VARCHAR(100) NOT NULL,
    PRIMARY KEY (car_hashkey, employee_hashkey, load_date),
    CONSTRAINT fk_sat_warehouse_car FOREIGN KEY (car_hashkey)
        REFERENCES dv_schema.hub_car(car_hashkey),
    CONSTRAINT fk_sat_warehouse_employee FOREIGN KEY (employee_hashkey)
        REFERENCES dv_schema.hub_employee(employee_hashkey)
);
COMMENT ON TABLE dv_schema.sat_warehouse_operation IS 'Спутник операций со складом (связь автомобиль-сотрудник)';

-- ============================================
-- 6. ВСПОМОГАТЕЛЬНЫЕ ФУНКЦИИ И ПРОЦЕДУРЫ
-- ============================================

-- Функция для генерации хэш-ключа (MD5)
CREATE OR REPLACE FUNCTION dv_schema.generate_hash_key(input_text TEXT)
RETURNS CHAR(32) AS $$
BEGIN
    RETURN MD5(COALESCE(input_text, ''));
END;
$$ LANGUAGE plpgsql IMMUTABLE;
COMMENT ON FUNCTION dv_schema.generate_hash_key IS 'Генерация MD5 хэш-ключа из входного текста';

-- Функция для генерации хэша различий (hash_diff)
CREATE OR REPLACE FUNCTION dv_schema.generate_hash_diff(variadic fields TEXT[])
RETURNS CHAR(32) AS $$
BEGIN
    RETURN MD5(array_to_string(fields, '|'));
END;
$$ LANGUAGE plpgsql IMMUTABLE;
COMMENT ON FUNCTION dv_schema.generate_hash_diff IS 'Генерация хэша различий для обнаружения изменений в спутниках';

-- Процедура для закрытия устаревших версий в спутниках
CREATE OR REPLACE PROCEDURE dv_schema.close_old_satellite_versions(
    p_table_name VARCHAR,
    p_hashkey_column VARCHAR,
    p_effective_to_column VARCHAR,
    p_is_current_column VARCHAR
)
LANGUAGE plpgsql AS $$
BEGIN
    EXECUTE format('
        WITH current_versions AS (
            SELECT %I, MAX(load_date) as max_load_date
            FROM %I
            GROUP BY %I
        )
        UPDATE %I sat
        SET %I = c.max_load_date,
            %I = false
        FROM current_versions c
        WHERE sat.%I = c.%I
            AND sat.load_date < c.max_load_date
            AND sat.%I IS NULL',
        p_hashkey_column, p_table_name, p_hashkey_column,
        p_table_name, p_effective_to_column, p_is_current_column,
        p_hashkey_column, p_hashkey_column, p_effective_to_column
    );
END;
$$;
COMMENT ON PROCEDURE dv_schema.close_old_satellite_versions IS 'Процедура для закрытия устаревших версий записей в спутниках';

-- ============================================
-- 7. ИНДЕКСЫ ДЛЯ ПРОИЗВОДИТЕЛЬНОСТИ
-- ============================================

-- Индексы для спутников с историей (для эффективных запросов по времени)
CREATE INDEX idx_sat_car_details_current ON dv_schema.sat_car_details(car_hashkey) WHERE is_current = TRUE;
CREATE INDEX idx_sat_car_details_effective ON dv_schema.sat_car_details(effective_from, effective_to);
CREATE INDEX idx_sat_client_details_current ON dv_schema.sat_client_details(client_hashkey) WHERE is_current = TRUE;
CREATE INDEX idx_sat_employee_details_current ON dv_schema.sat_employee_details(employee_hashkey) WHERE is_current = TRUE;
CREATE INDEX idx_sat_service_details_current ON dv_schema.sat_service_details(service_type_hashkey) WHERE is_current = TRUE;

-- Индексы по дате загрузки для аудита
CREATE INDEX idx_hub_car_load_date ON dv_schema.hub_car(load_date);
CREATE INDEX idx_sat_car_details_load_date ON dv_schema.sat_car_details(load_date);
CREATE INDEX idx_link_sale_load_date ON dv_schema.link_sale(load_date);

-- Индексы для частых соединений
CREATE INDEX idx_link_sale_client ON dv_schema.link_sale(client_hashkey);
CREATE INDEX idx_link_sale_car ON dv_schema.link_sale(car_hashkey);
CREATE INDEX idx_link_work_order_sale ON dv_schema.link_work_order(sale_hashkey);
CREATE INDEX idx_link_perf_service_work_order ON dv_schema.link_performed_service(work_order_hashkey);

-- Индексы для поиска по бизнес-ключам
CREATE INDEX idx_hub_car_vin ON dv_schema.hub_car(vin);
CREATE INDEX idx_hub_client_code ON dv_schema.hub_client(client_code);
CREATE INDEX idx_hub_sale_contract ON dv_schema.hub_sale(contract_number);
CREATE INDEX idx_hub_work_order_number ON dv_schema.hub_work_order(order_number);

-- ============================================
-- 8. ПРЕДСТАВЛЕНИЯ ДЛЯ ВИЗУАЛИЗАЦИИ DATA VAULT
-- ============================================

-- Представление для визуализации текущего состояния автомобилей
CREATE VIEW dv_schema.v_current_cars AS
SELECT 
    hc.vin,
    scd.brand,
    scd.model,
    scd.color,
    scs.status,
    scd.effective_from as details_valid_from
FROM dv_schema.hub_car hc
LEFT JOIN dv_schema.sat_car_details scd ON hc.car_hashkey = scd.car_hashkey 
    AND scd.is_current = TRUE
LEFT JOIN (
    SELECT DISTINCT ON (car_hashkey) car_hashkey, status
    FROM dv_schema.sat_car_status
    ORDER BY car_hashkey, load_date DESC
) scs ON hc.car_hashkey = scs.car_hashkey;
COMMENT ON VIEW dv_schema.v_current_cars IS 'Текущее состояние всех автомобилей';

-- Представление для отображения активных рабочих заданий
CREATE VIEW dv_schema.v_active_work_orders AS
SELECT 
    hwo.order_number,
    swo.status,
    swo.planned_completion_date,
    hc.vin,
    scd.brand || ' ' || scd.model as car_info,
    hcl.client_code,
    scld.full_name as client_name
FROM dv_schema.hub_work_order hwo
JOIN dv_schema.sat_work_order_details swo ON hwo.work_order_hashkey = swo.work_order_hashkey
    AND swo.load_date = (
        SELECT MAX(load_date) 
        FROM dv_schema.sat_work_order_details 
        WHERE work_order_hashkey = hwo.work_order_hashkey
    )
JOIN dv_schema.link_work_order lwo ON hwo.work_order_hashkey = lwo.work_order_hashkey
JOIN dv_schema.hub_car hc ON lwo.car_hashkey = hc.car_hashkey
JOIN dv_schema.sat_car_details scd ON hc.car_hashkey = scd.car_hashkey 
    AND scd.is_current = TRUE
JOIN dv_schema.link_sale ls ON lwo.sale_hashkey = ls.sale_hashkey
JOIN dv_schema.hub_client hcl ON ls.client_hashkey = hcl.client_hashkey
JOIN dv_schema.sat_client_details scld ON hcl.client_hashkey = scld.client_hashkey 
    AND scld.is_current = TRUE
WHERE swo.status IN ('НАЗНАЧЕНО', 'В РАБОТЕ');
COMMENT ON VIEW dv_schema.v_active_work_orders IS 'Активные рабочие задания с информацией об автомобилях и клиентах';

-- Представление для анализа выполненных услуг
CREATE VIEW dv_schema.v_service_performance AS
SELECT 
    hst.service_code,
    ssd.service_name,
    he.personal_number,
    sed.full_name as employee_name,
    COUNT(lps.link_performed_service_hashkey) as services_count,
    AVG(spsd.quality_rating) as avg_quality_rating
FROM dv_schema.hub_service_type hst
JOIN dv_schema.sat_service_details ssd ON hst.service_type_hashkey = ssd.service_type_hashkey 
    AND ssd.is_current = TRUE
JOIN dv_schema.link_performed_service lps ON hst.service_type_hashkey = lps.service_type_hashkey
JOIN dv_schema.sat_performed_service_details spsd ON lps.link_performed_service_hashkey = spsd.link_performed_service_hashkey
JOIN dv_schema.hub_employee he ON lps.employee_hashkey = he.employee_hashkey
JOIN dv_schema.sat_employee_details sed ON he.employee_hashkey = sed.employee_hashkey 
    AND sed.is_current = TRUE
WHERE spsd.status = 'ВЫПОЛНЕНО'
    AND spsd.load_date >= CURRENT_DATE - INTERVAL '30 days'
GROUP BY hst.service_code, ssd.service_name, he.personal_number, sed.full_name;
COMMENT ON VIEW dv_schema.v_service_performance IS 'Анализ выполнения услуг за последние 30 дней';

-- ============================================
-- 9. ТРИГГЕРЫ ДЛЯ ПОДДЕРЖАНИЯ ЦЕЛОСТНОСТИ
-- ============================================

-- Триггерная функция для автоматического обновления effective_to
CREATE OR REPLACE FUNCTION dv_schema.update_satellite_version()
RETURNS TRIGGER AS $$
BEGIN
    -- Закрываем предыдущую версию
    UPDATE dv_schema.sat_car_details
    SET effective_to = NEW.effective_from,
        is_current = FALSE
    WHERE car_hashkey = NEW.car_hashkey
        AND is_current = TRUE
        AND hash_diff != NEW.hash_diff;
    
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Триггер для sat_car_details (пример, аналогично для других спутников)
CREATE TRIGGER trg_sat_car_details_version
    BEFORE INSERT ON dv_schema.sat_car_details
    FOR EACH ROW
    EXECUTE FUNCTION dv_schema.update_satellite_version();
COMMENT ON TRIGGER trg_sat_car_details_version ON dv_schema.sat_car_details IS 'Автоматическое управление версиями в спутнике автомобилей';

-- ============================================
-- 10. ПРИМЕР ЗАГРУЗКИ ДАННЫХ
-- ============================================

-- Вставка тестовых данных в хабы
INSERT INTO dv_schema.hub_car (car_hashkey, vin, record_source) 
VALUES 
    (dv_schema.generate_hash_key('VIN12345678901234'), 'VIN12345678901234', 'CRM_SYSTEM'),
    (dv_schema.generate_hash_key('VIN98765432109876'), 'VIN98765432109876', 'CRM_SYSTEM');

INSERT INTO dv_schema.hub_client (client_hashkey, client_code, record_source)
VALUES 
    (dv_schema.generate_hash_key('CL-001'), 'CL-001', 'CRM_SYSTEM');

INSERT INTO dv_schema.hub_employee (employee_hashkey, personal_number, record_source)
VALUES 
    (dv_schema.generate_hash_key('EMP-001'), 'EMP-001', 'HR_SYSTEM');

-- Вставка данных в спутники
INSERT INTO dv_schema.sat_car_details (
    car_hashkey,
    hash_diff,
    brand,
    model,
    color,
    production_year,
    record_source
) VALUES (
    dv_schema.generate_hash_key('VIN12345678901234'),
    dv_schema.generate_hash_diff('Toyota', 'Camry', 'Black', '2023'),
    'Toyota',
    'Camry',
    'Black',
    2023,
    'CRM_SYSTEM'
);
